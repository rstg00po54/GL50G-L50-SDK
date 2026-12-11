`timescale 1ns/1ps
module tb_ddr_wb;
reg clk=0; always #5 clk=~clk;
reg rst=1, cyc=0, stb=0, we=0;
reg [27:0] addr=0;
reg [31:0] wdata=0;
reg [3:0] sel=0;
wire [31:0] rdata;
wire ack, err;
wire [26:0] awaddr, araddr;
wire [3:0] awlen, arlen;
wire awvalid, arvalid;
reg awready=0, arready=0, wready=0, wlast=0, rvalid=0, rlast=0;
wire [127:0] wd;
wire [15:0] ws;
reg [127:0] rd=0, mem=0;
integer i;
pgl50g_ddr_wb dut(clk,rst,cyc,stb,we,addr,wdata,sel,rdata,ack,err,
 awaddr,araddr,awlen,arlen,awvalid,arvalid,awready,arready,wd,ws,
 wready,wlast,rd,rvalid,rlast);
task begin_req;
input wr;
input [27:0] a;
input [31:0] d;
input [3:0] s;
begin
 @(negedge clk); cyc=1; stb=1; we=wr; addr=a; wdata=d; sel=s;
end
endtask
task end_req;
begin
 if (!ack || err) $fatal(1,"missing ACK");
 @(negedge clk); cyc=0; stb=0;
end
endtask
task write_word;
input [27:0] a;
input [31:0] d;
input [3:0] s;
input [26:0] expected;
input [15:0] expected_strb;
begin
 begin_req(1,a,d,s); wait(awvalid);
 repeat(3) @(negedge clk);
 if(awaddr!==expected || awlen!==0 || ws!==expected_strb || ack) $fatal(1,"bad AW/strobe");
 awready=1;
 @(negedge clk); awready=0;
 repeat(2) @(negedge clk);
 if(ack) $fatal(1,"early write ACK");
 for(i=0;i<16;i=i+1) if(ws[i]) mem[8*i+:8]=wd[8*i+:8];
 wready=1; wlast=1;
 @(negedge clk); wready=0; wlast=0;
 end_req;
end
endtask
task read_word;
input [27:0] a;
input [26:0] expected;
input [31:0] expected_data;
begin
 begin_req(0,a,0,15); wait(arvalid);
 repeat(2) @(negedge clk);
 if(araddr!==expected || arlen!==0 || ack) $fatal(1,"bad AR");
 arready=1;
 @(negedge clk); arready=0;
 repeat(3) @(negedge clk);
 if(ack) $fatal(1,"early read ACK");
 rd=mem; rvalid=1; rlast=1;
 @(negedge clk); rvalid=0; rlast=0;
 if(rdata!==expected_data) $fatal(1,"bad read: %h != %h",rdata,expected_data);
 end_req;
end
endtask
initial begin
 repeat(3) @(negedge clk); rst=0;
 write_word(28'h0,32'h11223344,4'hf,27'h0,16'h000f);
 write_word(28'h4,32'h55667788,4'hf,27'h0,16'h00f0);
 write_word(28'h8,32'h99aabbcc,4'hf,27'h0,16'h0f00);
 write_word(28'hc,32'hddeeff00,4'hf,27'h0,16'hf000);
 write_word(28'h4,32'hdeadbeef,4'h5,27'h0,16'h0050);
 read_word(28'h0,27'h0,32'h11223344);
 read_word(28'h4,27'h0,32'h55ad77ef);
 read_word(28'h8,27'h0,32'h99aabbcc);
 read_word(28'hc,27'h0,32'hddeeff00);
 read_word(28'hfffffff-3,27'h7fffff8,32'hddeeff00);
 begin_req(0,28'h1,0,15);
 @(negedge clk); if(!err || ack) $fatal(1,"unaligned address accepted");
 $display("PGL50G DDR WB protocol model PASS"); $finish;
end
initial begin #10000; $fatal(1,"timeout"); end
endmodule
