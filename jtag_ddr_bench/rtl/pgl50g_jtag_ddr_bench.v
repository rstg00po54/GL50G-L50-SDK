module pgl50g_jtag_ddr_bench(
 input wire sys_clk, sys_rst_n,
 output wire [1:0] led,
 input wire uart_rxd,
 output wire uart_txd,
 output wire mem_rst_n, mem_ck, mem_ck_n, mem_cke, mem_ras_n,
 output wire mem_cas_n, mem_we_n, mem_odt, mem_cs_n,
 output wire [13:0] mem_a,
 output wire [2:0] mem_ba,
 inout wire [1:0] mem_dqs, mem_dqs_n,
 inout wire [15:0] mem_dq,
 output wire [1:0] mem_dm
);
 wire ui_clk, init_done, pll_lock;
 reg [2:0] reset_pipe;
 wire async_reset_n = sys_rst_n & pll_lock & init_done;
 always @(posedge ui_clk or negedge async_reset_n)
   if(!async_reset_n) reset_pipe <= 3'b111;
   else reset_pipe <= {reset_pipe[1:0],1'b0};
 wire rst = reset_pipe[2];
 wire cyc, stb, we, ack, err;
 wire [27:0] addr;
 wire [31:0] wd, rd;
 wire [3:0] sel;
 wire [26:0] awaddr, araddr;
 wire [3:0] awlen, arlen;
 wire awvalid, awready, arvalid, arready, wready, wlast, rvalid, rlast;
 wire [127:0] wdata, rdata;
 wire [15:0] wstrb;

 
 

 ddr3_ip u_ddr3_ip(
 .ref_clk(sys_clk), .resetn(sys_rst_n),
 .ddr_init_done(init_done), .ddrphy_clkin(ui_clk), .pll_lock(pll_lock),
 .axi_awaddr(awaddr), .axi_awuser_ap(1'b0), .axi_awuser_id(4'b0),
 .axi_awlen(awlen), .axi_awready(awready), .axi_awvalid(awvalid),
 .axi_wdata(wdata), .axi_wstrb(wstrb), .axi_wready(wready),
 .axi_wusero_last(wlast),
 .axi_araddr(araddr), .axi_aruser_ap(1'b0), .axi_aruser_id(4'b0),
 .axi_arlen(arlen), .axi_arready(arready), .axi_arvalid(arvalid),
 .axi_rdata(rdata), .axi_rlast(rlast), .axi_rvalid(rvalid),
 .apb_clk(1'b0), .apb_rst_n(1'b0), .apb_sel(1'b0),
 .apb_enable(1'b0), .apb_addr(8'b0), .apb_write(1'b0), .apb_wdata(16'b0),
 .ck_dly_en(1'b1), .init_ck_dly_step(8'b0), .init_read_clk_ctrl(4'b0),
 .init_slip_step(8'b0), .force_read_clk_ctrl(1'b0),
 .ddrphy_gate_update_en(1'b1), .rd_fake_stop(1'b0),
 .mem_rst_n(mem_rst_n), .mem_ck(mem_ck), .mem_ck_n(mem_ck_n),
 .mem_cke(mem_cke), .mem_cs_n(mem_cs_n), .mem_ras_n(mem_ras_n),
 .mem_cas_n(mem_cas_n), .mem_we_n(mem_we_n), .mem_odt(mem_odt),
 .mem_a(mem_a), .mem_ba(mem_ba), .mem_dqs(mem_dqs), .mem_dqs_n(mem_dqs_n),
 .mem_dq(mem_dq), .mem_dm(mem_dm)
 );
 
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
