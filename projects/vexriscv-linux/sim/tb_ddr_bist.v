`timescale 1ns/1ps
module tb_ddr_bist;
reg clk=0; always #5 clk=~clk;
reg rst=1, corrupt=0;
wire cyc,stb,we,pass,fail;
wire [27:0] addr;
wire [31:0] wd;
wire [3:0] sel;
reg [31:0] rd;
reg ack=0;
reg [31:0] mem[0:28];
integer i,j,k;
function integer slot;
 input [27:0] a;
 integer n;
 begin
 slot=-1;
 if(a<=12) slot=a>>2;
 else if(a==28'hffffffc) slot=28;
 else for(n=4;n<28;n=n+1) if(a==(28'h1<<n)) slot=n;
 end
endfunction
pgl50g_ddr_bist dut(clk,rst,cyc,stb,we,addr,wd,sel,rd,ack,1'b0,pass,fail);
always @(posedge clk) begin
 if(rst) ack<=0;
 else if(cyc && stb && !ack) begin
  k=slot(addr);
  if(k<0) $fatal(1,"bad address");
  if(we) for(j=0;j<4;j=j+1) if(sel[j]) mem[k][j*8+:8]<=wd[j*8+:8];
  if(!we) rd<=mem[k] ^ ((corrupt && k==17)?32'h1:32'h0);
  ack<=1;
 end else ack<=0;
end
initial begin
 for(i=0;i<29;i=i+1) mem[i]=0;
 repeat(3) @(negedge clk); rst=0;
 wait(pass||fail); if(!pass || fail) $fatal(1,"good memory rejected");
 @(negedge clk); rst=1; corrupt=1;
 repeat(3) @(negedge clk); rst=0;
 wait(pass||fail); if(!fail || pass) $fatal(1,"corrupt memory accepted");
 $display("PGL50G DDR BIST model PASS (including injected fault)"); $finish;
end
initial begin #100000; $fatal(1,"timeout"); end
endmodule
