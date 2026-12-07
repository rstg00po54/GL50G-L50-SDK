//=============================================================================
//
//  COPYRIGHT (c) 2019 PANGO MICROSYSTEMS, INC.
//  ALL RIGHTS RESERVED.
// 
//  THE SOURCE CODE CONTAINED HEREIN IS PROPRIETARY TO PANGO MICROSYSTEMS, INC.
//  IT SHALL NOT BE REPRODUCED OR DISCLOSED IN WHOLE OR IN PART OR USED BY
//  PARTIES WITHOUT WRITTEN AUTHORIZATION FROM THE OWNER.
//
//=============================================================================
//   _____________
//  |  _________  |
//  | |         | |         
//  | |   _     | |____    
//  | |  |  \   |  __  |   Author        : qkzhang
//  | |  |  _\ _| |  | |   IDE Version   : 
//  | |__| |  \   |  | |   Device Part   : 
//  |____  |   \ _|  | |   Description   : Deserial MIPI input
//       | |         | |                   
//       | |_________| |                  
//       |_____________|
//
//============================================================================= 
//  Revision History:
//  Date          By            Version     Revision Description
//-----------------------------------------------------------------------------
//  2019/9/9      qkzhang       1.0         Initial version
//=============================================================================

module pgr_dphy_deserialize #   (
    parameter MIPI_LANE     = 4         ,
    parameter MIPI_CLK_DLY  = 8'h00     ,
    parameter MIPI_LP_EXT   = "TRUE"
)(
    input                       rst_n           ,
    input                       dly_trigger     ,
    inout                       rx_clk_p        ,
    inout                       rx_clk_n        ,
    inout   [MIPI_LANE   -1:0]  rx_data_p       ,
    inout   [MIPI_LANE   -1:0]  rx_data_n       ,
    input   [2          -1:0]   rx_lp_ext       ,
    input                       rx_hs_rt_on     ,
    output  [2          -1:0]   rx_lp_data      ,
    output                      rx_byte_clk     ,
    output  [MIPI_LANE*8 -1:0]  rx_byte_data      
);

wire                    rx_io_clk               ;
wire                    rx_io_dly_clk           ;
wire [MIPI_LANE  -1:0]  rx_io_data              ;
wire [2         -1:0]   rx_lp_gtp[0:MIPI_LANE-1];

assign rx_lp_data = MIPI_LP_EXT=="TRUE" ? rx_lp_ext : rx_lp_gtp[0];

GTP_IOBUF_RX_MIPI # (
    .IOSTANDARD ("DEFAULT"  ),
    .TERM_DIFF  ("ON"       )
)
gtp_iobuf_rx_mipi_clk
(
    .IO     (rx_clk_p       ),
    .IOB    (rx_clk_n       ),
    .I_LP   (1'b0           ),
    .IB_LP  (1'b0           ),
    .T      (1'b1           ),
    .TB     (1'b1           ),
    .M      (1'b1           ),
    .O_HS   (rx_io_clk      ),
    .O_LP   (               ),
    .OB_LP  (               )
);

GTP_IOCLKDELAY # (
    .SIM_DEVICE         ( "LOGOS"        ),
    .DELAY_STEP_VALUE   ( MIPI_CLK_DLY   ),
    .DELAY_STEP_SEL     ( "PARAMETER"    ) 
)
gtp_ioclkdelay_clk 
(
    .CLKOUT     (rx_io_dly_clk  ),
    .DELAY_OB   (               ),
    .CLKIN      (rx_io_clk      ),
    .DELAY_STEP (               ),
    .DIRECTION  (1'b0           ),
    .LOAD       (1'b0           ),
    .MOVE       (dly_trigger    ) 
);

GTP_IOCLKDIV #
(
    .DIV_FACTOR ( "4"      ),
    .GRS_EN     ( "FALSE"  )
)
gtp_ioclkdiv_clk
(
    .CLKDIVOUT  (rx_byte_clk    ),
    .CLKIN      (rx_io_dly_clk  ),
    .RST_N      (rst_n          )
);

genvar i;

generate 
    for(i=0;i<MIPI_LANE;i=i+1) begin
        GTP_IOBUF_RX_MIPI # (
            .IOSTANDARD ("DEFAULT"  ),
            .TERM_DIFF  ("ON"       )
        )
        gtp_iobuf_rx_mipi_data
        (
            .IO     (rx_data_p[i]       ),
            .IOB    (rx_data_n[i]       ),
            .I_LP   (1'b0               ),
            .IB_LP  (1'b0               ),
            .T      (1'b1               ),
            .TB     (1'b1               ),
            .M      (rx_hs_rt_on        ),
            .O_HS   (rx_io_data[i]      ),
            .O_LP   (rx_lp_gtp[i][1]    ),
            .OB_LP  (rx_lp_gtp[i][0]    )
        );
    
        GTP_ISERDES # (
            .ISERDES_MODE ("IDES8"  ),
            .GRS_EN       ("TRUE"   ),
            .LRS_EN       ("TRUE"   ) 
        )
        gtp_iserdes_data
        (
            .DI     (rx_io_data[i]              ),
            .ICLK   (1'b0                       ),
            .RCLK   (rx_byte_clk                ),
            .DESCLK (rx_io_dly_clk              ),
            .WADDR  (3'h0                       ),
            .RADDR  (3'h0                       ),
            .RST    (~rst_n                     ), // active high, simulation need
            .DO     (rx_byte_data[8*i+7:8*i]    )
        );
    end
endgenerate

endmodule 

