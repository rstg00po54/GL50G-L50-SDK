#!/usr/bin/env bash
# PGL50G DDR3 native benchmark, independent of the existing JTAG loader.
# Writes the first 4 MiB of volatile DDR, never programs flash.
set -euo pipefail
SRC=/mnt/d/pgl50g-linux-soc
OLD=/mnt/d/code/pgl50g/jtag_ddr_burst
HOST=/mnt/c/fpga/jtag-loader.TVyPLwhV
PDS="$HOME/tools/pango/pds-2025.2/PDS_2025.2-SP3-EN-ads-CentOS7.3-x64"
OCD=/mnt/d/code/dap/xpack-openocd-0.12.0-7
TOP=pgl50g_jtag_ddr_bench
BASE=/mnt/d/code/pgl50g
DST="$BASE/jtag_ddr_bench"
if [[ -e "$DST" ]]; then DST=$(mktemp -d "$BASE/jtag_ddr_bench.XXXXXXXX"); else mkdir "$DST"; fi
WORK=$(mktemp -d /mnt/c/fpga/jtag-ddr-bench.XXXXXXXX)
echo "Project: $DST"
echo "Logs: $WORK"
mkdir -p "$DST/rtl" "$DST/source" "$DST/prj_tasks/pnr_1/device_map"
cp -a "$SRC/ipcore" "$DST/"
cp "$SRC/rtl/pgl50g_ddr_wb.v" "$DST/rtl/"
cp "$OLD/source/ddr3_rw_pin.fdc" "$DST/source/"
cp "$SRC/prj_tasks/pnr_1/device_map/ddr_rw_top.pcf" "$DST/prj_tasks/pnr_1/device_map/"

