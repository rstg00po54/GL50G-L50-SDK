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
//  |____  |   \ _|  | |   Description   : Turn on or off internal terminal resister
//       | |         | |                   according to lp signal
//       | |_________| |                  
//       |_____________|
//
//============================================================================= 
//  Revision History:
//  Date          By            Version     Revision Description
//-----------------------------------------------------------------------------
//  2019/9/9      qkzhang       1.0         Initial version
//=============================================================================

module pgr_dphy_io_switch # (
    parameter MIPI_HS_ONLY  = "TRUE"
)(
    input                   clk             ,
    input                   rst_n           ,
    input       [2  -1:0]   rx_lp_data      ,
    output                  rx_hs_rt_on_dly ,
    output                  rx_hs_rt_on    
);

reg rx_hs_rt_on_tmp   ;
reg[7:0] rx_hs_rt_on_d;
reg[1:0] rx_lp_data_r1;
reg[1:0] rx_lp_data_r2;

assign rx_hs_rt_on = MIPI_HS_ONLY=="TRUE" ? 1'b1 : rx_hs_rt_on_tmp; 

reg [2  -1:0]   state_c;
reg [2  -1:0]   state_n;

localparam S_LP11   = 2'd0;
localparam S_LP01   = 2'd1;
localparam S_LP00   = 2'd2;

wire lp11to01;
wire lp01to00;
wire lp00to11;

always @(posedge clk or negedge rst_n) begin
    if(!rst_n)begin
        rx_lp_data_r1 <= 2'b00;
        rx_lp_data_r2 <= 2'b00;
    end     
    else begin
        rx_lp_data_r1 <= rx_lp_data;
        rx_lp_data_r2 <= rx_lp_data_r1;
    end     
end

always @(posedge clk or negedge rst_n) begin
    if(!rst_n)
        state_c <= S_LP11;
    else
        state_c <= state_n;
end

always @* begin
    case(state_c)
        S_LP11:
            if(lp11to01)
                state_n = S_LP01;
            else
                state_n = state_c;
        S_LP01:
            if(lp01to00)
                state_n = S_LP00;
            else
                state_n = state_c;
        S_LP00:
            if(lp00to11)
                state_n = S_LP11;
            else
                state_n = state_c;
        default:
            state_n = S_LP11;
    endcase
end

assign lp11to01 = state_c == S_LP11 && rx_lp_data_r2 == 2'b01;
assign lp01to00 = state_c == S_LP01 && rx_lp_data_r2 == 2'b00;
assign lp00to11 = state_c == S_LP00 && rx_lp_data_r2 == 2'b11;

always @(posedge clk or negedge rst_n) begin
    if(!rst_n)
        rx_hs_rt_on_tmp <= 1'b0;
    else if(lp01to00)
        rx_hs_rt_on_tmp <= 1'b1;
    else if(lp00to11)
        rx_hs_rt_on_tmp <= 1'b0;
end

always @(posedge clk or negedge rst_n) begin
    if(!rst_n)
        rx_hs_rt_on_d <= 8'd0;
    else 
        rx_hs_rt_on_d <= {rx_hs_rt_on_d[6:0],rx_hs_rt_on}; 
end

assign rx_hs_rt_on_dly = rx_hs_rt_on_d[7] && rx_hs_rt_on;//after rx_hs_rt_on delay 8clk ,start to word align,otherwise may misjudge B8

endmodule

