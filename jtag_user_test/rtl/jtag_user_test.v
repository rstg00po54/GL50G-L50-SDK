module jtag_user_test;

wire tck;
wire capture, shift, update;
wire user_sel, tdi_user, rst;

reg [63:0] shreg;
reg [31:0] mem [0:1023];
reg [31:0] rd_word;
reg [31:0] status;

reg [1:0] mode = 0;
reg [12:0] count = 0;
reg [9:0] ptr;

localparam CMD   = 2'd0;
localparam WRITE = 2'd1;
localparam READ  = 2'd2;

wire [1:0] op = shreg[63:62];
wire [9:0] addr = shreg[41:32];

wire valid_addr = (addr[6:0] == 0);

GTP_SCANCHAIN_E1 #(
    .IDCODE(32'h105A1899),
    .CHAIN_NUM(1)
) u_scan (
    .TCK(),
    .TMS(),
    .TDI(),
    .TDO(),

    .JCLK(),
    .TCK_USER(tck),
    .TMS_USER(),

    .CAPDR(capture),
    .SHFTDR(shift),
    .UPDR(update),
    .FLG_USER(user_sel),

    .TDI_USER(tdi_user),
    .TDO_USER(shreg[0]),

    .RST(rst),
    .JRTI()
);

wire read_start =
    mode == CMD && update &&
    count == 64 && op == 2'b01 &&
    valid_addr;

wire read_capture =
    mode == READ && capture;

wire read_next =
    mode == READ && shift &&
    count < 4096 &&
    count[4:0] == 31 &&
    count[11:5] < 126;

wire [9:0] read_addr =
    read_start ? addr :
    read_capture ? ptr + 10'd1 :
    ptr + 10'd2;

always @(posedge tck) begin
    if (!rst && user_sel) begin
        if (read_start || read_capture || read_next)
            rd_word <= mem[read_addr];

        if (mode == WRITE && shift &&
            count < 4096 && count[4:0] == 31)
            mem[ptr] <= {tdi_user, shreg[31:1]};
    end
end

always @(posedge tck) begin
    if (rst) begin
        mode   <= CMD;
        count  <= 0;
        status <= 0;
        ptr    <= 0;
        shreg  <= 0;
    end
    else if (user_sel) begin

        if (capture) begin
            count <= 0;

            case (mode)
                CMD:
                    shreg <= {32'h4A544147, status};

                WRITE:
                    shreg <= 0;

                READ:
                    shreg <= {32'b0, rd_word};

                default:
                    shreg <= 0;
            endcase
        end

        else if (shift) begin
            if (mode == CMD) begin
                shreg <= {tdi_user, shreg[63:1]};
                if (count < 65)
                    count <= count + 1'b1;
            end

            else if (count < 4096) begin
                count <= count + 1'b1;

                if (count[4:0] == 31) begin

                    if (mode == READ)
                        shreg <= {32'b0, rd_word};
                    else
                        shreg <= 0;

                    if (count != 4095)
                        ptr <= ptr + 1'b1;

                end
                else begin
                    shreg[31:0] <=
                        {tdi_user, shreg[31:1]};
                end
            end
            else if (count == 4096)
                count <= 4097;
        end

        else if (update) begin
            if (mode == CMD) begin
                if (count != 64 || !valid_addr)
                    status <= 1;
                else begin
                    case (op)
                        2'b01: begin
                            mode <= READ;
                            ptr <= addr;
                            status <= 0;
                        end

                        2'b10: begin
                            mode <= WRITE;
                            ptr <= addr;
                            status <= 0;
                        end

                        2'b00:
                            status <= 0;

                        default:
                            status <= 2;
                    endcase
                end
            end
            else begin
                status <= (count == 4096) ? 0 : 3;
                mode <= CMD;
            end
        end
    end
end

endmodule
