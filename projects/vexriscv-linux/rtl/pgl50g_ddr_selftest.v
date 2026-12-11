module pgl50g_ddr_selftest(
 input wire sys_clk, sys_rst_n,
 output wire [1:0] led,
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
 wire cyc, stb, we, ack, err, pass, fail;
 wire [27:0] addr;
 wire [31:0] wd, rd;
 wire [3:0] sel;
 wire [26:0] awaddr, araddr;
 wire [3:0] awlen, arlen;
 wire awvalid, awready, arvalid, arready, wready, wlast, rvalid, rlast;
 wire [127:0] wdata, rdata;
 wire [15:0] wstrb;

 pgl50g_ddr_bist u_bist(ui_clk,rst,cyc,stb,we,addr,wd,sel,rd,ack,err,pass,fail);
 pgl50g_ddr_wb u_bridge(ui_clk,rst,cyc,stb,we,addr,wd,sel,rd,ack,err,
 awaddr,araddr,awlen,arlen,awvalid,arvalid,awready,arready,
 wdata,wstrb,wready,wlast,rdata,rvalid,rlast);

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
 // Status display uses 50 MHz reference, works even if DDR clock never starts.
 reg [2:0] s0,s1;
 reg [24:0] blink_count;
 reg blink;
 always @(posedge sys_clk or negedge sys_rst_n) begin
  if(!sys_rst_n) begin s0<=0; s1<=0; blink_count<=0; blink<=0; end
  else begin
   s0<={fail & async_reset_n,pass & async_reset_n,async_reset_n}; s1<=s0;
   if(blink_count==25'd24999999) begin blink_count<=0; blink<=~blink; end
   else blink_count<=blink_count+1'b1;
  end
 end
 pgl50g_ddr_uart u_uart(.clk(sys_clk),.rst_n(sys_rst_n),
  .pll_lock(pll_lock),.init_done(init_done),.pass(pass & async_reset_n),
  .fail(fail & async_reset_n),.fail_addr(addr),.tx(uart_txd));
 assign led[0]=s1[0] ? 1'b1 : blink;
 assign led[1]=s1[2] ? blink : s1[1];
endmodule
