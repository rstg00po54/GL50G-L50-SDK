`timescale 1ns/1ps
module usb_fs_rx_tb;
    reg clk=0, rst_n=0;
    reg [1:0] line=2'b10;
    always #10.416667 clk=~clk;
    wire valid;
    wire [7:0] len;
    wire [127:0] data;
    wire [31:0] sync_hits,bad_packets;
    wire data_crc_ok;
    wire [511:0] rx_payload;
    usb_fs_rx dut(clk,rst_n,line,valid,len,data,sync_hits,bad_packets,data_crc_ok,1'b0,rx_payload);
    integer seen=0, ones=0;
    reg [1:0] symbol=2'b10;
    task raw_bit;
        input b;
        begin
            if (!b) symbol = symbol==2'b10 ? 2'b01 : 2'b10;
            line=symbol;
            #83.333;
        end
    endtask
    task send_byte;
        input [7:0] value;
        integer i;
        begin
            for(i=0;i<8;i=i+1) begin
                raw_bit(value[i]);
                if(value[i]) ones=ones+1; else ones=0;
                if(ones==6) begin raw_bit(0); ones=0; end
            end
        end
    endtask
    task start_packet;
        begin
            line=2'b10; symbol=2'b10; ones=0;
            #1333; send_byte(8'h80);
        end
    endtask
    task end_packet;
        begin
            line=0; #166.666;
            line=2'b10; #500;
        end
    endtask
    always @(posedge clk) if(valid) begin
        seen=seen+1;
        if(seen==1 && (len!==3 || data[127:104]!==24'h2d0010))
            $fatal(1,"SETUP mismatch len=%h data=%h",len,data);
        if(seen==2 && (len!==4 || data[127:96]!==32'hc3ff7e00))
            $fatal(1,"stuffed data mismatch len=%h data=%h",len,data);
    end
    initial begin
        #100; rst_n=1; #121;
        start_packet; send_byte(8'h2d); send_byte(0); send_byte(8'h10); end_packet;
        start_packet; send_byte(8'hc3); send_byte(8'hff); send_byte(8'h7e); send_byte(0); end_packet;
        start_packet; send_byte(8'ha5); send_byte(0); send_byte(8'h10); end_packet;
        #1000;
        if(seen!=2 || sync_hits!=3 || bad_packets!=0)
            $fatal(1,"seen=%d sync=%d bad=%d",seen,sync_hits,bad_packets);
        $display("PASS"); $finish;
    end
endmodule
