// Only ACK a valid address-zero EP0 SETUP + DATA0 transaction.
// No unsolicited transmission, no descriptor response.
module usb_setup_ack(
    input clk, input rst_n, input [1:0] line,
    input packet_valid, input [7:0] packet_len,
    input [127:0] packet_data, input data_crc_ok,
    output reg tx_oe, output reg [1:0] tx_line,
    output reg [31:0] ack_count, output reg [31:0] crc_errors
);
    localparam J=2'b10, K=2'b01, SE0=2'b00;
    localparam LISTEN=0, TURN=1, SEND=2, EOP0=3, EOP1=4, EOPJ=5;
    reg [2:0] state;
    reg pending_setup;
    reg [9:0] timeout_count;
    reg [3:0] turnaround;
    reg [4:0] bit_index;
    reg [5:0] phase;
    wire [6:0] phase_next = {1'b0,phase} + 7'd12;
    wire bit_end = phase_next >= 50;
    // SYNC 80 followed by ACK D2, LSB first. No stuffing needed for
    // this particular fixed sequence, including SYNC.
    localparam [15:0] ACK_BITS = 16'hd280;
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
    wire [15:0] token_word = {packet_data[111:104],packet_data[119:112]};
    wire token_crc_ok = token_word[15:11] == token_crc5(token_word[10:0]);
    always @(posedge clk or negedge rst_n) begin
        if(!rst_n) begin
            state<=LISTEN; pending_setup<=0; timeout_count<=0;
            turnaround<=0; bit_index<=0; phase<=0;
            tx_oe<=0; tx_line<=J; ack_count<=0; crc_errors<=0;
        end else begin
            case(state)
                LISTEN: begin
                    tx_oe<=0;
                    if(pending_setup) begin
                        if(timeout_count==999) pending_setup<=0;
                        else timeout_count<=timeout_count+1'b1;
                    end
                    if(packet_valid) begin
                        pending_setup<=0;
                        if(packet_len==3 && packet_data[127:120]==8'h2d) begin
                            if(!token_crc_ok) crc_errors<=crc_errors+1'b1;
                            else if(token_word[10:0]==0) begin
                                pending_setup<=1; timeout_count<=0;
                            end
                        end else if(pending_setup && timeout_count<999 &&
                            packet_len==11 && packet_data[127:120]==8'hc3) begin
                            if(!data_crc_ok) crc_errors<=crc_errors+1'b1;
                            else begin state<=TURN; turnaround<=0; end
                        end
                    end
                end
                TURN: begin
                    // Check synchronized line remains idle before driving.
                    if(line!=J) state<=LISTEN;
                    else if(turnaround==7) begin
                        state<=SEND; tx_oe<=1; tx_line<=K;
                        phase<=0; bit_index<=0;
                        ack_count<=ack_count+1'b1;
                    end else turnaround<=turnaround+1'b1;
                end
                SEND,EOP0,EOP1,EOPJ: begin
                    phase<=bit_end ? phase_next-7'd50 : phase_next[5:0];
                    if(bit_end) begin
                        case(state)
                            SEND: if(bit_index==15) begin
                                state<=EOP0; tx_line<=SE0;
                            end else begin
                                bit_index<=bit_index+1'b1;
                                if(!ACK_BITS[bit_index+1'b1]) tx_line<=~tx_line;
                            end
                            EOP0: state<=EOP1;
                            EOP1: begin state<=EOPJ; tx_line<=J; end
                            EOPJ: begin state<=LISTEN; tx_oe<=0; end
                            default: begin state<=LISTEN; tx_oe<=0; end
                        endcase
                    end
                end
                default: begin state<=LISTEN; tx_oe<=0; pending_setup<=0; end
            endcase
        end
    end
endmodule
