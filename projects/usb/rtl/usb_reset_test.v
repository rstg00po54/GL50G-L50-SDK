// Receive-only USB Full Speed electrical bring-up, 50 MHz.
module usb_reset_test(
    input sys_clk, input sys_rst_n,
    input usb_dp, input usb_dm,
    output reg uart_txd, output led
);
    reg [1:0] sync1, sync2, previous;
    reg [31:0] edges, resets;
    reg [15:0] se0_count;
    reg armed;
    assign led = ~(|resets); // active-low indicator; UART is authoritative

    always @(posedge sys_clk or negedge sys_rst_n) begin
        if (!sys_rst_n) begin
            sync1 <= 0; sync2 <= 0; previous <= 0;
            edges <= 0; resets <= 0; se0_count <= 0; armed <= 0;
        end else begin
            sync1 <= {usb_dp, usb_dm};
            sync2 <= sync1;
            previous <= sync2;
            if (sync2 != previous) edges <= edges + 1'b1;
            // Require FS idle J before counting a reset: no false reset
            // from an unplugged (SE0) bus. Count once per long SE0.
            if (sync2 == 2'b10) armed <= 1'b1;
            if (sync2 != 2'b00) se0_count <= 0;
            else if (armed) begin
                if (se0_count == 16'd49999) begin
                    resets <= resets + 1'b1;
                    armed <= 0;
                    se0_count <= 0;
                end else se0_count <= se0_count + 1'b1;
            end
        end
    end

    // 115200 8N1, 434 cycles/bit. One ASCII snapshot every 0.5 s.
    function [7:0] hexchar;
        input [3:0] n;
        begin hexchar = n < 10 ? 8'h30 + n : 8'h41 + (n - 10); end
    endfunction
    function [63:0] hex32;
        input [31:0] n;
        integer i;
        begin
            for (i=0; i<8; i=i+1)
                hex32[63-i*8 -: 8] = hexchar(n[31-i*4 -: 4]);
        end
    endfunction
    // "DP=1 DM=0 RESET=00000000 EDGE=00000000\r\n": 40 bytes.
    localparam N = 40;
    reg [N*8-1:0] message;
    reg [25:0] interval;
    reg sending;
    reg [5:0] remaining;
    reg [9:0] tx_shift;
    reg [3:0] bits_left;
    reg [8:0] baud_count;
    always @(posedge sys_clk or negedge sys_rst_n) begin
        if (!sys_rst_n) begin
            interval <= 0; sending <= 0; remaining <= 0;
            message <= 0; tx_shift <= 10'h3ff; bits_left <= 0;
            baud_count <= 0; uart_txd <= 1;
        end else begin
            if (!sending) begin
                uart_txd <= 1;
                if (interval == 26'd24999999) begin
                    interval <= 0;
                    message <= {"DP=", (sync2[1] ? 8'h31 : 8'h30),
                                " DM=", (sync2[0] ? 8'h31 : 8'h30),
                                " RESET=", hex32(resets),
                                " EDGE=", hex32(edges), 8'h0d, 8'h0a};
                    remaining <= N;
                    sending <= 1;
                end else interval <= interval + 1'b1;
            end else if (bits_left == 0) begin
                if (remaining == 0) sending <= 0;
                else begin
                    tx_shift <= {1'b1, message[N*8-1 -: 8], 1'b0};
                    message <= {message[N*8-9:0], 8'h00};
                    remaining <= remaining - 1'b1;
                    bits_left <= 10;
                    baud_count <= 0;
                    uart_txd <= 0;
                end
            end else if (baud_count == 9'd433) begin
                baud_count <= 0;
                tx_shift <= {1'b1, tx_shift[9:1]};
                uart_txd <= tx_shift[1];
                bits_left <= bits_left - 1'b1;
            end else baud_count <= baud_count + 1'b1;
        end
    end
endmodule
