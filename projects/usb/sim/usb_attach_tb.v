`timescale 1ns/1ps
module usb_attach_tb;
    reg clk = 0;
    reg rst_n = 1;
    wire attached, pullup_pin;
    always #10 clk = ~clk;
    usb_attach #(.ATTACH_CYCLES(8)) dut (
        .clk(clk), .rst_n(rst_n), .attached(attached), .pullup_pin(pullup_pin)
    );
    initial begin
        #1 rst_n = 0;
        #1;
        if (pullup_pin !== 1'bz) $fatal(1, "not detached during reset");
        #20 rst_n = 1;
        repeat (7) @(negedge clk);
        if (attached !== 0 || pullup_pin !== 1'bz) $fatal(1,"attached early");
        @(negedge clk);
        if (attached !== 1 || pullup_pin !== 1'b1) $fatal(1,"did not attach");
        #1 rst_n = 0;
        #1;
        if (pullup_pin !== 1'bz) $fatal(1,"reset did not detach");
        #20 rst_n = 1;
        repeat (8) @(negedge clk);
        if (pullup_pin !== 1'b1) $fatal(1,"reattach failed");
        $display("PASS"); $finish;
    end
endmodule
