// EP0 enumeration and EP1 two-packet Bulk loopback.
// Keep the proven 48 MHz turnaround; do not advance on unacknowledged IN.
module usb_setup_ack(
    input clk, input rst_n, input [1:0] line,
    input packet_valid, input [7:0] packet_len,
    input [127:0] packet_data, input data_crc_ok,
    output wire tx_oe, output wire [1:0] tx_line,
    output reg [31:0] ack_count, output reg [31:0] crc_errors,
    input bus_reset,
    output reg [31:0] desc_count, host_ack_count, status_count,
    output reg [6:0] device_addr,
    output reg [31:0] address_count,
    output reg configured,
    output reg [31:0] config_count,
    output wire setup_log_valid,
    output reg [31:0] ms_ack_count,
    input [511:0] rx_payload,
    output reg [31:0] bulk_out_count, bulk_in_count, bulk_dup_count
);
    localparam J=2'b10;
    localparam LISTEN=2'd0, TURN=2'd1, WAIT_TX=2'd2;
    localparam REPLY_ACK=3'd0, REPLY_DESC=3'd1, REPLY_STATUS=3'd2,
               REPLY_ADDR=3'd3, REPLY_CONFIG=3'd4, REPLY_STALL=3'd5, REPLY_NAK=3'd6, REPLY_BULK=3'd7;
    reg [1:0] state;
    reg [2:0] reply;
    reg pending_setup, pending_out, desc_ready, status_ready, awaiting_ack;
    reg [11:0] token_timeout;
    reg [9:0] ack_timeout;
    reg [3:0] turnaround;
    // EP0 control read: advance only after host ACK.
    reg [7:0] desc_remaining;
    wire [6:0] desc_len = desc_remaining>64 ? 7'd64 : desc_remaining[6:0];
    reg [511:0] desc_payload;
    reg desc_toggle, ms_read, ms_full;
    reg [1:0] ms_chunk;
    reg config_ready, pending_config, stall_ready, pending_bulk_out, pending_stall_out;
    reg [6:0] pending_addr;
    reg address_ready;
    reg bulk_full, bulk_out_toggle, bulk_in_toggle;
    reg [6:0] bulk_len;
    reg [511:0] bulk_buffer;
    // Head is immutable until a valid IN ACK. Tail provides space for
    // the next OUT even when the previous IN ACK was lost.
    reg bulk_tail_full;
    reg [6:0] bulk_tail_len;
    reg [511:0] bulk_tail_buffer;
    reg clear_ready, clear_in;
    // USB 2.10 advertises BOS support; bcdDevice 1.02 avoids old OS descriptor cache.
    // VID/PID retained for local bench use. iManufacturer=1, iProduct=2.
    localparam [143:0] DEVICE_DESC = 144'h010002010102000112094000000002100112;
    // Configuration + interface + Bulk OUT 01 + Bulk IN 81 (32 bytes).
    // Board is self-powered; no VBUS current drawn. No strings.
    localparam [255:0] CONFIG_DESC = 256'h0000400281050700004002010507000000ff020000040900c000010100200209;
    // Single-function device: device-level compatible ID and REG_MULTI_SZ
    // DeviceInterfaceGUIDs. 162 bytes, delivered in 64/64/34 byte packets.
    localparam [383:0] BOS_DESC = 384'h000000000000000000000000000000002100a2060300009f8a649e9d65d29c4cc74589d8dd60df0005101c0100210f05;
    localparam [511:0] MS_OS_0 = 512'h00610066007200650074006e0049006500630069007600650044002a000700040084000000000000000000004253554e49570003001400a2060300000000000a;
    localparam [511:0] MS_OS_1 = 512'h003200360042002d0031003800420034002d0046004400310034002d00330037004400320037003300440038007b005000000073004400490055004700650063;
    localparam [511:0] MS_OS_2 = 512'h00000000000000000000000000000000000000000000000000000000000000000000007d003100370037003000420039004300330045003200370039002d0044;
    localparam [383:0] LANG_DESC = 384'h04090304;
    localparam [383:0] MFR_DESC = 384'h00000000000000000000000000000000000000000000000000000000000000620061004c002000410047005000460312;
    localparam [383:0] PRODUCT_DESC = 384'h00000000000000000000000000000000000000000000000000000042005300550020004700300035004c004700500316;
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
    wire config_desc_request = packet_data[119:72]==48'h800600020000 && request_len!=0;
    wire bos_request = packet_data[119:72]==48'h8006000f0000 && request_len!=0;
    wire ms_os_request = packet_data[119:72]==48'hc02100000700 && request_len!=0;
    wire lang_request = packet_data[119:72]==48'h800600030000 && request_len!=0;
    wire mfr_request = packet_data[119:88]==32'h80060103 &&
                       (packet_data[87:72]==16'h0904 || packet_data[87:72]==0) && request_len!=0;
    wire product_request = packet_data[119:88]==32'h80060203 &&
                           (packet_data[87:72]==16'h0904 || packet_data[87:72]==0) && request_len!=0;
    wire extra_desc_request = bos_request || ms_os_request || lang_request ||
                              mfr_request || product_request;
    wire set_config_request = packet_data[119:104]==16'h0009 &&
                              packet_data[103:96]<=1 && packet_data[95:56]==0 &&
                              device_addr!=0;
    wire get_config_request = packet_data[119:56]==64'h8008000000000100 && device_addr!=0;
    wire get_status_device = packet_data[119:56]==64'h8000000000000200;
    wire get_status_interface = packet_data[119:56]==64'h8100000000000200 && configured;
    wire get_status_endpoint = packet_data[119:104]==16'h8200 &&
                               packet_data[103:88]==0 &&
                               packet_data[79:56]==24'h000200 &&
                               (packet_data[87:80]==0 || packet_data[87:80]==8'h80 ||
                                (configured && (packet_data[87:80]==1 || packet_data[87:80]==8'h81)));
    wire get_interface_request = packet_data[119:56]==64'h810a000000000100 && configured;
    wire set_interface_request = packet_data[119:56]==64'h010b000000000000 && configured;
    wire clear_halt_request = configured &&
        (packet_data[119:56]==64'h0201000001000000 ||
         packet_data[119:56]==64'h0201000081000000);
    wire bulk_token = packet_len==3 && token_word[10:7]==1 &&
                      token_word[6:0]==device_addr && configured;
    // Accepted SETUP payload event, independent of UART availability.
    assign setup_log_valid = rst_n && !bus_reset && state==LISTEN &&
                             packet_valid && pending_setup && token_timeout<4095 &&
                             pid==8'hc3 && packet_len==11 && data_crc_ok;
    wire tx_start = state==TURN && turnaround==7 && line==J && !bus_reset;
    wire tx_done;
    usb_fs_tx tx (
        .clk(clk), .rst_n(rst_n), .abort_tx(bus_reset), .start(tx_start),
        .pid(reply==REPLY_STALL ? 8'h1e : reply==REPLY_NAK ? 8'h5a :
             reply==REPLY_BULK ? (bulk_in_toggle ? 8'h4b : 8'hc3) :
             reply==REPLY_DESC ? (desc_toggle ? 8'h4b : 8'hc3) :
             (reply==REPLY_ADDR || reply==REPLY_CONFIG) ? 8'h4b : 8'hd2),
        .payload(reply==REPLY_BULK ? bulk_buffer : desc_payload),
        .payload_len(reply==REPLY_BULK ? bulk_len : reply==REPLY_DESC ? desc_len : 7'd0),
        .with_crc(reply==REPLY_DESC || reply==REPLY_ADDR || reply==REPLY_CONFIG || reply==REPLY_BULK),
        .oe(tx_oe), .symbol(tx_line), .done(tx_done)
    );
    always @(posedge clk or negedge rst_n) begin
        if(!rst_n) begin
            state<=LISTEN; reply<=REPLY_ACK; turnaround<=0;
            pending_setup<=0; pending_out<=0; desc_ready<=0;
            status_ready<=0; awaiting_ack<=0;
            token_timeout<=0; ack_timeout<=0; desc_remaining<=0;
            desc_toggle<=1; ms_read<=0; ms_full<=0; ms_chunk<=0;
            ack_count<=0; crc_errors<=0; desc_count<=0; ms_ack_count<=0;
            bulk_out_count<=0; bulk_in_count<=0; bulk_dup_count<=0;
            host_ack_count<=0; status_count<=0;
            device_addr<=0; pending_addr<=0; address_ready<=0; address_count<=0;
            configured<=0; config_count<=0; config_ready<=0; pending_config<=0;
            stall_ready<=0; pending_bulk_out<=0; pending_stall_out<=0; desc_payload<=0;
            bulk_full<=0; bulk_out_toggle<=0; bulk_in_toggle<=0; bulk_len<=0;
            bulk_buffer<=0; bulk_tail_full<=0; bulk_tail_len<=0; bulk_tail_buffer<=0;
            clear_ready<=0; clear_in<=0;
        end else if(bus_reset) begin
            state<=LISTEN; reply<=REPLY_ACK; turnaround<=0;
            pending_setup<=0; pending_out<=0; desc_ready<=0;
            status_ready<=0; awaiting_ack<=0;
            token_timeout<=0; ack_timeout<=0; desc_remaining<=0;
            desc_toggle<=1; ms_read<=0; ms_full<=0; ms_chunk<=0;
            device_addr<=0; pending_addr<=0; address_ready<=0;
            configured<=0; config_ready<=0; pending_config<=0;
            stall_ready<=0; pending_bulk_out<=0; pending_stall_out<=0; desc_payload<=0;
            bulk_full<=0; bulk_out_toggle<=0; bulk_in_toggle<=0; bulk_len<=0;
            bulk_buffer<=0; bulk_tail_full<=0; bulk_tail_len<=0; bulk_tail_buffer<=0;
            clear_ready<=0; clear_in<=0;
        end else begin
            if(pending_setup || pending_out || pending_bulk_out || pending_stall_out) begin
                if(token_timeout==4095) begin pending_setup<=0; pending_out<=0;
                    pending_bulk_out<=0; pending_stall_out<=0; end
                else token_timeout<=token_timeout+1'b1;
            end
            if(awaiting_ack) begin
                if(ack_timeout==191) awaiting_ack<=0;
                else ack_timeout<=ack_timeout+1'b1;
            end
            case(state)
                LISTEN: if(packet_valid) begin
                    pending_setup<=0; pending_out<=0; awaiting_ack<=0;
                    pending_bulk_out<=0; pending_stall_out<=0;
                    if(pid==8'h2d && packet_len==3) begin
                        if(!token_crc_ok) crc_errors<=crc_errors+1'b1;
                        else if(ep0_token) begin
                            pending_setup<=1; token_timeout<=0;
                            desc_ready<=0; status_ready<=0; address_ready<=0;
                            config_ready<=0; stall_ready<=0; clear_ready<=0;
                            desc_toggle<=1; ms_read<=0; ms_full<=0; ms_chunk<=0;
                        end
                    end else if(pending_setup && token_timeout<4095 &&
                                pid==8'hc3 && packet_len==11) begin
                        if(!data_crc_ok) crc_errors<=crc_errors+1'b1;
                        else begin
                            ms_read<=ms_os_request;
                            ms_full<=ms_os_request && request_len>=162;
                            desc_ready<=device_request || config_desc_request || extra_desc_request || get_config_request ||
                                        get_status_device || get_status_interface ||
                                        get_status_endpoint || get_interface_request;
                            address_ready<=address_request;
                            pending_addr<=packet_data[102:96];
                            config_ready<=set_config_request || set_interface_request || clear_halt_request;
                            clear_ready<=clear_halt_request; clear_in<=packet_data[87];
                            pending_config<=set_interface_request ? configured : packet_data[96];
                            stall_ready<=!(device_request || config_desc_request || extra_desc_request || get_config_request ||
                                          get_status_device || get_status_interface || get_status_endpoint ||
                                          get_interface_request || address_request ||
                                          set_config_request || set_interface_request || clear_halt_request);
                            if(device_request) begin
                                desc_payload<={368'b0,DEVICE_DESC};
                                desc_remaining<=request_len>18 ? 6'd18 : request_len[5:0];
                            end else if(config_desc_request) begin
                                desc_payload<=CONFIG_DESC;
                                desc_remaining<=request_len>32 ? 6'd32 : request_len[5:0];
                            end else if(bos_request) begin
                                desc_payload<=BOS_DESC;
                                desc_remaining<=request_len>33 ? 6'd33 : request_len[5:0];
                            end else if(ms_os_request) begin
                                desc_payload<=MS_OS_0;
                                desc_remaining<=request_len>162 ? 8'd162 : request_len[7:0];
                            end else if(lang_request) begin
                                desc_payload<=LANG_DESC;
                                desc_remaining<=request_len>4 ? 6'd4 : request_len[5:0];
                            end else if(mfr_request) begin
                                desc_payload<=MFR_DESC;
                                desc_remaining<=request_len>18 ? 6'd18 : request_len[5:0];
                            end else if(product_request) begin
                                desc_payload<=PRODUCT_DESC;
                                desc_remaining<=request_len>22 ? 6'd22 : request_len[5:0];
                            end else if(get_config_request) begin
                                desc_payload<={511'b0,configured}; desc_remaining<=1;
                            end else if(get_interface_request) begin
                                desc_payload<=0; desc_remaining<=1;
                            end else begin
                                desc_payload<={511'b0,get_status_device}; desc_remaining<=2;
                            end
                            reply<=REPLY_ACK; state<=TURN; turnaround<=0;
                        end
                    end else if(pid==8'h69 && packet_len==3) begin
                        if(!token_crc_ok) crc_errors<=crc_errors+1'b1;
                        else if(ep0_token && desc_ready) begin
                            reply<=REPLY_DESC; state<=TURN; turnaround<=0;
                        end else if(ep0_token && address_ready) begin
                            reply<=REPLY_ADDR; state<=TURN; turnaround<=0;
                        end else if(ep0_token && config_ready) begin
                            reply<=REPLY_CONFIG; state<=TURN; turnaround<=0;
                        end else if(ep0_token && stall_ready) begin
                            reply<=REPLY_STALL; state<=TURN; turnaround<=0;
                        end else if(bulk_token) begin
                            reply<=bulk_full ? REPLY_BULK : REPLY_NAK; state<=TURN; turnaround<=0;
                        end
                    end else if(awaiting_ack && ack_timeout<191 && pid==8'hd2 && packet_len==1) begin
                        if(reply==REPLY_ADDR && address_ready) begin
                            device_addr<=pending_addr;
                            address_ready<=0;
                            address_count<=address_count+1'b1;
                            configured<=0; bulk_full<=0; bulk_tail_full<=0; bulk_in_toggle<=0; bulk_out_toggle<=0;
                        end else if(reply==REPLY_CONFIG && config_ready) begin
                            config_ready<=0;
                            if(clear_ready) begin
                                clear_ready<=0;
                                if(clear_in) bulk_in_toggle<=0;
                                else bulk_out_toggle<=0;
                            end else begin
                                configured<=pending_config;
                                config_count<=config_count+1'b1;
                                bulk_full<=0; bulk_tail_full<=0; bulk_in_toggle<=0; bulk_out_toggle<=0;
                            end
                        end else if(reply==REPLY_BULK && bulk_full) begin
                            // Commit exactly one queued IN, only after host ACK.
                            if(bulk_tail_full) begin
                                bulk_buffer<=bulk_tail_buffer;
                                bulk_len<=bulk_tail_len;
                                bulk_tail_full<=0;
                            end else bulk_full<=0;
                            bulk_in_toggle<=~bulk_in_toggle;
                            bulk_in_count<=bulk_in_count+1'b1;
                        end else if(reply==REPLY_DESC) begin
                            host_ack_count<=host_ack_count+1'b1;
                            if(desc_remaining>64) begin
                                desc_remaining<=desc_remaining-8'd64;
                                desc_toggle<=~desc_toggle;
                                ms_chunk<=ms_chunk+1'b1;
                                desc_payload<=ms_chunk==0 ? MS_OS_1 : MS_OS_2;
                            end else begin
                                desc_remaining<=0;
                                desc_ready<=0; status_ready<=1;
                                if(ms_read && ms_full) ms_ack_count<=ms_ack_count+1'b1;
                            end
                        end
                    end else if(pid==8'he1 && packet_len==3) begin
                        if(!token_crc_ok) crc_errors<=crc_errors+1'b1;
                        else if(ep0_token && status_ready) begin
                            pending_out<=1; token_timeout<=0;
                        end else if(ep0_token && stall_ready) begin
                            pending_stall_out<=1; token_timeout<=0;
                        end else if(bulk_token) begin
                            pending_bulk_out<=1; token_timeout<=0;
                        end
                    end else if(pending_out && token_timeout<4095 &&
                                pid==8'h4b && packet_len==3) begin
                        if(!data_crc_ok) crc_errors<=crc_errors+1'b1;
                        else begin reply<=REPLY_STATUS; state<=TURN; turnaround<=0; end
                    end else if((pending_bulk_out || pending_stall_out) && token_timeout<4095 &&
                                (pid==8'hc3 || pid==8'h4b) && packet_len>=3 && packet_len<=67) begin
                        if(!data_crc_ok) crc_errors<=crc_errors+1'b1;
                        else begin
                            if(pending_stall_out) reply<=REPLY_STALL;
                            else if((pid==8'h4b)!=bulk_out_toggle) begin
                                // Duplicate OUT after lost ACK: acknowledge, do not enqueue twice.
                                reply<=REPLY_ACK; bulk_dup_count<=bulk_dup_count+1'b1;
                            end else if(bulk_tail_full) reply<=REPLY_NAK;
                            else begin
                                if(bulk_full) begin
                                    bulk_tail_buffer<=rx_payload;
                                    bulk_tail_len<=packet_len-8'd3;
                                    bulk_tail_full<=1;
                                end else begin
                                    bulk_buffer<=rx_payload;
                                    bulk_len<=packet_len-8'd3;
                                    bulk_full<=1;
                                end
                                bulk_out_toggle<=~bulk_out_toggle;
                                bulk_out_count<=bulk_out_count+1'b1;
                                reply<=REPLY_ACK;
                            end
                            state<=TURN; turnaround<=0;
                        end
                    end
                end
                TURN: begin
                    if(line!=J) state<=LISTEN;
                    else if(tx_start) begin
                        state<=WAIT_TX;
                        if(reply==REPLY_DESC) desc_count<=desc_count+1'b1;
                        else if(reply==REPLY_ACK || reply==REPLY_STATUS) begin
                            ack_count<=ack_count+1'b1;
                            if(reply==REPLY_STATUS) status_count<=status_count+1'b1;
                        end
                    end else turnaround<=turnaround+1'b1;
                end
                WAIT_TX: if(tx_done) begin
                    state<=LISTEN;
                    if(reply==REPLY_DESC || reply==REPLY_ADDR || reply==REPLY_CONFIG || reply==REPLY_BULK) begin awaiting_ack<=1; ack_timeout<=0; end
                end
                default: state<=LISTEN;
            endcase
        end
    end
endmodule

// Generic FS packet serializer (0..64 payload bytes).
// Payload LSB byte first. CRC16 is accumulated as payload bits are sent.
// Bit stuffing spans SYNC/PID/data/CRC, including before EOP.
module usb_fs_tx(
    input clk, input rst_n, input abort_tx, input start,
    input [7:0] pid, input [511:0] payload,
    input [6:0] payload_len, input with_crc,
    output reg oe, output reg [1:0] symbol, output reg done
);
    localparam J=2'b10, K=2'b01, SE0=2'b00;
    localparam IDLE=3'd0, BITS=3'd1, EOP0=3'd2, EOP1=3'd3, EOPJ=3'd4;
    reg [2:0] state, ones;
    reg [1:0] phase;
    reg [527:0] shifter;
    reg [9:0] bits_left, payload_bits;
    reg [4:0] crc_left;
    reg [15:0] crc;
    wire bit_end = phase==2'd3;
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
                    bits_left<=10'd15+{payload_len,3'b000};
                    crc_left<=with_crc ? 5'd16 : 5'd0;
                    crc<=16'hffff;
                end
            end else begin
                phase<=phase+1'b1;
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
                                    shifter<={1'b0,shifter[527:1]};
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
