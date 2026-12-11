// 50 MHz reference-clock diagnostics, independent of DDR clock.
module pgl50g_ddr_uart #(
 parameter integer BIT_CLKS=434,
 parameter integer REPORT_CLKS=50000000
)(
 input wire clk, rst_n,
 input wire pll_lock, init_done, pass, fail,
 input wire [27:0] fail_addr,
 output wire tx
);
 // The address is frozen by BIST when fail is asserted. Synchronize the
 // bus continuously; the periodic snapshot is taken after fail settles.
 reg [3:0] status0,status1,status2;
 reg [27:0] addr0,addr1,addr2;
 reg [25:0] period_count;
 reg [255:0] msg;
 reg [5:0] remaining;
 reg [9:0] frame;
 reg [3:0] bits;
 reg [15:0] bit_count;
 assign tx = (bits==0) ? 1'b1 : frame[0];
 function [7:0] hex;
 input [3:0] n;
 begin hex=(n<10)?(8'h30+n):(8'h41+n-10); end
 endfunction
 wire [63:0] addr_hex={8'h30,hex(addr2[27:24]),hex(addr2[23:20]),hex(addr2[19:16]),
 hex(addr2[15:12]),hex(addr2[11:8]),hex(addr2[7:4]),hex(addr2[3:0])};
 always @(posedge clk or negedge rst_n) begin
  if(!rst_n) begin
   status0<=0; status1<=0; status2<=0;
   addr0<=0; addr1<=0; addr2<=0;
   period_count<=0; msg<=0; remaining<=0;
   frame<=10'h3ff; bits<=0; bit_count<=0;
  end else begin
   status0<={fail,pass,init_done,pll_lock}; status1<=status0; status2<=status1;
   addr0<=fail_addr; addr1<=addr0; addr2<=addr1;
   if(period_count!=0) period_count<=period_count-1'b1;
   if(bits!=0) begin
    if(bit_count==0) begin
     frame<={1'b1,frame[9:1]}; bits<=bits-1'b1; bit_count<=BIT_CLKS-1;
    end else bit_count<=bit_count-1'b1;
   end else if(remaining!=0) begin
    frame<={1'b1,msg[255:248],1'b0};
    bits<=10; bit_count<=BIT_CLKS-1;
    msg<=msg<<8; remaining<=remaining-1'b1;
   end else if(period_count==0) begin
    period_count<=REPORT_CLKS-1;
    if(!status2[0]) begin msg<={"DDR: waiting PLL",8'h0d,8'h0a,112'b0}; remaining<=18; end
    else if(!status2[1]) begin msg<={"DDR: calibrating",8'h0d,8'h0a,112'b0}; remaining<=18; end
    else if(status2[3]) begin msg<={"DDR BIST FAIL addr=0x",addr_hex,8'h0d,8'h0a,8'b0}; remaining<=31; end
    else if(status2[2]) begin msg<={"DDR BIST PASS",8'h0d,8'h0a,136'b0}; remaining<=15; end
    else begin msg<={"DDR BIST running",8'h0d,8'h0a,112'b0}; remaining<=18; end
   end
  end
 end
endmodule
