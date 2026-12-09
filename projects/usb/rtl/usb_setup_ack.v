// EP0 bring-up: GET_DESCRIPTOR(Device), status OUT and SET_ADDRESS.
// Keep the proven 50 MHz turnaround; do not advance on unacknowledged IN.
module usb_setup_ack(
    input clk, input rst_n, input [1:0] line,
    input packet_valid, input [7:0] packet_len,
    input [127:0] packet_data, input data_crc_ok,
    output wire tx_oe, output wire [1:0] tx_line,
    output reg [31:0] ack_count, output reg [31:0] crc_errors,
    input bus_reset,
    output reg [31:0] desc_count, host_ack_count, status_count,
    output reg [6:0] device_addr,
    output reg [31:0] address_count
);
    localparam J=2'b10;
    localparam LISTEN=2'd0, TURN=2'd1, WAIT_TX=2'd2;
    localparam REPLY_ACK=2'd0, REPLY_DESC=2'd1, REPLY_STATUS=2'd2, REPLY_ADDR=2'd3;
    reg [1:0] state, reply;
    reg pending_setup, pending_out, desc_ready, status_ready, awaiting_ack;
    reg [9:0] token_timeout, ack_timeout;
    reg [3:0] turnaround;
    reg [4:0] desc_len;
    reg [6:0] pending_addr;
    reg address_ready;
    // 18 bytes, byte zero at LSB. Bench test identity only, no strings.
    // bcdUSB=2.00, EP0 MPS=64, VID=1209 PID=0001, one configuration.
    localparam [143:0] DEVICE_DESC = {
        8'h01,8'h00,8'h00,8'h00,8'h00,8'h01,8'h00,8'h01,
        8'h12,8'h09,8'h40,8'h00,8'h00,8'h00,8'h02,8'h00,
        8'h01,8'h12
    };
    function [4:0] token_crc5;
        input [10:0] payload;
        reg [4:0] c;
        integer i;
        begin
            c=5'h1f;
            for(i=0;i<11;i=i+1)
                c=(c[0]^payload[i]) ? (c>>1)^5'h14 : c>>1;
            token_crc5=~c;
        end
    endfunction
    wire [7:0] pid = packet_data[127:120];
    wire [15:0] token_word = {packet_data[111:104],packet_data[119:112]};
    wire token_crc_ok = token_word[15:11] == token_crc5(token_word[10:0]);
    wire ep0_token = packet_len==3 && token_word[10:7]==0 && token_word[6:0]==device_addr;
    wire [15:0] request_len = {packet_data[63:56],packet_data[71:64]};
    wire device_request = packet_data[119:72]==48'h800600010000 &&
                          request_len!=0;
    // SET_ADDRESS: recipient=device, wValue=0..127, wIndex=wLength=0.
    wire address_request = packet_data[119:104]==16'h0005 &&
                           !packet_data[103] && packet_data[95:56]==40'b0;
    wire tx_start = state==TURN && turnaround==7 && line==J && !bus_reset;
    wire tx_done;
    usb_fs_tx tx (
        .clk(clk), .rst_n(rst_n), .abort_tx(bus_reset), .start(tx_start),
        .pid((reply==REPLY_DESC || reply==REPLY_ADDR) ? 8'h4b : 8'hd2),
        .payload(DEVICE_DESC),
        .payload_len(reply==REPLY_DESC ? desc_len : 5'd0),
        .with_crc(reply==REPLY_DESC || reply==REPLY_ADDR),
        .oe(tx_oe), .symbol(tx_line), .done(tx_done)
    );
    always @(posedge clk or negedge rst_n) begin
        if(!rst_n) begin
            state<=LISTEN; reply<=REPLY_ACK; turnaround<=0;
            pending_setup<=0; pending_out<=0; desc_ready<=0;
            status_ready<=0; awaiting_ack<=0;
            token_timeout<=0; ack_timeout<=0; desc_len<=0;
            ack_count<=0; crc_errors<=0; desc_count<=0;
            host_ack_count<=0; status_count<=0;
            device_addr<=0; pending_addr<=0; address_ready<=0; address_count<=0;
        end else if(bus_reset) begin
            state<=LISTEN; reply<=REPLY_ACK; turnaround<=0;
            pending_setup<=0; pending_out<=0; desc_ready<=0;
            status_ready<=0; awaiting_ack<=0;
            token_timeout<=0; ack_timeout<=0; desc_len<=0;
            device_addr<=0; pending_addr<=0; address_ready<=0;
        end else begin
            if(pending_setup || pending_out) begin
                if(token_timeout==999) begin pending_setup<=0; pending_out<=0; end
                else token_timeout<=token_timeout+1'b1;
            end
            if(awaiting_ack) begin
                if(ack_timeout==999) awaiting_ack<=0;
                else ack_timeout<=ack_timeout+1'b1;
            end
            case(state)
                LISTEN: if(packet_valid) begin
                    pending_setup<=0; pending_out<=0; awaiting_ack<=0;
                    if(pid==8'h2d && packet_len==3) begin
                        if(!token_crc_ok) crc_errors<=crc_errors+1'b1;
                        else if(ep0_token) begin
                            pending_setup<=1; token_timeout<=0;
                            desc_ready<=0; status_ready<=0; address_ready<=0;
                        end
                    end else if(pending_setup && token_timeout<999 &&
                                pid==8'hc3 && packet_len==11) begin
                        if(!data_crc_ok) crc_errors<=crc_errors+1'b1;
                        else begin
                            desc_ready<=device_request;
                            address_ready<=address_request;
                            pending_addr<=packet_data[102:96];
                            desc_len<=request_len>18 ? 5'd18 : request_len[4:0];
                            reply<=REPLY_ACK; state<=TURN; turnaround<=0;
                        end
                    end else if(pid==8'h69 && packet_len==3) begin
                        if(!token_crc_ok) crc_errors<=crc_errors+1'b1;
                        else if(ep0_token && desc_ready) begin
                            reply<=REPLY_DESC; state<=TURN; turnaround<=0;
                        end else if(ep0_token && address_ready) begin
                            reply<=REPLY_ADDR; state<=TURN; turnaround<=0;
                        end
                    end else if(awaiting_ack && ack_timeout<999 && pid==8'hd2 && packet_len==1) begin
                        if(reply==REPLY_ADDR && address_ready) begin
                            device_addr<=pending_addr;
                            address_ready<=0;
                            address_count<=address_count+1'b1;
                        end else if(reply==REPLY_DESC) begin
                            desc_ready<=0; status_ready<=1;
                            host_ack_count<=host_ack_count+1'b1;
                        end
                    end else if(pid==8'he1 && packet_len==3) begin
                        if(!token_crc_ok) crc_errors<=crc_errors+1'b1;
                        else if(ep0_token && status_ready) begin
                            pending_out<=1; token_timeout<=0;
                        end
                    end else if(pending_out && token_timeout<999 &&
                                pid==8'h4b && packet_len==3) begin
                        if(!data_crc_ok) crc_errors<=crc_errors+1'b1;
                        else begin reply<=REPLY_STATUS; state<=TURN; turnaround<=0; end
                    end
                end
                TURN: begin
                    if(line!=J) state<=LISTEN;
                    else if(tx_start) begin
                        state<=WAIT_TX;
                        if(reply==REPLY_DESC) desc_count<=desc_count+1'b1;
                        else if(reply!=REPLY_ADDR) begin
                            ack_count<=ack_count+1'b1;
                            if(reply==REPLY_STATUS) status_count<=status_count+1'b1;
                        end
                    end else turnaround<=turnaround+1'b1;
                end
                WAIT_TX: if(tx_done) begin
                    state<=LISTEN;
                    if(reply==REPLY_DESC || reply==REPLY_ADDR) begin awaiting_ack<=1; ack_timeout<=0; end
                end
                default: state<=LISTEN;
            endcase
        end
    end
endmodule

// Generic FS packet serializer (0..18 payload bytes).
// Payload LSB byte first. CRC16 is accumulated as payload bits are sent.
// Bit stuffing spans SYNC/PID/data/CRC, including before EOP.
module usb_fs_tx(
    input clk, input rst_n, input abort_tx, input start,
    input [7:0] pid, input [143:0] payload,
    input [4:0] payload_len, input with_crc,
    output reg oe, output reg [1:0] symbol, output reg done
);
    localparam J=2'b10, K=2'b01, SE0=2'b00;
    localparam IDLE=3'd0, BITS=3'd1, EOP0=3'd2, EOP1=3'd3, EOPJ=3'd4;
    reg [2:0] state, ones;
    reg [5:0] phase;
    reg [159:0] shifter;
    reg [7:0] bits_left, payload_bits;
    reg [4:0] crc_left;
    reg [15:0] crc;
    wire [6:0] next_phase = {1'b0,phase}+7'd12;
    wire bit_end = next_phase>=50;
    wire next_bit = bits_left!=0 ? shifter[0] : ~crc[0];
    always @(posedge clk or negedge rst_n) begin
        if(!rst_n) begin
            state<=IDLE; oe<=0; symbol<=J; done<=0;
            ones<=0; phase<=0; shifter<=0; bits_left<=0;
            payload_bits<=0; crc_left<=0; crc<=16'hffff;
        end else if(abort_tx) begin
            state<=IDLE; oe<=0; symbol<=J; done<=0;
        end else begin
            done<=0;
            if(state==IDLE) begin
                oe<=0;
                if(start) begin
                    state<=BITS; oe<=1; symbol<=K; phase<=0; ones<=0;
                    // First SYNC bit already driven (zero = J to K).
                    shifter<={1'b0,payload,pid,7'h40};
                    payload_bits<={payload_len,3'b000};
                    bits_left<=8'd15+{payload_len,3'b000};
                    crc_left<=with_crc ? 5'd16 : 5'd0;
                    crc<=16'hffff;
                end
            end else begin
                phase<=bit_end ? next_phase-7'd50 : next_phase[5:0];
                if(bit_end) begin
                    case(state)
                        BITS: begin
                            if(ones==6) begin symbol<=~symbol; ones<=0; end
                            else if(bits_left!=0 || crc_left!=0) begin
                                if(!next_bit) symbol<=~symbol;
                                ones<=next_bit ? ones+1'b1 : 3'd0;
                                if(bits_left!=0) begin
                                    if(bits_left<=payload_bits)
                                        crc<=(crc[0]^shifter[0]) ? (crc>>1)^16'ha001 : crc>>1;
                                    shifter<={1'b0,shifter[159:1]};
                                    bits_left<=bits_left-1'b1;
                                end else begin
                                    crc<=crc>>1; crc_left<=crc_left-1'b1;
                                end
                            end else begin state<=EOP0; symbol<=SE0; end
                        end
                        EOP0: state<=EOP1;
                        EOP1: begin state<=EOPJ; symbol<=J; end
                        EOPJ: begin state<=IDLE; oe<=0; done<=1; end
                        default: begin state<=IDLE; oe<=0; end
                    endcase
                end
            end
        end
    end
endmodule