python3 - "$SRC" "$DST" "$TOP" <<'PY'
import sys, re, xml.etree.ElementTree as ET
from pathlib import Path
src, dst = map(Path, sys.argv[1:3]); top=sys.argv[3]
old='pgl50g_vexriscv_linux'
s=(src/f'rtl/{old}.v').read_text().replace(old,top)
s,n=re.subn(r'wire \[29:0\] ram_adr;\s*wire \[27:0\] addr\s*=.*?;', 'wire [27:0] addr;',s,flags=re.S)
assert n==1, 'Original top address declaration changed'
s,n=re.subn(r'pgl50g_litex_soc u_soc\s*\(.*?\);','',s,flags=re.S)
assert n==1, 'Original SoC instantiation changed'
s,n=re.subn(r'pgl50g_ddr_wb u_bridge\s*\(.*?\);','',s,flags=re.S)
assert n==1, 'Original bridge instantiation changed'
s,n=re.subn(r'assign led\[0\].*?;\s*assign led\[1\].*?;\s*endmodule\s*$', '',s,flags=re.S)
assert n==1, 'Original top ending changed'
s+=r'''
 // Benchmark: first 4 MiB, automatic after DDR calibration.
 localparam [27:0] SIZE = 28'h0400000;
 localparam [2:0] WB_W=0, WB_R=1, N_W=2, N_R=3, B_W=4, B_R=5, RAND_R=6;
 localparam [3:0] START=0, WB=1, GAP=2, AW=3, WD=4, AR=5, RD=6, DONE=7, FAIL=8;
 reg [2:0] phase;
 reg [3:0] state;
 reg [27:0] cursor;
 reg [3:0] beat;
 reg [31:0] ticks;
 reg [31:0] cycles [0:6];
 reg [31:0] rand_state;
 reg [12:0] random_index;
 reg [31:0] lat_ticks, lat_sum, lat_min, lat_max;
 reg [31:0] fail_code;
 reg [27:0] fail_addr;
 reg [127:0] fail_expected, fail_actual;
 integer i;
 wire native_mode = phase >= N_W;
 wire burst_mode = phase == B_W || phase == B_R;
 wire write_mode = phase == WB_W || phase == N_W || phase == B_W;
 wire [3:0] last_beat = burst_mode ? 4'd15 : 4'd0;
 wire [27:0] step_bytes = !native_mode ? 28'd4 : burst_mode ? 28'd256 : 28'd16;
 wire [27:0] current_addr = phase == RAND_R ? {6'b0,rand_state[17:0],4'b0} : cursor;
 wire [27:0] beat_addr = current_addr + {20'b0,beat,4'b0};
 wire [1:0] salt = phase == RAND_R ? 2'd2 : phase[2:1];
 function [31:0] pattern_word;
   input [27:0] a;
   input [1:0] tag;
   begin
     pattern_word = 32'hA56C39D7 ^ {4'b0,a} ^ {tag,tag,tag,tag,tag,tag,tag,tag,tag,tag,tag,tag,tag,tag,tag,tag};
   end
 endfunction
 function [127:0] pattern_beat;
   input [27:0] a;
   input [1:0] tag;
   begin
     pattern_beat = {pattern_word(a+28'd12,tag),pattern_word(a+28'd8,tag),pattern_word(a+28'd4,tag),pattern_word(a,tag)};
   end
 endfunction
 function [31:0] next_random;
   input [31:0] a;
   reg [31:0] x;
   begin x=a^(a<<13); x=x^(x>>17); next_random=x^(x<<5); end
 endfunction

 // Original, known-good 32-bit Wishbone bridge remains intact.
 wire [26:0] wb_awaddr,wb_araddr;
 wire [3:0] wb_awlen,wb_arlen;
 wire wb_awvalid,wb_arvalid;
 wire [127:0] wb_wdata;
 wire [15:0] wb_wstrb;
 assign cyc = !rst && state==WB && !native_mode;
 assign stb = cyc;
 assign we = write_mode;
 assign addr = cursor;
 assign wd = pattern_word(cursor,salt);
 assign sel = 4'hF;
 pgl50g_ddr_wb u_bridge(ui_clk,rst,cyc,stb,we,addr,wd,sel,rd,ack,err,
 wb_awaddr,wb_araddr,wb_awlen,wb_arlen,wb_awvalid,wb_arvalid,awready,arready,
 wb_wdata,wb_wstrb,wready,wlast,rdata,rvalid,rlast);

 // Native HMIC-S interface: address units are 16-bit words, not bytes.
 assign awaddr = native_mode ? {current_addr[27:4],3'b000} : wb_awaddr;
 assign araddr = native_mode ? {current_addr[27:4],3'b000} : wb_araddr;
 assign awlen = native_mode ? last_beat : wb_awlen;
 assign arlen = native_mode ? last_beat : wb_arlen;
 assign awvalid = !rst && (native_mode ? state==AW : wb_awvalid);
 assign arvalid = !rst && (native_mode ? state==AR : wb_arvalid);
 assign wdata = native_mode ? pattern_beat(beat_addr,salt) : wb_wdata;
 assign wstrb = native_mode ? 16'hFFFF : wb_wstrb;

 wire aw_fire = !rst && state==AW && awready;
 wire ar_fire = !rst && state==AR && arready;
 wire w_fire = !rst && (state==WD || aw_fire) && wready;
 wire r_fire = !rst && (state==RD || ar_fire) && rvalid;
 wire wb_done = cyc && ack;
 wire wb_bad = wb_done && !write_mode && rd != pattern_word(cursor,salt);
 wire native_bad = r_fire && rdata != pattern_beat(beat_addr,salt);
 wire last_bad = (w_fire && wlast != (beat==last_beat)) || (r_fire && rlast != (beat==last_beat));
 wire tx_done = wb_done || ((w_fire || r_fire) && beat==last_beat);
 wire phase_done = phase==RAND_R ? random_index==13'd4095 : cursor==SIZE-step_bytes;
 wire [31:0] latency_now = state==AR ? 32'd0 : lat_ticks+32'd1;

 // One outstanding request. Every received word/beat is compared in hardware.
 // Timers count UI clock cycles, including inter-transaction gaps.
 always @(posedge ui_clk) begin
   if (rst) begin
     phase<=WB_W; state<=START; cursor<=0; beat<=0; ticks<=0;
     for(i=0;i<7;i=i+1) cycles[i]<=0;
     rand_state<=32'h12345678; random_index<=0;
     lat_ticks<=0; lat_sum<=0; lat_min<=32'hFFFFFFFF; lat_max<=0;
     fail_code<=0; fail_addr<=0; fail_expected<=0; fail_actual<=0;
   end else if(state!=DONE && state!=FAIL) begin
     ticks<=ticks+1'b1;
     if ((cyc && err) || wb_bad || native_bad || last_bad || ticks>=32'd1000000000) begin
       state<=FAIL;
       fail_code <= (cyc && err) ? 32'd1 : (wb_bad || native_bad) ? 32'd2 : last_bad ? 32'd3 : 32'd4;
       fail_addr<=native_mode ? beat_addr : cursor;
       fail_expected<=native_mode ? pattern_beat(beat_addr,salt) : {96'b0,pattern_word(cursor,salt)};
       fail_actual<=native_mode ? rdata : {96'b0,rd};
     end else if(tx_done) begin
       if(phase==RAND_R) begin
         lat_sum<=lat_sum+latency_now;
         if(latency_now<lat_min) lat_min<=latency_now;
         if(latency_now>lat_max) lat_max<=latency_now;
       end
       beat<=0;
       if(phase_done) begin
         cycles[phase]<=ticks+1'b1;
         ticks<=0; cursor<=0;
         if(phase==RAND_R) state<=DONE;
         else begin phase<=phase+1'b1; state<=START; end
       end else begin
         if(phase==RAND_R) begin
           rand_state<=next_random(rand_state);
           random_index<=random_index+1'b1;
         end else cursor<=cursor+step_bytes;
         state<=GAP;
       end
     end else begin
       case(state)
         START,GAP: begin
           beat<=0;
           state<=!native_mode ? WB : write_mode ? AW : AR;
         end
         AW: if(aw_fire) begin
           state<=WD;
           if(w_fire) beat<=beat+1'b1;
         end
         WD: if(w_fire) beat<=beat+1'b1;
         AR: if(ar_fire) begin
           state<=RD; lat_ticks<=0;
           if(r_fire) beat<=beat+1'b1;
         end
         RD: begin
           lat_ticks<=lat_ticks+1'b1;
           if(r_fire) beat<=beat+1'b1;
         end
         default: begin end
       endcase
     end
   end
 end

 // Read-only JTAG report. Counters are held stable once DONE/FAIL is reached.
 // Sync terminal flags, never stream live multi-bit counters across clock domains.
 wire tck,capture,shift,update,user_sel,tdi_user,tap_rst;
 reg [63:0] shreg=0;
 reg [6:0] scan_count=0;
 reg [7:0] selector=0;
 wire [3:0] flags_ui={state==FAIL,state==DONE,init_done,pll_lock};
 (* ASYNC_REG="TRUE" *) reg [3:0] flags_meta=0, flags_sync=0, flags_final=0;
 reg [31:0] report_word;
 always @* begin
   report_word=0;
   if(selector==0) report_word=32'h00400000;
   else if(flags_final[3] || flags_final[2]) begin
     case(selector)
       1:report_word=cycles[0]; 2:report_word=cycles[1];
       3:report_word=cycles[2]; 4:report_word=cycles[3];
       5:report_word=cycles[4]; 6:report_word=cycles[5];
       7:report_word=cycles[6];
       8:report_word=lat_sum; 9:report_word=lat_min; 10:report_word=lat_max;
       11:report_word=fail_code; 12:report_word={4'b0,fail_addr};
       13:report_word={29'b0,phase};
       14:report_word=fail_expected[31:0]; 15:report_word=fail_expected[63:32];
       16:report_word=fail_expected[95:64]; 17:report_word=fail_expected[127:96];
       18:report_word=fail_actual[31:0]; 19:report_word=fail_actual[63:32];
       20:report_word=fail_actual[95:64]; 21:report_word=fail_actual[127:96];
       22:report_word=32'd4096;
       default:report_word=32'hBADDBAD0;
     endcase
   end
 end
 GTP_SCANCHAIN_E1 #(.IDCODE(32'h105A1899),.CHAIN_NUM(1)) u_scan (
   .TCK(),.TMS(),.TDI(),.TDO(),.JCLK(),.TCK_USER(tck),.TMS_USER(),
   .CAPDR(capture),.SHFTDR(shift),.UPDR(update),.FLG_USER(user_sel),
   .TDI_USER(tdi_user),.TDO_USER(shreg[0]),.RST(tap_rst),.JRTI());
 always @(posedge tck or negedge sys_rst_n) begin
   if(!sys_rst_n) begin
     shreg<=0;scan_count<=0;selector<=0;flags_meta<=0;flags_sync<=0;flags_final<=0;
   end else begin
     flags_meta<=flags_ui;flags_sync<=flags_meta;flags_final<=flags_sync;
     if(tap_rst) begin shreg<=0;scan_count<=0;selector<=0; end
     else if(user_sel) begin
       if(capture) begin
         shreg<={16'hDDC0,selector,4'b0,flags_final,report_word}; scan_count<=0;
       end else if(shift) begin
         shreg<={tdi_user,shreg[63:1]}; if(scan_count<65) scan_count<=scan_count+1'b1;
       end else if(update && scan_count==64) selector<=shreg[7:0];
     end
   end
 end
 assign uart_txd=1'b1;
 assign led[0]=init_done && pll_lock;
 assign led[1]=!rst && state==DONE;
endmodule
'''
# PDS project uses exactly the previously working DDR IP and pin assignments.
(dst/f'rtl/{top}.v').write_text(s)
root=ET.fromstring((src/f'{old}.pds').read_text().replace(old,top))
for action in root.findall('.//action'):
    if action.get('name')=='design':
        inputs=action.find('inputs')
        for item in list(inputs):
            if item.get('file','').startswith('soc/'): inputs.remove(item)
