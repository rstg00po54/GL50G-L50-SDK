module pgl50g_jtag_ddr_diag(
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
    // JTAG physical interface
    // =========================================

    wire tck, capture, shift, update;
    wire user_sel, tdi_user, tap_rst;

    reg [63:0] shreg = 0;
    reg [6:0] scan_count = 0;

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

    // =========================================
    // Request / response mailbox
    // =========================================

    reg req_toggle = 0;
    reg req_we = 0;
    reg [27:0] req_addr = 0;
    reg [31:0] req_data = 0;
    
    reg issued = 0;

    reg debug_mode = 0;
    reg [7:0] debug_sel = 0;
    reg [31:0] debug_echo = 0;
    reg [31:0] debug_word;
    

    reg ui_ack = 0;
    reg ui_error = 0;
    reg [31:0] ui_result = 0;

    reg ui_active = 0;
    reg ui_fault = 0;

    wire ui_ready = !rst && !ui_fault;

    (* ASYNC_REG = "TRUE" *)
    reg [2:0] req_sync = 0;

    (* ASYNC_REG = "TRUE" *)
    reg [2:0] ack_sync = 0;

    (* ASYNC_REG = "TRUE" *)
    reg [2:0] ready_sync = 0;

    wire busy = req_toggle != ack_sync[2];

    wire [7:0] status_code =
        busy ? 8'd1 :
        !issued ? 8'd0 :
        ui_error ? 8'd3 : 8'd2;

    wire [7:0] status_flags = {
        6'b0,
        req_toggle,
        ready_sync[2]
    };

    // =========================================
    // JTAG clock domain
    // =========================================

    always @(posedge tck or negedge sys_rst_n) begin
        if (!sys_rst_n) begin
            req_toggle <= 0;
            req_we <= 0;
            req_addr <= 0;
            req_data <= 0;
            
            issued <= 0;
            debug_mode <= 0;
            debug_sel <= 0;
            debug_echo <= 0;
    

            ack_sync <= 0;
            ready_sync <= 0;

            shreg <= 0;
            scan_count <= 0;
        end else begin

            ack_sync <= {ack_sync[1:0], ui_ack};
            ready_sync <= {
                ready_sync[1:0], ui_ready
            };

            // TAP reset must not cancel an active
            // DDR transaction or reset the mailbox.
            
    if (tap_rst) begin
        debug_mode <= 0;
    
                shreg <= 0;
                scan_count <= 0;
            end else if (user_sel) begin

                if (capture) begin
                    
                    if (debug_mode) begin

                        if (debug_sel[7])
                            shreg <= {
                                16'hDDB9,
                                debug_word,
                                debug_sel,
                                8'hA5
                            };
                        else
                            shreg <= {
                                16'hDDB9,
                                debug_sel,
                                8'hA5,
                                debug_word
                            };

                    end else shreg <= {
                        16'hDDA8,
    
                        status_code,
                        status_flags,
                        busy ? 32'b0 : ui_result
                    };

                    scan_count <= 0;

                end else if (shift) begin

                    shreg <= {
                        tdi_user,
                        shreg[63:1]
                    };

                    if (scan_count < 65)
                        scan_count <= scan_count + 1'b1;

                
    end else if (update) begin

        debug_mode <= 0;

        if (
            scan_count == 64 &&
            !busy &&
            shreg[63:62] == 2'b11
        ) begin
            debug_mode <= 1;
            debug_sel <= shreg[39:32];
            debug_echo <= shreg[31:0];
        end
    

                    if (
                        scan_count == 64 &&
                        !busy &&
                        ready_sync[2] &&
                        (
                            shreg[63:62] == 2'b01 ||
                            shreg[63:62] == 2'b10
                        ) &&
                        shreg[61:60] == 0
                    ) begin

                        req_we <=
                            shreg[63:62] == 2'b10;

                        req_addr <= shreg[59:32];
                        req_data <= shreg[31:0];

                        req_toggle <= ~req_toggle;
                        issued <= 1;
                    end
                end
            end
        end
    end

    // =========================================
    // DDR UI clock domain / Wishbone Master
    // =========================================

    reg master_we = 0;
    reg [27:0] master_addr = 0;
    reg [31:0] master_data = 0;
    reg [23:0] watchdog = 0;

    assign cyc = ui_active && !rst;
    assign stb = cyc;

    assign we = master_we;
    assign addr = master_addr;
    assign wd = master_data;
    
    assign sel = 4'b1111;

    // Observe stable signals after transaction ACK.
    always @* begin
        case (debug_sel[6:0])

            7'd0: debug_word = debug_echo;

            7'd1: debug_word = req_data;

            7'd2: debug_word = master_data;

            7'd3: debug_word = wd;

            7'd4: debug_word = ui_result;

            7'd5: debug_word = rd;

            7'd6: debug_word =
                wdata >> (32*master_addr[3:2]);

            7'd7: debug_word = {16'b0,wstrb};

            default: debug_word = 32'hBADDBAD0;

        endcase
    end
    

    always @(posedge ui_clk or negedge sys_rst_n) begin

        if (!sys_rst_n) begin
            req_sync <= 0;

            ui_ack <= 0;
            ui_error <= 0;
            ui_result <= 0;
            ui_active <= 0;
            ui_fault <= 0;

            master_we <= 0;
            master_addr <= 0;
            master_data <= 0;
            watchdog <= 0;

        end else begin

            req_sync <= {
                req_sync[1:0],
                req_toggle
            };

            if (rst) begin

                ui_active <= 0;
                ui_fault <= 0;
                watchdog <= 0;

                // Report an interrupted transaction.
                if (req_sync[2] != ui_ack) begin
                    ui_error <= 1;
                    ui_result <= 0;
                    ui_ack <= req_sync[2];
                end

            end else if (ui_active) begin

                if (err || (&watchdog)) begin

                    ui_active <= 0;
                    ui_error <= 1;
                    ui_result <= 0;

                    // Fail closed until DDR reset.
                    ui_fault <= 1;
                    ui_ack <= req_sync[2];

                end else if (ack) begin

                    ui_active <= 0;
                    ui_error <= 0;
                    ui_result <= master_we
                        ? 32'b0 : rd;

                    ui_ack <= req_sync[2];

                end else begin

                    watchdog <= watchdog + 1'b1;

                end

            end else if (req_sync[2] != ui_ack) begin

                if (ui_fault || req_addr[1:0] != 0) begin

                    ui_error <= 1;
                    ui_result <= 0;
                    ui_ack <= req_sync[2];

                end else begin

                    master_we <= req_we;
                    master_addr <= req_addr;
                    master_data <= req_data;

                    watchdog <= 0;
                    ui_active <= 1;

                end
            end
        end
    end

endmodule
