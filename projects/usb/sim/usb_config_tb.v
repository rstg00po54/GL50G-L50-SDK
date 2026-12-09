`timescale 1ns/1ps
module usb_config_tb;
reg clk=0,rst_n=1,valid=0,crc_ok=0,bus_reset=0;
reg [1:0] line=2'b10;
reg [7:0] len=0;
reg [127:0] data=0;
wire configured; wire [31:0] config_count;
wire setup_log_valid;
wire [31:0] ms_ack_count;
wire [31:0] bo,bi,bd; reg [511:0] rx_payload=0;
wire oe; wire [1:0] tx; wire [31:0] a,e,d,h,s,ac;
wire [6:0] addr;
always #10.416667 clk=~clk;
usb_setup_ack dut(clk,rst_n,line,valid,len,data,crc_ok,oe,tx,a,e,bus_reset,d,h,s,addr,ac,configured,config_count,setup_log_valid,ms_ack_count,rx_payload,bo,bi,bd);
function [15:0] token;
input [6:0] address;
reg [10:0] x; reg [4:0] c; integer i;
begin
 x={4'b0,address}; c=31;
 for(i=0;i<11;i=i+1) c=(c[0]^x[i])?(c>>1)^5'h14:c>>1;
 token={~c,x};
end endfunction
task packet;
input [7:0] l; input [127:0] p; input good;
begin
 @(negedge clk); len=l; data=p; crc_ok=good; valid=1;
 @(negedge clk); valid=0;
end endtask
task tok;
input [7:0] pid; input [6:0] address;
reg [15:0] w;
begin w=token(address); packet(3,{pid,w[7:0],w[15:8],104'b0},0); end
endtask
task sent;
begin wait(oe); wait(!oe); repeat(8) @(negedge clk); end
endtask
initial begin
 #1 rst_n=0; #50 rst_n=1;
 tok(8'h2d,0); packet(11,{88'hc300052e0000000000ecba,40'b0},1); sent;
 tok(8'h69,0); sent; packet(1,{8'hd2,120'b0},0);
 tok(8'h2d,7'h2e); packet(11,{88'hc3800600020000ff00e9a4,40'b0},1); sent;
 if(dut.desc_len!=32 || dut.desc_payload!==256'h0000400281050700004002010507000000ff020000040900c000010100200209) $fatal(1,"bad config descriptor");
 tok(8'h69,7'h2e); sent; packet(1,{8'hd2,120'b0},0);
 tok(8'he1,7'h2e); packet(3,{24'h4b0000,104'b0},1); sent;
 tok(8'h2d,7'h2e); packet(11,{88'hc300090100000000000000,40'b0},1); sent;
 tok(8'h69,7'h2e); sent;
 if(configured) $fatal(1,"configured before host ACK");
 packet(1,{8'hd2,120'b0},0); repeat(4) @(negedge clk);
 if(!configured || config_count!=1) $fatal(1,"configuration failed");
 bus_reset=1; @(negedge clk); bus_reset=0;
 if(configured || addr!=0 || config_count!=1) $fatal(1,"bus reset failed");
 $display("PASS"); $finish;
end
initial begin #300000; $fatal(1,"timeout"); end
endmodule