for st in root.findall('.//state'): st.set('value','INVALID')
ET.ElementTree(root).write(dst/f'{top}.pds',encoding='UTF-8',xml_declaration=True)
print('Benchmark RTL generated:',dst/f'rtl/{top}.v')
PY

# Host-side report reader, using the already validated MPSSE implementation.
python3 - "$HOST" "$WORK" <<'PY'
import sys
from pathlib import Path
host,work=map(Path,sys.argv[1:]); s=(host/'mpsse_test.py').read_text()
marker='# Read the previously verified RAM test vectors.'
assert marker in s
driver=s.split(marker,1)[0]
(work/'ddr_bench_report.py').write_text(driver+r'''
import json
CLOCK=100_000_000
SIZE=4*1024*1024
N=4096
jtag=MPSSE()
try:
    jtag.initialize(); jtag.check_id()
    matches=[]
    for op in (0x286,0x287,0x288,0x289):
        jtag.check_id(); jtag.scan(True,10,op)
        vals=[jtag.scan(False,64,0) for _ in range(4)]
        print(f'IR={op:03X} RESPONSE={vals[-1]:016X}',flush=True)
        if all(v>>48==0xDDC0 and (v&0xFFFFFFFF)==SIZE for v in vals): matches.append(op)
    if len(matches)!=1: raise RuntimeError(f'USER mapping: {matches}')
    op=matches[0]; jtag.check_id(); jtag.scan(True,10,op)
    print(f'USER FOUND: 0x{op:03X}',flush=True)
    def query(index):
        jtag.scan(False,64,index)
        v=jtag.scan(False,64,index)
        if v>>48!=0xDDC0 or (v>>40)&255!=index:
            raise RuntimeError(f'Invalid report {index}: {v:016X}')
        return (v>>32)&15,v&0xFFFFFFFF
    deadline=time.monotonic()+90
    previous=None
    while time.monotonic()<deadline:
        flags,_=query(0)
        if flags!=previous: print(f'STATUS=0x{flags:X}',flush=True); previous=flags
        if flags&12: break
        time.sleep(.05)
    else: raise RuntimeError('DDR benchmark timeout (check clock/reset/init)')
    def reg(index):
        a=query(index); b=query(index)
        if a!=b or not a[0]&12: raise RuntimeError(f'Unstable report register {index}: {a} {b}')
        return a[1]
    names=['WB32 WRITE','WB32 READ','NATIVE128 WRITE','NATIVE128 READ','BURST16 WRITE','BURST16 READ']
    for i,name in enumerate(names,1):
        ticks=reg(i)
        if ticks:
            seconds=ticks/CLOCK
            print(f'{name:18s} cycles={ticks:10d} time={seconds*1000:9.3f} ms speed={SIZE/seconds/1e6:9.3f} MB/s',flush=True)
    if flags&8:
        expected=sum(reg(14+i)<<(32*i) for i in range(4)); actual=sum(reg(18+i)<<(32*i) for i in range(4))
        print(f'FAIL phase={reg(13)} code={reg(11)} address={reg(12):08X}',flush=True)
        print(f'EXPECTED={expected:032X} ACTUAL={actual:032X}',flush=True)
        raise RuntimeError('Benchmark hardware error (1=WB err, 2=data mismatch, 3=LAST mismatch, 4=timeout)')
    if flags!=7: raise RuntimeError(f'Unexpected terminal flags: {flags:X}')
    counts=[reg(i) for i in range(1,8)]
    if not all(counts): raise RuntimeError(f'Missing cycle counts: {counts}')
    assert reg(22)==N
    lat_sum,lat_min,lat_max=reg(8),reg(9),reg(10)
    print('========== RANDOM NATIVE128 READ ==========')
    print(f'Count: {N}; average end-to-end: {counts[6]/N/CLOCK*1e9:.2f} ns')
    print(f'AR handshake -> RVALID: avg={lat_sum/N/CLOCK*1e9:.2f} ns min={lat_min/CLOCK*1e9:.2f} ns max={lat_max/CLOCK*1e9:.2f} ns')
    result={'ui_clock_hz_assumed':CLOCK,'bytes_per_sequential_phase':SIZE,'cycles':counts,'sequential_MB_s':{name:SIZE*CLOCK/counts[i]/1e6 for i,name in enumerate(names)},'random_count':N,'random_avg_end_to_end_ns':counts[6]/N/CLOCK*1e9,'random_avg_ar_to_rvalid_ns':lat_sum/N/CLOCK*1e9,'random_min_ns':lat_min/CLOCK*1e9,'random_max_ns':lat_max/CLOCK*1e9}
    # Verify report through the second clock setting, without re-running benchmark.
    jtag.frequency(15000000)
    assert [reg(i) for i in range(1,8)]==counts
    jtag.frequency(1000000); jtag.check_id(); jtag.reset_tap()
    Path(__file__).with_name('results.json').write_text(json.dumps(result,indent=2))
    print('DDR_NATIVE_BENCH_PASS')
    print('ALL_TESTS_PASS')
except Exception as e:
    print('TEST_FAIL:',repr(e),flush=True); sys.exit(1)
finally:
    jtag.close()
''')
PY

