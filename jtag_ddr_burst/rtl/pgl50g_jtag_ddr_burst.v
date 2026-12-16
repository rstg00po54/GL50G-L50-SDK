module pgl50g_jtag_ddr_burst(
 input wire sys_clk, sys_rst_n,
 output wire [1:0] led,
 input wire uart_rxd,
 output wire uart_txd,
 output wire mem_rst_n, mem_ck, mem_ck_n, mem_cke, mem_ras_n,
 output wire mem_cas_n, mem_we_n, mem_odt, mem_cs_n,
 output wire [13:0] mem_a,
 output wire [2:0] mem_ba,
 inout wire [1:0] mem_dqs, mem_dqs_n,
 inout wire [15:0] mem_dq,
 output wire [1:0] mem_dm
);
 wire ui_clk, init_done, pll_lock;
 reg [2:0] reset_pipe;
 wire async_reset_n = sys_rst_n & pll_lock & init_done;
 always @(posedge ui_clk or negedge async_reset_n)
   if(!async_reset_n) reset_pipe <= 3'b111;
   else reset_pipe <= {reset_pipe[1:0],1'b0};
 wire rst = reset_pipe[2];
 wire cyc, stb, we, ack, err;
 wire [27:0] addr;
 wire [31:0] wd, rd;
 wire [3:0] sel;
 wire [26:0] awaddr, araddr;
 wire [3:0] awlen, arlen;
 wire awvalid, awready, arvalid, arready, wready, wlast, rvalid, rlast;
 wire [127:0] wdata, rdata;
 wire [15:0] wstrb;

 
    

    assign uart_txd = 1'b1;
    
 pgl50g_ddr_wb u_bridge(ui_clk,rst,cyc,stb,we,addr,wd,sel,rd,ack,err,
 awaddr,araddr,awlen,arlen,awvalid,arvalid,awready,arready,
 wdata,wstrb,wready,wlast,rdata,rvalid,rlast);

 ddr3_ip u_ddr3_ip(
 .ref_clk(sys_clk), .resetn(sys_rst_n),
 .ddr_init_done(init_done), .ddrphy_clkin(ui_clk), .pll_lock(pll_lock),
 .axi_awaddr(awaddr), .axi_awuser_ap(1'b0), .axi_awuser_id(4'b0),
 .axi_awlen(awlen), .axi_awready(awready), .axi_awvalid(awvalid),
 .axi_wdata(wdata), .axi_wstrb(wstrb), .axi_wready(wready),
 .axi_wusero_last(wlast),
 .axi_araddr(araddr), .axi_aruser_ap(1'b0), .axi_aruser_id(4'b0),
 .axi_arlen(arlen), .axi_arready(arready), .axi_arvalid(arvalid),
 .axi_rdata(rdata), .axi_rlast(rlast), .axi_rvalid(rvalid),
 .apb_clk(1'b0), .apb_rst_n(1'b0), .apb_sel(1'b0),
 .apb_enable(1'b0), .apb_addr(8'b0), .apb_write(1'b0), .apb_wdata(16'b0),
 .ck_dly_en(1'b1), .init_ck_dly_step(8'b0), .init_read_clk_ctrl(4'b0),
 .init_slip_step(8'b0), .force_read_clk_ctrl(1'b0),
 .ddrphy_gate_update_en(1'b1), .rd_fake_stop(1'b0),
 .mem_rst_n(mem_rst_n), .mem_ck(mem_ck), .mem_ck_n(mem_ck_n),
 .mem_cke(mem_cke), .mem_cs_n(mem_cs_n), .mem_ras_n(mem_ras_n),
 .mem_cas_n(mem_cas_n), .mem_we_n(mem_we_n), .mem_odt(mem_odt),
 .mem_a(mem_a), .mem_ba(mem_ba), .mem_dqs(mem_dqs), .mem_dqs_n(mem_dqs_n),
 .mem_dq(mem_dq), .mem_dm(mem_dm)
 );
 assign led[0] = init_done & pll_lock;
 assign led[1] = ~rst;

    
    // =========================================
    
    wire tck, capture, shift, update;
    wire user_sel, tdi_user, tap_rst;

    GTP_SCANCHAIN_E1 #(
        .IDCODE(32'h105A1899),
        .CHAIN_NUM(1)
    ) u_scan (
        .TCK(), .TMS(), .TDI(), .TDO(),
        .JCLK(), .TCK_USER(tck),
        .TMS_USER(),
        .CAPDR(capture),
        .SHFTDR(shift),
        .UPDR(update),
        .FLG_USER(user_sel),
        .TDI_USER(tdi_user),
        .TDO_USER(shreg[0]),
        .RST(tap_rst),
        .JRTI()
    );

    // JTAG scan protocol
    localparam CMD = 2'd0;
    localparam WR  = 2'd1;
    localparam RD  = 2'd2;

    reg [1:0] mode = CMD;
    reg [63:0] shreg = 0;
    reg [12:0] count = 0;

    reg [27:0] req_addr = 0;
    reg req_we = 0;
    reg req_toggle = 0;
    reg issued = 0;

    reg ui_ack = 0;
    reg ui_error = 0;
    reg ui_fault = 0;

    (* ASYNC_REG = "TRUE" *)
    reg [2:0] ack_sync = 0;

    (* ASYNC_REG = "TRUE" *)
    reg [2:0] req_sync = 0;

    (* ASYNC_REG = "TRUE" *)
    reg [2:0] ready_sync = 0;

    wire ui_ready = !rst && !ui_fault;
    wire busy = req_toggle != ack_sync[2];

    wire read_available =
        issued && !busy && !ui_error && !req_we;

    wire [7:0] status_code =
        busy ? 8'd1 :
        !issued ? 8'd0 :
        ui_error ? 8'd3 : 8'd2;

    wire [7:0] status_flags = {
        5'b0,
        read_available,
        req_toggle,
        ready_sync[2]
    };

    wire accept_cmd =
        !tap_rst && user_sel && update &&
        mode == CMD && count == 64 &&
        !busy && ready_sync[2];

    wire valid_addr =
        shreg[61:60] == 0 &&
        shreg[40:32] == 0;

    wire arm_read =
        accept_cmd &&
        shreg[63:62] == 2'b11 &&
        read_available;

    // Two independent dual-clock buffers.
    reg [31:0] write_mem [0:127];
    reg [31:0] read_mem  [0:127];

    reg [31:0] read_prefetch;
    reg [31:0] write_prefetch;

    wire fetch_first = arm_read;

    wire fetch_second =
        !tap_rst && user_sel &&
        mode == RD && capture;

    wire fetch_next =
        !tap_rst && user_sel &&
        mode == RD && shift &&
        count < 4096 &&
        count[4:0] == 31 &&
        count[11:5] < 126;

    wire [6:0] fetch_index =
        fetch_first ? 7'd0 :
        fetch_second ? 7'd1 :
        count[11:5] + 7'd2;

    // JTAG-side synchronous RAM ports.
    always @(posedge tck) begin

        if (!tap_rst && user_sel &&
            mode == WR && shift &&
            count < 4096 &&
            count[4:0] == 31) begin

            write_mem[count[11:5]]
                <= {tdi_user, shreg[31:1]};
        end

        if (fetch_first || fetch_second || fetch_next)
            read_prefetch <= read_mem[fetch_index];
    end

    // JTAG command and payload state machine.
    always @(posedge tck or negedge sys_rst_n) begin

        if (!sys_rst_n) begin

            mode <= CMD;
            count <= 0;
            shreg <= 0;

            req_addr <= 0;
            req_we <= 0;
            req_toggle <= 0;
            issued <= 0;

            ack_sync <= 0;
            ready_sync <= 0;

        end else begin

            ack_sync <= {ack_sync[1:0], ui_ack};
            ready_sync <= {ready_sync[1:0], ui_ready};

            if (tap_rst) begin

                mode <= CMD;
                shreg <= 0;
                count <= 0;

            end else if (user_sel) begin

                if (capture) begin

                    count <= 0;

                    case (mode)

                        CMD: shreg <= {
                            16'hDDBA,
                            status_code,
                            status_flags,
                            32'h10000000
                        };

                        WR: shreg <= 0;

                        RD: shreg <= {
                            32'b0,
                            read_prefetch
                        };

                        default: shreg <= 0;

                    endcase

                end else if (shift) begin

                    if (mode == CMD) begin

                        shreg <= {
                            tdi_user,
                            shreg[63:1]
                        };

                        if (count < 65)
                            count <= count + 1'b1;

                    end else if (count < 4096) begin

                        count <= count + 1'b1;

                        if (count[4:0] == 31) begin

                            if (mode == RD)
                                shreg <= {
                                    32'b0,
                                    read_prefetch
                                };
                            else
                                shreg <= 0;

                        end else begin

                            shreg[31:0] <= {
                                tdi_user,
                                shreg[31:1]
                            };

                        end

                    end else if (count == 4096) begin

                        count <= 4097;

                    end

                end else if (update) begin

                    case (mode)

                        CMD: if (accept_cmd) begin

                            case (shreg[63:62])

                                // Read DDR into read_mem.
                                2'b01: if (valid_addr) begin

                                    req_addr <= shreg[59:32];
                                    req_we <= 0;

                                    req_toggle <= ~req_toggle;
                                    issued <= 1;

                                end

                                // Prepare 512-byte write.
                                2'b10: if (valid_addr) begin

                                    req_addr <= shreg[59:32];
                                    req_we <= 1;
                                    mode <= WR;

                                end

                                // Fetch completed read buffer.
                                2'b11: if (read_available) begin

                                    mode <= RD;

                                end

                                default: begin end

                            endcase

                        end

                        WR: begin

                            if (count == 4096 &&
                                !busy && ready_sync[2]) begin

                                req_toggle <= ~req_toggle;
                                issued <= 1;

                            end

                            mode <= CMD;

                        end

                        RD: mode <= CMD;

                        default: mode <= CMD;

                    endcase

                end
            end
        end
    end

    // DDR UI-domain Wishbone block-transfer engine.
    localparam UI_IDLE  = 3'd0;
    localparam UI_FETCH = 3'd1;
    localparam UI_LOAD  = 3'd2;
    localparam UI_BUS   = 3'd3;
    localparam UI_NEXT  = 3'd4;

    reg [2:0] ui_state = UI_IDLE;

    reg [6:0] word_index = 0;
    reg [27:0] base_addr = 0;
    reg master_we = 0;
    reg [31:0] master_data = 0;
    reg [23:0] watchdog = 0;

    assign cyc = ui_state == UI_BUS && !rst;
    assign stb = cyc;
    assign we = master_we;

    assign addr =
        base_addr + {19'b0, word_index, 2'b00};

    assign wd = master_data;
    assign sel = 4'b1111;

    // DDR-side synchronous RAM ports.
    always @(posedge ui_clk) begin

        if (ui_state == UI_FETCH)
            write_prefetch <= write_mem[word_index];

        if (!rst &&
            ui_state == UI_BUS &&
            !master_we && ack && !err)

            read_mem[word_index] <= rd;

    end

    always @(posedge ui_clk or negedge sys_rst_n) begin

        if (!sys_rst_n) begin

            req_sync <= 0;
            ui_ack <= 0;
            ui_error <= 0;
            ui_fault <= 0;

            ui_state <= UI_IDLE;
            base_addr <= 0;
            word_index <= 0;
            master_we <= 0;
            master_data <= 0;
            watchdog <= 0;

        end else begin

            req_sync <= {req_sync[1:0], req_toggle};

            if (rst) begin

                ui_state <= UI_IDLE;
                ui_fault <= 0;
                watchdog <= 0;

                if (req_sync[2] != ui_ack) begin

                    ui_error <= 1;
                    ui_ack <= req_sync[2];

                end

            end else case (ui_state)

                UI_IDLE: begin

                    if (req_sync[2] != ui_ack) begin

                        if (ui_fault || req_addr[8:0] != 0) begin

                            ui_error <= 1;
                            ui_ack <= req_sync[2];

                        end else begin

                            base_addr <= req_addr;
                            master_we <= req_we;
                            word_index <= 0;
                            watchdog <= 0;

                            ui_state <= req_we ?
                                UI_FETCH : UI_BUS;

                        end
                    end
                end

                UI_FETCH: ui_state <= UI_LOAD;

                UI_LOAD: begin

                    master_data <= write_prefetch;
                    watchdog <= 0;
                    ui_state <= UI_BUS;

                end

                UI_BUS: begin

                    if (err || (&watchdog)) begin

                        ui_error <= 1;
                        ui_fault <= 1;
                        ui_ack <= req_sync[2];
                        ui_state <= UI_IDLE;

                    end else if (ack) begin

                        if (word_index == 127) begin

                            ui_error <= 0;
                            ui_ack <= req_sync[2];
                            ui_state <= UI_IDLE;

                        end else begin

                            word_index <= word_index + 1'b1;
                            ui_state <= UI_NEXT;

                        end

                    end else begin

                        watchdog <= watchdog + 1'b1;

                    end
                end

                UI_NEXT: begin

                    watchdog <= 0;

                    ui_state <= master_we ?
                        UI_FETCH : UI_BUS;

                end

                default: begin

                    ui_fault <= 1;
                    ui_error <= 1;
                    ui_ack <= req_sync[2];
                    ui_state <= UI_IDLE;

                end

            endcase
        end
    end

endmodule
