`timescale 1ns/1ps
module usb_ep0_tb;
reg clk=0,rst_n=1,valid=0,crc_ok=0,bus_reset=0;
reg [1:0] line=2'b10;
reg [7:0] len=0;
reg [127:0] data=0;
wire [6:0] addr; wire [31:0] ac;
wire configured; wire [31:0] config_count;
wire setup_log_valid;
wire [31:0] ms_ack_count;
wire [31:0] bo,bi,bd; reg [511:0] rx_payload=0;
wire oe; wire [1:0] tx; wire [31:0] a,e,d,h,s;
always #10.416667 clk=~clk;
usb_setup_ack dut(clk,rst_n,line,valid,len,data,crc_ok,oe,tx,a,e,bus_reset,d,h,s,addr,ac,configured,config_count,setup_log_valid,ms_ack_count,rx_payload,bo,bi,bd);
task packet;
input [7:0] l; input [127:0] p; input good;
begin
 @(negedge clk); len=l; data=p; crc_ok=good; valid=1;
 @(negedge clk); valid=0;
end endtask
task sent;
begin wait(oe); wait(!oe); repeat(8) @(negedge clk); end
endtask
initial begin
 #1 rst_n=0; #50 rst_n=1;
 packet(3,{24'h2d0010,104'b0},0);
 packet(11,{88'hc38006000100004000dd94,40'b0},1); sent;
 packet(3,{24'h690010,104'b0},0); sent;
 // Missing host ACK: retry the same DATA1.
 packet(3,{24'h690010,104'b0},0); sent;
 packet(1,{8'hd2,120'b0},0);
 packet(3,{24'he10010,104'b0},0);
 packet(3,{24'h4b0000,104'b0},1); sent;
 if(a!=2 || e!=0 || d!=2 || h!=1 || s!=1)
   $fatal(1,"ack=%d err=%d desc=%d hostack=%d status=%d",a,e,d,h,s);
 $display("PASS"); $finish;
end
initial begin #200000; $fatal(1,"timeout"); end
endmodule
