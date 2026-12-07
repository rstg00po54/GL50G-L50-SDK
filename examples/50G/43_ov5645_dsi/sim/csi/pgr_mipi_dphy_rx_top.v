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
//  |____  |   \ _|  | |   Description   : Camera configure top module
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

module pgr_mipi_dphy_rx_top #  (
    parameter MIPI_LANE     = 4         ,
    parameter MIPI_CLK_DLY  = 8'h00     ,
    parameter MIPI_LP_EXT   = "TRUE"    ,
    parameter MIPI_HS_ONLY  = "TRUE"
)(
    input                           rst_n       ,
    input                           dly_trigger ,
    inout                           rx_clk_p    ,
    inout                           rx_clk_n    ,
    inout   [MIPI_LANE      -1:0]   rx_data_p   ,
    inout   [MIPI_LANE      -1:0]   rx_data_n   ,
    input   [2              -1:0]   rx_lp_ext   ,
    output                          dphy_clk    ,
    output  [MIPI_LANE*8    -1:0]   dphy_data
);

wire[2              -1:0]   rx_lp_data      ;
wire                        rx_hs_rt_on     ;
wire                        rx_hs_rt_on_dly ;
wire[MIPI_LANE*8    -1:0]   rx_byte_data    ;
wire[MIPI_LANE*8    -1:0]   rx_align_data   ;
wire[MIPI_LANE      -1:0]   flag_align      ;

pgr_dphy_io_switch #    (
    .MIPI_HS_ONLY   (MIPI_HS_ONLY   )
)
u_pgr_dphy_io_switch 
(
    .clk            (dphy_clk       ),
    .rst_n          (rst_n          ),
    .rx_lp_data     (rx_lp_data     ),
    .rx_hs_rt_on_dly(rx_hs_rt_on_dly),
    .rx_hs_rt_on    (rx_hs_rt_on    )
);

pgr_dphy_deserialize #  (
    .MIPI_LANE      (MIPI_LANE      ),
    .MIPI_CLK_DLY   (MIPI_CLK_DLY   ),
    .MIPI_LP_EXT    (MIPI_LP_EXT    )
)
u_pgr_dphy_deserialize
(
    .rst_n          (rst_n          ),
    .dly_trigger    (dly_trigger    ),
    .rx_clk_p       (rx_clk_p       ),
    .rx_clk_n       (rx_clk_n       ),
    .rx_data_p      (rx_data_p      ),
    .rx_data_n      (rx_data_n      ),
    .rx_lp_ext      (rx_lp_ext      ),
    .rx_hs_rt_on    (rx_hs_rt_on    ),
    .rx_lp_data     (rx_lp_data     ),
    .rx_byte_clk    (dphy_clk       ),
    .rx_byte_data   (rx_byte_data   )
);

genvar i;
generate for(i=0;i<=MIPI_LANE-1;i=i+1)
    pgr_dphy_align      u_pgr_dphy_align                (
        .clk            (dphy_clk                       ),
        .rst_n          (rst_n                          ),
        .clr_align      (~rx_hs_rt_on_dly               ),
        .rx_byte_data   (rx_byte_data[(i+1)*8-1:i*8]    ),
        .rx_align_data  (rx_align_data[(i+1)*8-1:i*8]   ),
        .flag_align     (flag_align[i]                  )
    );
endgenerate

pgr_dphy_bond #     (
    .MIPI_LANE      (MIPI_LANE   )
)
u_pgr_dphy_bond
(
    .clk            (dphy_clk       ),
    .rst_n          (rst_n          ),
    .flag_align     (flag_align     ),
    .rx_align_data  (rx_align_data  ),
    .rx_bond_data   (dphy_data      )
);

endmodule

