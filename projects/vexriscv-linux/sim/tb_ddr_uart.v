`timescale 1ns/1ps
module tb_ddr_uart;
 reg clk=0; always #5 clk=~clk;
 reg rst_n=0, pll=0, init=0, pass=0, fail=0;
 reg [27:0] addr=28'h1234abc;
 wire tx;
 pgl50g_ddr_uart #(.BIT_CLKS(8),.REPORT_CLKS(4000)) dut(clk,rst_n,pll,init,pass,fail,addr,tx);
 task recv;
 input [7:0] expected;
 reg [7:0] got;
 integer n;
 begin
  @(negedge tx); #120;
  for(n=0;n<8;n=n+1) begin got[n]=tx; #80; end
  if(!tx || got!==expected) $fatal(1,"UART byte got=%h expected=%h stop=%b",got,expected,tx);
 end
 endtask
 integer k;
 reg [143:0] waiting_line;
 reg [119:0] pass_line;
 reg [247:0] fail_line;
 initial begin
  waiting_line={"DDR: waiting PLL",8'h0d,8'h0a};
  pass_line={"DDR BIST PASS",8'h0d,8'h0a};
  fail_line={"DDR BIST FAIL addr=0x01234ABC",8'h0d,8'h0a};
  repeat(4) @(negedge clk); rst_n=1;
  for(k=17;k>=0;k=k-1) recv(waiting_line[k*8+:8]);
  pll=1; init=1; pass=1;
  for(k=14;k>=0;k=k-1) recv(pass_line[k*8+:8]);
  pass=0; fail=1;
  for(k=30;k>=0;k=k-1) recv(fail_line[k*8+:8]);
  $display("DDR UART 8N1 model PASS"); $finish;
 end
 initial begin #200000; $fatal(1,"timeout"); end
endmodule
