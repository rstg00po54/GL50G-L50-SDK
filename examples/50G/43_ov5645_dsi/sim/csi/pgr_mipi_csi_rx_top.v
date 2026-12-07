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
//  |____  |   \ _|  | |   Description   : MIPI CSI-2 top module, D-PHY version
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

module pgr_mipi_csi_rx_top #   (
    parameter MIPI_LANE     = 4         ,
    parameter MIPI_CLK_DLY  = 8'h00     ,
    parameter MIPI_LP_EXT   = "TRUE"    ,
    parameter MIPI_HS_ONLY  = "TRUE"
)(
    input                           rst_n           ,
    input                           dly_trigger     ,
    inout                           rx_clk_p        ,
    inout                           rx_clk_n        ,
    inout   [MIPI_LANE      -1:0]   rx_data_p       ,
    inout   [MIPI_LANE      -1:0]   rx_data_n       ,
    input   [2              -1:0]   rx_lp_ext       ,
    output                          csi_clk         ,
    output  [MIPI_LANE*8    -1:0]   csi_data        ,
    output                          csi_data_vld    ,
    output                          csi_fv          ,  
    output                          csi_lv
);

wire[MIPI_LANE*8    -1:0]   dphy_data   ;

pgr_mipi_dphy_rx_top # (
    .MIPI_LANE      (MIPI_LANE      ),
    .MIPI_CLK_DLY   (MIPI_CLK_DLY   ),
    .MIPI_LP_EXT    (MIPI_LP_EXT    ),
    .MIPI_HS_ONLY   (MIPI_HS_ONLY   )
)
u_pgr_mipi_dphy_rx_top
(
    .rst_n          (rst_n          ),
    .dly_trigger    (dly_trigger    ),
    .rx_clk_p       (rx_clk_p       ),
    .rx_clk_n       (rx_clk_n       ),
    .rx_data_p      (rx_data_p      ),
    .rx_data_n      (rx_data_n      ),
    .rx_lp_ext      (rx_lp_ext      ),
    .dphy_clk       (csi_clk        ),
    .dphy_data      (dphy_data      )
);

pgr_mipi_csi_decode #   (
    .MIPI_LANE      (MIPI_LANE       )
)
u_pgr_mipi_csi_decode
(
    .clk            (csi_clk        ),
    .rst_n          (rst_n          ),
    .dphy_data      (dphy_data      ),
    .csi_data       (csi_data       ),
    .csi_data_vld   (csi_data_vld   ),
    .csi_fv         (csi_fv         ),
    .csi_lv         (csi_lv         )
);

endmodule

