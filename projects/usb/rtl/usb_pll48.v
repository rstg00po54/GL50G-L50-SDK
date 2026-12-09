// Original minimal board-specific wrapper using the Pango GTP_PLL_E3 primitive.
// 50 MHz / 5 * 96 = 960 MHz VCO; /20 = 48 MHz.
// Static integer feedback, no external feedback or dynamic controls.
module usb_pll48(input clkin, input reset, output clkout, output locked);
    GTP_PLL_E3 #(
        .CLKIN_FREQ(50.0), .STATIC_RATIOI(5), .STATIC_RATIOM(1),
        .STATIC_RATIOF(96), .STATIC_RATIO0(20),
        .STATIC_RATIO1(20), .STATIC_RATIO2(20), .STATIC_RATIO3(20), .STATIC_RATIO4(20),
        .STATIC_DUTY0(20), .STATIC_DUTY1(20), .STATIC_DUTY2(20),
        .STATIC_DUTY3(20), .STATIC_DUTY4(20),
        .STATIC_PHASE0(3'd0), .STATIC_CPHASE0(0),
        .STATIC_PHASE1(3'd0), .STATIC_CPHASE1(0),
        .STATIC_PHASE2(3'd0), .STATIC_CPHASE2(0),
        .STATIC_PHASE3(3'd0), .STATIC_CPHASE3(0),
        .STATIC_PHASE4(3'd0), .STATIC_CPHASE4(0),
        .STATIC_PHASEF(3'd0), .STATIC_CPHASEF(0),
        .INTERNAL_FB("ENABLE"), .EXTERNAL_FB("DISABLE"),
        .VCOCLK_DIV2(1'b0), .BANDWIDTH("OPTIMIZED"),
        .PFDEN_EN("FALSE"), .CLKIN_BYPASS_EN("FALSE"),
        .CLK_CAS1_EN("FALSE"), .CLK_CAS2_EN("FALSE"),
        .CLK_CAS3_EN("FALSE"), .CLK_CAS4_EN("FALSE"),
        .DYNAMIC_RATIOI_EN("FALSE"), .DYNAMIC_RATIOM_EN("FALSE"),
        .DYNAMIC_RATIOF_EN("FALSE"), .DYNAMIC_RATIO0_EN("FALSE"),
        .DYNAMIC_RATIO1_EN("FALSE"), .DYNAMIC_RATIO2_EN("FALSE"),
        .DYNAMIC_RATIO3_EN("FALSE"), .DYNAMIC_RATIO4_EN("FALSE"),
        .DYNAMIC_DUTY0_EN("FALSE"), .DYNAMIC_DUTY1_EN("FALSE"),
        .DYNAMIC_DUTY2_EN("FALSE"), .DYNAMIC_DUTY3_EN("FALSE"),
        .DYNAMIC_DUTY4_EN("FALSE"),
        .DYNAMIC_LOOP_EN("FALSE"), .LOOP_MAPPING_EN("FALSE"),
        .CLKOUT0_SYN_EN("FALSE"), .CLKOUT0_EXT_SYN_EN("FALSE"),
        .CLKOUT1_SYN_EN("FALSE"), .CLKOUT2_SYN_EN("FALSE"),
        .CLKOUT3_SYN_EN("FALSE"), .CLKOUT4_SYN_EN("FALSE"), .CLKOUT5_SYN_EN("FALSE")
    ) u_pll (
        .CLKIN1(clkin), .RST(reset), .CLKOUT0(clkout), .LOCK(locked),
        .CLKIN2(1'b0), .CLKFB(1'b0), .CLKIN_SEL(1'b0), .CLKIN_SEL_EN(1'b0),
        .PLL_PWD(1'b0), .RSTODIV(1'b0), .PFDEN(1'b1),
        .ICP_BASE(1'b0), .ICP_SEL(4'b0), .LPFRES_SEL(3'b0), .CRIPPLE_SEL(1'b0),
        .PHASE_SEL(3'b0), .PHASE_DIR(1'b0), .PHASE_STEP_N(1'b0), .LOAD_PHASE(1'b0),
        .RATIOM(7'b0), .RATIOI(10'b0), .RATIOF(10'b0),
        .RATIO0(10'b0), .RATIO1(10'b0), .RATIO2(10'b0), .RATIO3(10'b0), .RATIO4(10'b0),
        .DUTY0(10'b0), .DUTY1(10'b0), .DUTY2(10'b0), .DUTY3(10'b0), .DUTY4(10'b0),
        .CLKOUT0_SYN(1'b0), .CLKOUT0_EXT_SYN(1'b0), .CLKOUT1_SYN(1'b0),
        .CLKOUT2_SYN(1'b0), .CLKOUT3_SYN(1'b0), .CLKOUT4_SYN(1'b0), .CLKOUT5_SYN(1'b0)
    );
endmodule
