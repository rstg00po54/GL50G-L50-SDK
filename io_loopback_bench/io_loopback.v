// PGL50G SDR physical GPIO loopback, M3 -> jumper -> N2.
// Parallel PRBS references cover 0..7 extra bit periods of loopback latency.
// Each lane compares all 2^30 samples. Error counters use pipelined carries.
// Results are frozen before being read through the slow asynchronous JTAG.
module io_loopback (
    input wire sys_clk,
    output reg tx,
    input wire rx
);
    localparam [31:0] RATE_MHZ = @RATE@;
    wire clk, locked;
    io_test_pll u_pll (.clkin1(sys_clk), .clkout0(clk), .pll_lock(locked));
    reg [2:0] release_reset = 0;
    always @(posedge clk or negedge locked)
        if (!locked) release_reset <= 0;
        else release_reset <= {release_reset[1:0], 1'b1};
    wire reset = !release_reset[2];

    reg [30:0] prbs;
    reg [7:0] warmup;
    reg sample;
    reg [7:0] reference_history;
    reg [7:0] mismatch;
    reg [9:0] samples_lo;
    reg [19:0] samples_hi;
    reg done_count;
    reg [2:0] drain;
    reg done;
    wire active = (&warmup) && !done_count;
    wire [30:0] error_count [0:7];
    genvar lane;
    generate
        for(lane=0; lane<8; lane=lane+1) begin: g_error
            reg [9:0] e0, e1;
            reg [10:0] e2;
            reg carry0, carry1;
            assign error_count[lane] = {e2,e1,e0};
            always @(posedge clk) begin
                if (reset) begin
                    e0<=0; e1<=0; e2<=0;
                    carry0<=0; carry1<=0;
                end else begin
                    carry0 <= 0;
                    carry1 <= 0;
                    if (active && mismatch[lane]) begin
                        e0 <= e0 + 1'b1;
                        carry0 <= &e0;
                    end
                    if (carry0) begin
                        e1 <= e1 + 1'b1;
                        carry1 <= &e1;
                    end
                    if (carry1) e2 <= e2 + 1'b1;
                end
            end
        end
    endgenerate

    always @(posedge clk) begin
        if (reset) begin
            tx <= 0;
            prbs <= 31'h7fffffff;
            warmup <= 0;
            sample <= 0;
            reference_history <= 0;
            mismatch <= 0;
            samples_lo <= 0; samples_hi <= 0;
            done_count <= 0;
            drain <= 0;
            done <= 0;
        end else begin
            tx <= prbs[30];
            prbs <= {prbs[29:0],prbs[30]^prbs[27]};
            sample <= rx;
            reference_history <= {reference_history[6:0],tx};
            mismatch <= {8{sample}} ^ reference_history;
            if (!(&warmup)) warmup <= warmup + 1'b1;
            else if (!done_count) begin
                samples_lo <= samples_lo + 1'b1;
                if (&samples_lo) samples_hi <= samples_hi + 1'b1;
                if ((&samples_lo) && (&samples_hi)) done_count <= 1;
            end else if (!done) begin
                // The final low-word carry can take two more clocks to reach
                // e2. Wait longer before exposing the frozen counters to JTAG.
                drain <= drain + 1'b1;
                if (&drain) done <= 1;
            end
        end
    end

    wire tck, cap, shift, update, selected, tdi, trst;
    reg [63:0] shreg = 0;
    reg [7:0] index = 0;
    reg [1:0] lock_sync = 0;
    reg [1:0] done_sync = 0;
    reg [31:0] payload;
    GTP_SCANCHAIN_E1 #(.IDCODE(32'h105A1899),.CHAIN_NUM(1)) u_scan (
        .TCK(), .TMS(), .TDI(), .TDO(), .JCLK(), .TCK_USER(tck), .TMS_USER(),
        .CAPDR(cap), .SHFTDR(shift), .UPDR(update), .FLG_USER(selected),
        .TDI_USER(tdi), .TDO_USER(shreg[0]), .RST(trst), .JRTI()
    );
    always @(posedge tck) begin
        lock_sync <= {lock_sync[0],locked};
        done_sync <= {done_sync[0],done};
    end
    always @* begin
        case(index)
            0: payload = RATE_MHZ;
            1: payload = done_sync[1] ? 32'h40000000 : 32'd0;
            2: payload = done_sync[1] ? {1'b0,error_count[0]} : 32'd0;
            3: payload = done_sync[1] ? {1'b0,error_count[1]} : 32'd0;
            4: payload = done_sync[1] ? {1'b0,error_count[2]} : 32'd0;
            5: payload = done_sync[1] ? {1'b0,error_count[3]} : 32'd0;
            6: payload = done_sync[1] ? {1'b0,error_count[4]} : 32'd0;
            7: payload = done_sync[1] ? {1'b0,error_count[5]} : 32'd0;
            8: payload = done_sync[1] ? {1'b0,error_count[6]} : 32'd0;
            9: payload = done_sync[1] ? {1'b0,error_count[7]} : 32'd0;
            10: payload = 32'h00020008; // protocol 2, 8 lanes
            default: payload = 32'hbad0bad0;
        endcase
    end
    always @(posedge tck) begin
        if (trst) begin
            shreg <= 0; index <= 0;
        end else if (selected) begin
            if (cap) shreg <= {16'h494f,index,6'b0,done_sync[1],lock_sync[1],payload};
            else if (shift) shreg <= {tdi,shreg[63:1]};
            else if (update) index <= shreg[7:0];
        end
    end
endmodule
