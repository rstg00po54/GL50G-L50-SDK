`timescale 1ns/1ps
module usb_bulk_tb;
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
input [6:0] address; input [3:0] endpoint;
reg [10:0] x; reg [4:0] c; integer i;
begin
 x={endpoint,address}; c=31;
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
begin w=token(address,0); packet(3,{pid,w[7:0],w[15:8],104'b0},0); end
endtask
task bulk_tok;
input [7:0] pid;
reg [15:0] w;
begin w=token(addr,1); packet(3,{pid,w[7:0],w[15:8],104'b0},0); end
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
 // Empty IN -> NAK; 64-byte OUT -> ACK; duplicate -> ACK without enqueue.
 bulk_tok(8'h69); sent;
 rx_payload={64{8'ha5}};
 bulk_tok(8'he1); packet(67,{8'hc3,120'b0},1); sent;
 if(bo!=1 || !dut.bulk_full || dut.bulk_len!=64) $fatal(1,"bulk OUT");
 bulk_tok(8'he1); packet(67,{8'hc3,120'b0},1); sent;
 if(bo!=1 || bd!=1) $fatal(1,"duplicate OUT");
 // First IN reaches host but its ACK is lost. Head remains immutable.
 bulk_tok(8'h69); sent;
 if(bi!=0 || !dut.bulk_full || dut.bulk_in_toggle) $fatal(1,"premature IN commit");
 repeat(200) @(negedge clk);
 rx_payload=512'h12;
 bulk_tok(8'he1); packet(4,{8'h4b,120'b0},1); sent;
 if(bo!=2 || !dut.bulk_tail_full || dut.bulk_buffer!={64{8'ha5}}) $fatal(1,"second OUT or head overwritten");
 // Duplicate OUT with queue full is ACKed without enqueue.
 bulk_tok(8'he1); packet(4,{8'h4b,120'b0},1); sent;
 if(bo!=2 || bd!=2) $fatal(1,"duplicate tail OUT");
 // Third distinct OUT is NAKed, no toggle or payload change.
 rx_payload=512'h34;
 bulk_tok(8'he1); packet(4,{8'hc3,120'b0},1); sent;
 if(bo!=2 || dut.bulk_out_toggle || dut.bulk_tail_buffer!=512'h12) $fatal(1,"queue overflow");
 // Next host IN first gets old DATA0, then ACK promotes tail.
 bulk_tok(8'h69); sent;
 if(bi!=0 || dut.bulk_in_toggle || dut.bulk_buffer!={64{8'ha5}}) $fatal(1,"retry changed head");
 packet(1,{8'hd2,120'b0},0); repeat(4) @(negedge clk);
 if(bi!=1 || !dut.bulk_full || dut.bulk_tail_full || !dut.bulk_in_toggle || dut.bulk_buffer!=512'h12 || dut.bulk_len!=1) $fatal(1,"tail promotion");
 bulk_tok(8'h69); sent; packet(1,{8'hd2,120'b0},0); repeat(4) @(negedge clk);
 if(bi!=2 || dut.bulk_full || dut.bulk_in_toggle) $fatal(1,"second IN");
 // Space available again after both ACKs.
 bulk_tok(8'he1); packet(4,{8'hc3,120'b0},1); sent;
 if(bo!=3 || !dut.bulk_full || dut.bulk_buffer!=512'h34) $fatal(1,"refill");
 bulk_tok(8'h69); sent; packet(1,{8'hd2,120'b0},0); repeat(4) @(negedge clk);
 if(bi!=3 || dut.bulk_full || !dut.bulk_in_toggle) $fatal(1,"refill IN");
 bus_reset=1; @(negedge clk); bus_reset=0;
 if(configured || addr!=0 || config_count!=1) $fatal(1,"bus reset failed");
 $display("PASS"); $finish;
end
initial begin #1000000; $fatal(1,"timeout"); end
endmodule