echo '========== BUILD =========='
cd "$DST"
touch .build_start
"$PDS/bin/pds_shell" -project "$DST/$TOP.pds" -run gen_bit_stream 2>&1 | tee "$DST/build.log"
if grep -q '^E:' "$DST/build.log"; then echo BUILD_FAIL; exit 1; fi
SBIT="$DST/prj_tasks/pnr_1/generate_bitstream/$TOP.sbit"
test -s "$SBIT"; test "$SBIT" -nt .build_start
cp "$SBIT" "$WORK/ddr_bench.sbit"
echo '========== GENERATE SVF =========='
cat > "$WORK/gen.tcl" <<EOF
cfg_one_step_create_svf -sbit {$WORK/ddr_bench.sbit} -svf_file_name {$WORK/config.svf} -svf_property 0x40C4E -jtag_chain 0x00000000 -not_create_pef TRUE
EOF
cd "$PDS"
./bin/cdt_cfg_shell -file "$WORK/gen.tcl" 2>&1 | tee "$WORK/svf.log"
test -s "$WORK/config.svf"
WIN_CFG=$(wslpath -m "$WORK/config.svf")
echo '========== CONFIGURE FPGA (CRAM ONLY) =========='
cd "$OCD"
./bin/openocd.exe -d2 -f pgl50g.cfg -c 'adapter speed 1000' -c 'ftdi tdo_sample_edge rising' -c 'jtag newtap pgl50g tap -irlen 10 -expected-id 0x105a1899' -c init -c "if {[catch {svf {$WIN_CFG} -quiet} msg]} {echo CONFIG_FAIL; shutdown error} else {echo CONFIG_PASS; shutdown}" 2>&1 | tee "$WORK/config.log"
grep -q 'CONFIG_PASS' "$WORK/config.log"
if grep -q '^Error:' "$WORK/config.log"; then exit 1; fi
if command -v py.exe >/dev/null 2>&1; then PY=(py.exe -3); else PY=(python.exe); fi
echo '========== DDR NATIVE BENCHMARK =========='
"${PY[@]}" -u "$(wslpath -w "$WORK/ddr_bench_report.py")" 2>&1 | tee "$WORK/test.log"
echo "Project: $DST"
echo "Logs: $WORK"
