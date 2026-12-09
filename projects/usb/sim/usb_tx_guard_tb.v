`timescale 1ns/1ps
module usb_tx_guard_tb;
reg clk=0,rst_n=1,drive=0,inject=0;
reg [1:0] sym=2'b10,s1=0,s2=0;
wire [1:0] fault;
wire [15:0] max_cycles;
always #10.416667 clk=~clk;
wire oe=drive && fault==0;
always @(posedge clk) begin
    s1<=inject ? ~sym : sym;
    s2<=s1;
end
usb_tx_guard #(.MAX_TX_CYCLES(16),.MISMATCH_CYCLES(4)) dut(
    clk,rst_n,oe,sym,s2,fault,max_cycles);
task cycle;
begin @(negedge clk); end
endtask
initial begin
 #1 rst_n=0; repeat(3) cycle; rst_n=1; repeat(3) cycle;
 drive=1;
 repeat(8) begin sym=~sym; cycle; end
 drive=0; repeat(4) cycle;
 if(fault!=0) $fatal(1,"normal transmit false trip");
 drive=1; repeat(20) cycle;
 if(fault!=1 || oe || max_cycles!=16) $fatal(1,"watchdog");
 drive=0; repeat(4) cycle;
 if(fault!=1) $fatal(1,"watchdog not latched");
 rst_n=0; repeat(3) cycle; rst_n=1; repeat(3) cycle;
 drive=1; inject=1; repeat(10) cycle;
 if(fault!=2 || oe) $fatal(1,"mismatch guard");
 drive=0; inject=0; repeat(4) cycle;
 if(fault!=2) $fatal(1,"mismatch not latched");
 $display("PASS"); $finish;
end
initial begin #100000; $fatal(1,"timeout"); end
endmodule
