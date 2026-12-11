// PGL50G HMIC-S adapter: serialized 32-bit Wishbone classic to native DDR.
// wb_addr is a BYTE OFFSET within DDR (not a word address or CPU physical address).
// All signals use ddrphy_clkin. Hold rst high until DDR calibration completes.
// This is NOT an AXI4 slave; vendor interface has no B/RREADY/WVALID.
module pgl50g_ddr_wb(
    input wire clk, rst,
    input wire wb_cyc, wb_stb, wb_we,
    input wire [27:0] wb_addr,
    input wire [31:0] wb_wdata,
    input wire [3:0] wb_sel,
    output reg [31:0] wb_rdata,
    output wire wb_ack, wb_err,
    output wire [26:0] axi_awaddr, axi_araddr,
    output wire [3:0] axi_awlen, axi_arlen,
    output wire axi_awvalid, axi_arvalid,
    input wire axi_awready, axi_arready,
    output wire [127:0] axi_wdata,
    output wire [15:0] axi_wstrb,
    input wire axi_wready, axi_wusero_last,
    input wire [127:0] axi_rdata,
    input wire axi_rvalid, axi_rlast
);
    localparam IDLE=0, WA=1, WD=2, RA=3, RD=4, ACK=5, FAULT=6;
    reg [2:0] state;
    reg [26:0] native_addr;
    reg [1:0] lane;
    reg [127:0] data_hold;
    reg [15:0] strb_hold;
    assign axi_awaddr = native_addr;
    assign axi_araddr = native_addr;
    assign axi_awlen = 4'd0;
    assign axi_arlen = 4'd0;
    assign axi_awvalid = (state == WA);
    assign axi_arvalid = (state == RA);
    assign axi_wdata = data_hold;
    assign axi_wstrb = strb_hold;
    assign wb_ack = (state == ACK) && wb_cyc && wb_stb;
    assign wb_err = (state == FAULT) && wb_cyc && wb_stb;

    always @(posedge clk) begin
        if (rst) begin
            state <= IDLE;
            native_addr <= 0;
            lane <= 0;
            data_hold <= 0;
            strb_hold <= 0;
            wb_rdata <= 0;
        end else case (state)
            IDLE: if (wb_cyc && wb_stb) begin
                // 128-bit native beat = 16 bytes = eight 16-bit DDR words.
                native_addr <= {wb_addr[27:4], 3'b000};
                lane <= wb_addr[3:2];
                data_hold <= {96'b0, wb_wdata} << (32*wb_addr[3:2]);
                strb_hold <= {12'b0, wb_sel} << (4*wb_addr[3:2]);
                if (wb_addr[1:0] != 0) state <= FAULT;
                else if (wb_we && wb_sel == 0) state <= ACK;
                else state <= wb_we ? WA : RA;
            end
            WA: if (axi_awready) begin
                if (axi_wready) state <= axi_wusero_last ? ACK : FAULT;
                else state <= WD;
            end
            WD: if (axi_wready) state <= axi_wusero_last ? ACK : FAULT;
            RA: if (axi_arready) begin
                if (axi_rvalid) begin
                    wb_rdata <= axi_rdata >> (32*lane);
                    state <= axi_rlast ? ACK : FAULT;
                end else state <= RD;
            end
            RD: if (axi_rvalid) begin
                wb_rdata <= axi_rdata >> (32*lane);
                state <= axi_rlast ? ACK : FAULT;
            end
            ACK: state <= IDLE;
            // Fail closed until reset after malformed native transaction.
            FAULT: state <= FAULT;
            default: state <= FAULT;
        endcase
    end
endmodule
