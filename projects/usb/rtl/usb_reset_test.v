// PGL50G USB full-speed experimental EP0 descriptor responder.
module usb_reset_test(
    input sys_clk, input sys_rst_n,
    inout wire usb_dp, inout wire usb_dm,
    output reg uart_txd, output led,
    output wire usb_pullup
);
    // The 50 MHz domain only holds the PLL in reset for 0.5 ms.
    // Register the terminal count; do not route a multi-bit decode
    // into the USB clock domain or directly into asynchronous reset.
    wire phy_clk, pll_lock;
    reg [14:0] pll_reset_count;
    reg pll_reset_hold;
    wire pll_reset = !sys_rst_n || pll_reset_hold;
    always @(posedge sys_clk or negedge sys_rst_n) begin
        if (!sys_rst_n) begin
            pll_reset_count <= 0;
            pll_reset_hold <= 1'b1;
        end else if (pll_reset_hold) begin
            if (pll_reset_count == 15'd24999)
                pll_reset_hold <= 1'b0;
            else
                pll_reset_count <= pll_reset_count + 1'b1;
        end
    end
    usb_pll48 pll48(.clkin(sys_clk),.reset(pll_reset),.clkout(phy_clk),.locked(pll_lock));

    // Raw LOCK asserts the PHY reset asynchronously, including when
    // the PLL clock stops. Its release is synchronized in the PHY domain.
    wire phy_reset_n = sys_rst_n && pll_lock;
    reg [1:0] reset_release;
    always @(posedge phy_clk or negedge phy_reset_n) begin
        if (!phy_reset_n) reset_release <= 0;
        else reset_release <= {reset_release[0],1'b1};
    end

    // Once a synchronized lock has started the core, any subsequent
    // raw LOCK loss clears lock_ok even without a PHY clock. lock_seen
    // survives PLL loss; only external reset permits another attachment.
    // Before first lock, wait for both synchronizer stages.
    reg lock_seen, lock_ok;
    always @(posedge phy_clk or negedge sys_rst_n) begin
        if (!sys_rst_n) lock_seen <= 1'b0;
        else if (lock_ok) lock_seen <= 1'b1;
    end
    always @(posedge phy_clk or negedge phy_reset_n) begin
        if (!phy_reset_n) lock_ok <= 1'b0;
        else if (reset_release[1] && !lock_seen) lock_ok <= 1'b1;
    end
    wire core_rst_n = lock_ok;
    // Raw lock and the 50 MHz PLL reset gate ONLY the external pins.
    // They must not feed the 48 MHz TX watchdog or other core logic.
    wire pll_safe = sys_rst_n && !pll_reset && pll_lock;

    // Board-side 1.5 kOhm pull-up is supplied by A3, not by VCCO.
    // Keep D+ detached for one second after configuration/reset.
    wire attached;
    wire [1:0] fault_code;
    wire fault = |fault_code;
    assign usb_pullup = pll_safe && core_rst_n && !fault && attached ? 1'b1 : 1'bz;
    wire [15:0] max_tx_cycles;
    usb_attach attach_ctrl (
        .clk(phy_clk), .rst_n(core_rst_n && !fault),
        .attached(attached), .pullup_pin()
    );
    reg [1:0] sync1, sync2, previous;
    reg [31:0] edges, resets;
    reg [15:0] se0_count;
    reg armed;
    assign led = pll_safe && ~(|resets);

    always @(posedge phy_clk or negedge core_rst_n) begin
        if (!core_rst_n) begin
            sync1 <= 0; sync2 <= 0; previous <= 0;
            edges <= 0; resets <= 0; se0_count <= 0; armed <= 0;
        end else begin
            sync1 <= {usb_dp, usb_dm};
            sync2 <= sync1;
            previous <= sync2;
            if (sync2 != previous) edges <= edges + 1'b1;
            if (!attached) armed <= 0;
            else if (sync2 == 2'b10) armed <= 1'b1;
            if (!attached || sync2 != 2'b00) se0_count <= 0;
            else if (armed) begin
                if (se0_count == 16'd47999) begin
                    resets <= resets + 1'b1;
                    armed <= 0;
                    se0_count <= 0;
                end else se0_count <= se0_count + 1'b1;
            end
        end
    end

    wire packet_valid;
    wire [7:0] packet_len;
    wire [127:0] packet_data;
    wire [31:0] sync_hits, bad_packets;
    wire data_crc_ok;
    wire tx_oe;
    wire [1:0] tx_line;
    wire [31:0] ack_count, crc_errors, desc_count, host_ack_count, status_count;
    wire [6:0] device_addr;
    wire [31:0] address_count;
    wire configured;
    wire [31:0] config_count;
    wire setup_log_valid;
    wire [31:0] ms_ack_count;
    wire [511:0] rx_payload;
    wire [31:0] bulk_out_count, bulk_in_count, bulk_dup_count;
    wire bus_reset = attached && armed && sync2==2'b00 && se0_count==16'd47999;
    reg tx_oe_d1, tx_oe_d2;
    always @(posedge phy_clk or negedge core_rst_n) begin
        if(!core_rst_n) begin tx_oe_d1<=0; tx_oe_d2<=0; end
        else begin tx_oe_d1<=tx_oe; tx_oe_d2<=tx_oe_d1; end
    end
    wire tx_drive_local = attached && core_rst_n && tx_oe && !fault;
    wire pin_drive = pll_safe && tx_drive_local;
    wire rx_mute = fault || tx_oe || tx_oe_d1 || tx_oe_d2;
    assign usb_dp = pin_drive ? tx_line[1] : 1'bz;
    assign usb_dm = pin_drive ? tx_line[0] : 1'bz;
    usb_tx_guard guard (
        .clk(phy_clk), .rst_n(core_rst_n), .tx_oe(tx_drive_local),
        .tx_symbol(tx_line), .sampled_line(sync2),
        .fault_code(fault_code), .max_tx_cycles(max_tx_cycles)
    );
    // On a latched fault retain counters for UART, reset protocol state
    // and mute RX. Pins and pull-up remain disabled until system reset.
    wire logic_active = core_rst_n && (attached || fault);
    usb_setup_ack responder (
        .clk(phy_clk), .rst_n(logic_active), .line(sync2),
        .packet_valid(packet_valid), .packet_len(packet_len),
        .packet_data(packet_data), .data_crc_ok(data_crc_ok),
        .tx_oe(tx_oe), .tx_line(tx_line), .ack_count(ack_count),
        .crc_errors(crc_errors), .bus_reset(bus_reset || fault),
        .desc_count(desc_count), .host_ack_count(host_ack_count),
        .status_count(status_count), .device_addr(device_addr),
        .address_count(address_count), .configured(configured),
        .config_count(config_count), .setup_log_valid(setup_log_valid), .ms_ack_count(ms_ack_count), .rx_payload(rx_payload),
        .bulk_out_count(bulk_out_count), .bulk_in_count(bulk_in_count), .bulk_dup_count(bulk_dup_count)
    );
    usb_fs_rx rx (
        .clk(phy_clk), .rst_n(logic_active), .line(sync2),
        .packet_valid(packet_valid), .packet_len(packet_len),
        .packet_data(packet_data), .sync_hits(sync_hits),
        .bad_packets(bad_packets), .data_crc_ok(data_crc_ok), .mute(rx_mute), .rx_payload(rx_payload)
    );

    // Passive diagnostics: count CRC-valid EP1 tokens before the FSM,
    // data packets and local TX launches, without changing protocol behavior.
    reg [31:0] ep1_in_tokens, ep1_out_tokens, rx_data_count, tx_launch_count;
    reg [7:0] last_rx_pid;
    wire [15:0] diag_token = {packet_data[111:104],packet_data[119:112]};
    function [4:0] diag_crc5;
        input [10:0] payload;
        reg [4:0] c;
        integer i;
        begin
            c=5'h1f;
            for(i=0;i<11;i=i+1)
                c=(c[0]^payload[i]) ? (c>>1)^5'h14 : c>>1;
            diag_crc5=~c;
        end
    endfunction
    wire diag_ep1 = configured && packet_len==3 &&
                    diag_token[10:7]==1 && diag_token[6:0]==device_addr &&
                    diag_token[15:11]==diag_crc5(diag_token[10:0]);
    always @(posedge phy_clk or negedge core_rst_n) begin
        if(!core_rst_n) begin
            ep1_in_tokens<=0; ep1_out_tokens<=0; rx_data_count<=0;
            tx_launch_count<=0; last_rx_pid<=0;
        end else begin
            if(tx_oe && !tx_oe_d1) tx_launch_count<=tx_launch_count+1'b1;
            if(packet_valid) begin
                last_rx_pid<=packet_data[127:120];
                if(diag_ep1 && packet_data[127:120]==8'h69)
                    ep1_in_tokens<=ep1_in_tokens+1'b1;
                if(diag_ep1 && packet_data[127:120]==8'he1)
                    ep1_out_tokens<=ep1_out_tokens+1'b1;
                if((packet_data[127:120]==8'hc3 || packet_data[127:120]==8'h4b) &&
                   packet_len>=3 && data_crc_ok) rx_data_count<=rx_data_count+1'b1;
            end
        end
    end

    // Count every decoded host ACK, independently of the protocol FSM.
    // This includes EP0 and duplicate ACKs; compare deltas with HOSTACK/BIN.
    reg [31:0] raw_host_ack;
    always @(posedge phy_clk or negedge core_rst_n) begin
        if(!core_rst_n) raw_host_ack<=0;
        else if(packet_valid && packet_len==1 && packet_data[127:120]==8'hd2)
            raw_host_ack<=raw_host_ack+1'b1;
    end

    // Log only accepted eight-byte EP0 SETUP payloads. No token/ACK spam.
    // 64-entry FIFO; logging cannot backpressure the USB state machine.
    reg [63:0] fifo [0:63];
    reg [5:0] wr_ptr, rd_ptr;
    reg [6:0] used;
    reg [31:0] dropped;
    reg [25:0] interval;
    reg sending;
    reg boot_pending;
    wire status_due = interval == 26'd47999999;
    wire pop = !sending && !boot_pending && !status_due && used != 0;
    wire push = setup_log_valid && ((used < 64) || pop);
    wire [63:0] head = fifo[rd_ptr];

    always @(posedge phy_clk or negedge core_rst_n) begin
        if (!core_rst_n) begin
            wr_ptr <= 0; rd_ptr <= 0; used <= 0; dropped <= 0;
        end else begin
            if (push) begin
                fifo[wr_ptr] <= packet_data[119:56];
                wr_ptr <= wr_ptr + 1'b1;
            end
            if (pop) rd_ptr <= rd_ptr + 1'b1;
            case ({push,pop})
                2'b10: used <= used + 1'b1;
                2'b01: used <= used - 1'b1;
                default: ;
            endcase
            if (setup_log_valid && !push) dropped <= dropped + 1'b1;
        end
    end

    function [7:0] hexchar;
        input [3:0] n;
        begin hexchar = n < 10 ? 8'h30 + n : 8'h41 + (n - 10); end
    endfunction
    function [15:0] hex8;
        input [7:0] n;
        begin hex8 = {hexchar(n[7:4]),hexchar(n[3:0])}; end
    endfunction
    function [63:0] hex32;
        input [31:0] n;
        integer i;
        begin
            for (i=0; i<8; i=i+1)
                hex32[63-i*8 -: 8] = hexchar(n[31-i*4 -: 4]);
        end
    endfunction
    function [191:0] setup_hex;
        input [63:0] data;
        integer i;
        begin
            for(i=0;i<8;i=i+1)
                setup_hex[191-i*24 -:24]={8'h20,hex8(data[63-i*8 -:8])};
        end
    endfunction

    // ASCII output, 115200 8N1, 417 clocks per bit.
    // All fields are hexadecimal. A SETUP line has 31 characters.
    localparam STATUS_N = 380;
    localparam RX_N = 31;
    localparam BOOT_N = 41;
    localparam N = STATUS_N;
    // Unconditional one-second heartbeat, even if the host stops sending.
    // Counters are sampled together at message construction.
    reg [N*8-1:0] message;
    reg [8:0] remaining;
    reg [9:0] tx_shift;
    reg [3:0] bits_left;
    reg [8:0] baud_count;
    always @(posedge phy_clk or negedge core_rst_n) begin
        if (!core_rst_n) begin
            interval <= 0; sending <= 0; remaining <= 0;
            boot_pending <= 1'b1;
            message <= 0; tx_shift <= 10'h3ff; bits_left <= 0;
            baud_count <= 0; uart_txd <= 1;
        end else begin
            if (!status_due) interval <= interval + 1'b1;
            if (!sending) begin
                uart_txd <= 1;
                if (boot_pending) begin
                    boot_pending <= 1'b0;
                    message <= {8'h0d,8'h0a,"========== USB V0.92 START ==========",
                                8'h0d,8'h0a,{((N-BOOT_N)*8){1'b0}}};
                    remaining <= BOOT_N;
                    sending <= 1;
                end else if (status_due) begin
                    interval <= 0;
                    message <= {"V92 ATTACH=", (attached ? 8'h31 : 8'h30), " ",
                                "DP=", (sync2[1] ? 8'h31 : 8'h30),
                                " DM=", (sync2[0] ? 8'h31 : 8'h30),
                                " RESET=", hex32(resets),
                                " EDGE=", hex32(edges),
                                " SYNC=", hex32(sync_hits),
                                " BAD=", hex32(bad_packets),
                                " DROP=", hex32(dropped),
                                " ACK=", hex32(ack_count),
                                " CRCERR=", hex32(crc_errors),
                                " DESC=", hex32(desc_count),
                                " HOSTACK=", hex32(host_ack_count),
                                " STATUS=", hex32(status_count),
                                " ADDR=", hex8({1'b0,device_addr}),
                                " SETADDR=", hex32(address_count),
                                " CFG=", hex8({7'b0,configured}),
                                " SETCFG=", hex32(config_count),
                                " MSOK=", hex32(ms_ack_count),
                                " BOUT=", hex32(bulk_out_count),
                                " BIN=", hex32(bulk_in_count),
                                " DUP=", hex32(bulk_dup_count),
                                " FAULT=", hex8({6'b0,fault_code}),
                                " TXMAX=", hex32({16'b0,max_tx_cycles}),
                                " HACK=", hex32(raw_host_ack),
                                " ITOK=", hex32(ep1_in_tokens),
                                " OTOK=", hex32(ep1_out_tokens),
                                " RXDATA=", hex32(rx_data_count),
                                " TXPKT=", hex32(tx_launch_count),
                                " LASTPID=", hex8(last_rx_pid), 8'h0d,8'h0a};
                    remaining <= STATUS_N;
                    sending <= 1;
                end else if (pop) begin
                    message <= {"SETUP",setup_hex(head),
                                8'h0d,8'h0a,{((N-RX_N)*8){1'b0}}};
                    remaining <= RX_N;
                    sending <= 1;
                end
            end else if (bits_left == 0) begin
                if (remaining == 0) sending <= 0;
                else begin
                    tx_shift <= {1'b1,message[N*8-1 -: 8],1'b0};
                    message <= {message[N*8-9:0],8'h00};
                    remaining <= remaining - 1'b1;
                    bits_left <= 10; baud_count <= 0; uart_txd <= 0;
                end
            end else if (baud_count == 9'd416) begin
                baud_count <= 0;
                tx_shift <= {1'b1,tx_shift[9:1]};
                uart_txd <= tx_shift[1];
                bits_left <= bits_left - 1'b1;
            end else baud_count <= baud_count + 1'b1;
        end
    end
endmodule

// Experimental 48 MHz / 12 Mbps four-sample receiver.
// J=10, K=01, SE0=00, SE1=11. A phase accumulator samples near
// bit center and re-centers on every J/K transition. PLL supplies 48 MHz.
// Not a USB-compliant analog receiver or a verified production CDR.
module usb_fs_rx(
    input clk, input rst_n, input [1:0] line,
    output reg packet_valid, output reg [7:0] packet_len,
    output reg [127:0] packet_data,
    output reg [31:0] sync_hits, output reg [31:0] bad_packets,
    output reg data_crc_ok,
    input mute,
    output reg [511:0] rx_payload
);
    localparam J=2'b10, K=2'b01, SE0=2'b00;
    localparam IDLE=2'd0, SYNC=2'd1, DATA=2'd2, WAIT_J=2'd3;
    reg [1:0] state, prev_line, last_symbol;
    reg [1:0] phase;
    wire tick = phase == 2'd1;
    wire jk_edge = (prev_line==J && line==K) ||
                   (prev_line==K && line==J);
    reg [2:0] bit_index, ones;
    reg [7:0] shift;
    reg [1:0] se0_bits;
    reg [7:0] count;
    reg [127:0] capture;
    reg [511:0] payload_capture;
    reg pid_ok, is_sof;
    reg [15:0] crc16;
    function [15:0] crc16_byte;
        input [15:0] old_crc;
        input [7:0] value;
        integer i;
        reg [15:0] c;
        begin
            c = old_crc;
            for (i=0;i<8;i=i+1)
                c = (c[0] ^ value[i]) ? (c >> 1) ^ 16'ha001 : c >> 1;
            crc16_byte = c;
        end
    endfunction
    wire decoded = line == last_symbol;
    wire [7:0] byte_value = {decoded,shift[7:1]};

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= WAIT_J; prev_line <= SE0; last_symbol <= J;
            phase <= 0; bit_index <= 0; ones <= 0; shift <= 0;
            se0_bits <= 0; count <= 0; capture <= 0; payload_capture <= 0;
            pid_ok <= 0; is_sof <= 0;
            packet_valid <= 0; packet_len <= 0; packet_data <= 0; rx_payload <= 0;
            sync_hits <= 0; bad_packets <= 0;
            crc16 <= 16'hffff; data_crc_ok <= 0;
        end else begin
            prev_line <= line;
            packet_valid <= 0;
            if (mute) begin
                state <= WAIT_J;
                prev_line <= J;
            end else case (state)
                WAIT_J: if (line == J) state <= IDLE;
                IDLE: begin
                    if (prev_line == J && line == K) begin
                        state <= SYNC; phase <= 0;
                        last_symbol <= J; bit_index <= 0; shift <= 0;
                        ones <= 0; se0_bits <= 0; count <= 0;
                        capture <= 0; pid_ok <= 0; is_sof <= 0;
                        crc16 <= 16'hffff;
                    end else if (line != J) state <= WAIT_J;
                end
                SYNC, DATA: begin
                    if (jk_edge) phase <= 0;
                    else begin
                        phase <= phase + 1'b1;
                        if (tick) begin
                            if (line == SE0) begin
                                if (state == SYNC || se0_bits == 2) begin
                                    state <= WAIT_J;
                                    if (state == DATA)
                                        bad_packets <= bad_packets + 1'b1;
                                end else se0_bits <= se0_bits + 1'b1;
                            end else if (se0_bits != 0) begin
                                // EOP: two SE0 bit samples followed by J.
                                if (line == J && se0_bits == 2 &&
                                    state == DATA && bit_index == 0 &&
                                    ones != 6 && count != 0 && pid_ok) begin
                                    if (!is_sof) begin
                                        packet_valid <= 1;
                                        packet_len <= count;
                                        packet_data <= capture;
                                        rx_payload <= payload_capture;
                                        data_crc_ok <= crc16 == 16'hb001;
                                    end
                                end else bad_packets <= bad_packets + 1'b1;
                                state <= line == J ? IDLE : WAIT_J;
                            end else if (line != J && line != K) begin
                                if (state == DATA)
                                    bad_packets <= bad_packets + 1'b1;
                                state <= WAIT_J;
                            end else begin
                                last_symbol <= line;
                                if (state == SYNC) begin
                                    shift <= byte_value;
                                    bit_index <= bit_index + 1'b1;
                                    if (bit_index == 7) begin
                                        if (byte_value == 8'h80) begin
                                            state <= DATA; ones <= 1;
                                            sync_hits <= sync_hits + 1'b1;
                                        end else state <= WAIT_J;
                                    end
                                end else if (ones == 6) begin
                                    if (!decoded) ones <= 0;
                                    else begin
                                        bad_packets <= bad_packets + 1'b1;
                                        state <= WAIT_J;
                                    end
                                end else begin
                                    ones <= decoded ? ones + 1'b1 : 3'd0;
                                    shift <= byte_value;
                                    bit_index <= bit_index + 1'b1;
                                    if (bit_index == 7) begin
                                        if (count == 0) begin
                                            pid_ok <= byte_value[7:4] ==
                                                      ~byte_value[3:0];
                                            is_sof <= byte_value == 8'ha5;
                                        end
                                        if (count != 0)
                                            crc16 <= crc16_byte(crc16,byte_value);
                                        if (count < 16)
                                            capture[127-count*8 -: 8] <= byte_value;
                                        // Skip PID; capture up to 64 bytes LSB first.
                                        // Trailing CRC bytes for short packets are outside payload_len.
                                        if (count >= 1 && count <= 64)
                                            payload_capture[(count-1)*8 +: 8] <= byte_value;
                                        if (count != 255) count <= count + 1'b1;
                                    end
                                end
                            end
                        end
                    end
                end
                default: state <= WAIT_J;
            endcase
        end
    end
endmodule

// Deliberate software-controlled connect/disconnect (bench-only).
// The high-Z state removes the external pull-up. It must never be tied
// directly to VCCO or D+ without the 1.5 kOhm series pull-up resistor.
module usb_attach #(
    parameter integer ATTACH_CYCLES = 48000000
)(
    input wire clk, input wire rst_n,
    output reg attached,
    output wire pullup_pin
);
    reg [25:0] delay_count;
    initial begin
        attached = 1'b0;
        delay_count = 26'd0;
    end
    assign pullup_pin = (rst_n && attached) ? 1'b1 : 1'bz;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            delay_count <= 0;
            attached <= 0;
        end else if (!attached) begin
            if (delay_count == ATTACH_CYCLES - 1)
                attached <= 1;
            else delay_count <= delay_count + 1'b1;
        end
    end
endmodule

// Independent pin-drive guard. At 12 Mb/s a maximum-size FS data packet,
// including worst-case bit stuffing and EOP, is under 55 us.
// 3168 clocks at 48 MHz = 66 us. This is a fault bound, not a USB timer.
// Compare synchronized pin levels against equally delayed transmit symbols.
// Four consecutive mismatching clocks reject isolated sampling skew.
// Readback is only a digital diagnostic; electrical contention can be invisible.
module usb_tx_guard #(
    parameter integer MAX_TX_CYCLES=3168,
    parameter integer MISMATCH_CYCLES=4
)(
    input clk, input rst_n, input tx_oe,
    input [1:0] tx_symbol, input [1:0] sampled_line,
    output reg [1:0] fault_code,
    output reg [15:0] max_tx_cycles
);
    reg [1:0] expected1, expected2;
    reg oe1, oe2;
    reg [15:0] drive_cycles;
    reg [7:0] mismatch_cycles;
    always @(posedge clk or negedge rst_n) begin
        if(!rst_n) begin
            expected1<=0; expected2<=0; oe1<=0; oe2<=0;
            drive_cycles<=0; mismatch_cycles<=0;
            fault_code<=0; max_tx_cycles<=0;
        end else begin
            expected1<=tx_symbol; expected2<=expected1;
            oe1<=tx_oe; oe2<=oe1;
            if(fault_code==0) begin
                if(tx_oe) begin
                    drive_cycles<=drive_cycles+1'b1;
                    if(drive_cycles>=max_tx_cycles)
                        max_tx_cycles<=drive_cycles+1'b1;
                    if(drive_cycles>=MAX_TX_CYCLES-1) fault_code<=1;
                end else drive_cycles<=0;
                if(oe2 && sampled_line!=expected2) begin
                    mismatch_cycles<=mismatch_cycles+1'b1;
                    if(mismatch_cycles>=MISMATCH_CYCLES-1) fault_code<=2;
                end else mismatch_cycles<=0;
            end
        end
    end
endmodule
