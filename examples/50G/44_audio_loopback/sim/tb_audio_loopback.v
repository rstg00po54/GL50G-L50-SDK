`timescale  1ns / 1ps

module tb_audio_loopback;

// audio_loopback Parameters
parameter PERIOD = 20   ;
parameter WL  = 6'd16;

// audio_loopback Inputs
reg   sys_clk                              ;
reg   sys_rst_n                            ;
reg   aud_adcdat                           ;

// audio_loopback Outputs
wire  aud_lrc                              ;    
wire  aud_bclk                             ;    
wire  aud_mclk                             ;    
wire  aud_dacdat                           ;    
wire  aud_scl                              ;

// audio_loopback Bidirs
wire  aud_sda                              ;


initial
begin
    sys_clk = 0;
    forever #(PERIOD/2)  sys_clk=~sys_clk;
end

initial
begin
    sys_rst_n = 0;
    #(PERIOD*2) sys_rst_n  =  1;
end

defparam u_audio_loopback.u_audio_ctrl.u_audio_config.u_i2c_reg_cfg.CNT_DELAY_MAX = 24'd10;

audio_loopback # (
    .WL                      ( WL )
)u_audio_loopback (
    .sys_clk                 ( sys_clk      ),
    .sys_rst_n               ( sys_rst_n    ),
    .aud_adcdat              ( aud_dacdat   ),

    .aud_lrc                 ( aud_lrc      ),
    .aud_bclk                ( aud_bclk     ),
    .aud_mclk                ( aud_mclk     ),
    .aud_dacdat              ( aud_dacdat   ),
    .aud_scl                 ( aud_scl      ),

    .aud_sda                 ( aud_sda      )
);

//GTP_GRS I_GTP_GRS(
GTP_GRS GRS_INST(
		.GRS_N (1'b1)
	);

endmodule