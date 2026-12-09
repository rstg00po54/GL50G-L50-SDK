`timescale 1ns/1ps
module usb_winusb_tb;
reg clk=0,rst_n=1,valid=0,crc_ok=0,bus_reset=0;
reg [1:0] line=2'b10;
reg [7:0] len=0;
reg [127:0] data=0;
wire configured; wire [31:0] config_count;
wire setup_log_valid;
wire oe; wire [1:0] tx; wire [31:0] a,e,d,h,s,ac;
wire [6:0] addr;
always #10 clk=~clk;
usb_setup_ack dut(clk,rst_n,line,valid,len,data,crc_ok,oe,tx,a,e,bus_reset,d,h,s,addr,ac,configured,config_count,setup_log_valid);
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
 tok(8'h2d,7'h2e); packet(11,{88'hc38006000f000005000000,40'b0},1); sent;
 if(dut.desc_len!=5 || dut.desc_payload!==384'h0000000000000000000000000000000021002e060300009f8a649e9d65d29c4cc74589d8dd60df0005101c0100210f05) $fatal(1,"BOS header");
 tok(8'h69,7'h2e); sent; packet(1,{8'hd2,120'b0},0);
 tok(8'he1,7'h2e); packet(3,{24'h4b0000,104'b0},1); sent;
 tok(8'h2d,7'h2e); packet(11,{88'hc38006000f000021000000,40'b0},1); sent;
 if(dut.desc_len!=33) $fatal(1,"BOS length");
 tok(8'h69,7'h2e); sent; packet(1,{8'hd2,120'b0},0);
 tok(8'he1,7'h2e); packet(3,{24'h4b0000,104'b0},1); sent;
 tok(8'h2d,7'h2e); packet(11,{88'hc3c021000007002e000000,40'b0},1); sent;
 if(dut.desc_len!=46 || dut.desc_payload!==384'h0000000000000000000000004253554e495700030014001c0000000200080024000000010008002e060300000000000a) $fatal(1,"MS OS set");
 tok(8'h69,7'h2e); sent; packet(1,{8'hd2,120'b0},0);
 tok(8'he1,7'h2e); packet(3,{24'h4b0000,104'b0},1); sent;
 if(h!=3 || s!=3) $fatal(1,"descriptor ACK/status count");
 $display("PASS"); $finish;
end
initial begin #300000; $fatal(1,"timeout"); end
endmodule
