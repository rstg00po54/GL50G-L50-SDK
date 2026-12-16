// Non-destructive to flash, destructive to selected DDR words. No CPU required.
module pgl50g_ddr_bist(
 input wire clk, rst,
 output wire wb_cyc, wb_stb, wb_we,
 output wire [27:0] wb_addr,
 output wire [31:0] wb_wdata,
 output wire [3:0] wb_sel,
 input wire [31:0] wb_rdata,
 input wire wb_ack, wb_err,
 output reg pass, fail
);
 // Four lanes of the first native beat; each address bit 4..27; top word.
 localparam LAST=28;
 reg [4:0] idx;
 reg [2:0] phase;
 reg active;
 reg [23:0] timeout;
 function [27:0] address;
 input [4:0] n;
 begin
   if(n < 4) address = {21'b0,n,2'b00};
   else if(n == LAST) address = 28'hffffffc;
   else address = 28'h1 << n;
 end
 endfunction
 function [31:0] pattern;
 input [4:0] n;
 begin pattern = 32'h13579bdf ^ {3'b0,n,3'b0,n,3'b0,n,3'b0,n}; end
 endfunction
 wire [31:0] original = pattern(idx);
 wire [31:0] patched = (original & 32'hff00ff00) | 32'h00c3007f;
 assign wb_cyc=active;
 assign wb_stb=active;
 assign wb_we=(phase==0 || phase==2);
 assign wb_addr=address(idx);
 assign wb_wdata=(phase==2) ? 32'ha5c3e17f : original;
 assign wb_sel=(phase==2) ? 4'b0101 : 4'b1111;
 always @(posedge clk) begin
  if(rst) begin
   idx<=0; phase<=0; active<=0; timeout<=0; pass<=0; fail<=0;
  end else if(!pass && !fail) begin
   if(!active) begin active<=1; timeout<=0; end
   else if(wb_err || (&timeout)) begin active<=0; fail<=1; end
   else if(wb_ack) begin
    active<=0;
    if((phase==1 && wb_rdata!=original) || (phase==3 && wb_rdata!=patched)) fail<=1;
    else if(idx==LAST) begin
     idx<=0;
     if(phase==3) pass<=1;
     else phase<=phase+1'b1;
    end else idx<=idx+1'b1;
   end else timeout<=timeout+1'b1;
  end
 end
endmodule
