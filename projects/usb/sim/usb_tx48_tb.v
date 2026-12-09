`timescale 1ns/1ps
module usb_tx48_tb;
reg clk=0,rst_n=1,start=0;
always #10.416667 clk=~clk;
wire oe,done; wire [1:0] symbol;
usb_fs_tx dut(clk,rst_n,1'b0,start,8'hd2,512'b0,7'd0,1'b0,oe,symbol,done);
integer clocks=0, prev_edge=0, width;
reg [1:0] old=2'b10;
reg was_oe=0;
always @(negedge clk) begin
    if(oe) begin
        clocks=clocks+1;
        if(!was_oe) begin prev_edge=clocks; old=symbol; end
        else if(symbol!=old) begin
            width=clocks-prev_edge;
            if(width%4!=0) $fatal(1,"noninteger bit duration %0d",width);
            prev_edge=clocks; old=symbol;
        end
    end
    was_oe=oe;
end
initial begin
 #1 rst_n=0; repeat(3) @(negedge clk); rst_n=1;
 @(negedge clk); start=1; @(negedge clk); start=0;
 wait(done); @(negedge clk);
 if(clocks!=76) $fatal(1,"ACK duration %0d, expected 76",clocks);
 $display("PASS: ACK 19 bit cells, exactly 4 clocks/cell"); $finish;
end
initial begin #100000; $fatal(1,"timeout"); end
endmodule
