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

`timescale 1ns/1ps

module pgr_mipi_csi_rx_top_2lane_tb   ();

parameter MIPI_LANE     = 2                         ;
parameter MIPI_CLK_DLY  = 8'h20                     ;
parameter MIPI_LP_EXT   = "TRUE"                    ;
parameter MIPI_HS_ONLY  = "TRUE"                    ;
parameter T_CSI         = 16                        ;

parameter H_DISP        = 1920                      ;
parameter v_DISP        = 1080                      ;

parameter H_OUTPUT_SIZE = 1920/16                   ;
parameter V_OUTPUT_SIZE = 1080/16                   ;
parameter PIXEL_BIT     = 10                        ;
parameter CSI_WC        = H_OUTPUT_SIZE*PIXEL_BIT/8 ;

reg                         rst_n           ;
reg                         dly_trigger     ;
wire                        rx_clk_p        ;
wire                        rx_clk_n        ;
wire[MIPI_LANE      -1:0]   rx_data_p       ;
wire[MIPI_LANE      -1:0]   rx_data_n       ;
reg [2              -1:0]   rx_lp_ext       ;
wire                        csi_clk         ;
wire[MIPI_LANE*8    -1:0]   csi_data        ;
wire                        csi_data_vld    ;
wire                        csi_fv          ;
wire                        csi_lv          ;
reg                         rx_byte_clk     ;
reg [MIPI_LANE*8    -1:0]   rx_byte_data    ;
reg [3              -1:0]   i = 3'd0        ;
reg                         rx_clk_p_half   ;
reg                         rx_clk_p_out    ;
wire                        rx_clk_en       ;
reg [MIPI_LANE      -1:0]   rx_data_p_out   ;
wire                        rx_data_en      ;

reg                         clk_150m        ;

wire                        cmos_frame_vsync;
wire                        cmos_frame_valid;
wire[MIPI_LANE*3      :0]   cmos_frame_data ;


assign rx_clk_en    = 1'b1;
assign rx_data_en   = 1'b1;

assign rx_clk_p     = rx_clk_en     ?  rx_clk_p_out     : 1'b0  ;
assign rx_clk_n     = rx_clk_en     ? ~rx_clk_p_out     : 1'b0  ;
assign rx_data_p    = rx_data_en    ?  rx_data_p_out    : 2'h0  ;
assign rx_data_n    = rx_data_en    ? ~rx_data_p_out    : 2'h0  ;

initial begin
    rst_n = 0;
    #(T_CSI*10+1) 
        rst_n = 1;
end

initial begin
    dly_trigger = 0;
end

initial begin
    rx_byte_clk = 1;
    forever #(T_CSI/2)
        rx_byte_clk = ~rx_byte_clk; 
end

initial begin
    rx_byte_data = 16'h0000;
    wait(rst_n == 1);
    repeat(V_OUTPUT_SIZE) begin
        repeat(10) 
            @(posedge rx_byte_clk)
                rx_byte_data = 16'h0000;

        // frame start
        @(posedge rx_byte_clk)
            rx_byte_data = 16'hB8B8;
        @(posedge rx_byte_clk)
            rx_byte_data = 16'h0000;
        @(posedge rx_byte_clk)
            rx_byte_data = 16'hEE00;

        repeat(50)
            @(posedge rx_byte_clk)
                rx_byte_data = 16'h0000;

        repeat(H_OUTPUT_SIZE) begin
            // line start
            @(posedge rx_byte_clk)
                rx_byte_data = 16'hB8B8;
            @(posedge rx_byte_clk)
                rx_byte_data = 16'h0002;
            @(posedge rx_byte_clk)
                rx_byte_data = 16'hEE00;

            repeat(50)
                @(posedge rx_byte_clk)
                    rx_byte_data = 16'h0000;

            // long packet
            @(posedge rx_byte_clk)
                rx_byte_data = 16'hB8B8;
            @(posedge rx_byte_clk)
                rx_byte_data = {CSI_WC[7:0],8'h2B};
            @(posedge rx_byte_clk)
                rx_byte_data = {8'hEE,CSI_WC[15:8]};
            repeat(CSI_WC/MIPI_LANE)
                @(posedge rx_byte_clk)
                    rx_byte_data = 16'haaaa;

            repeat(50)
                @(posedge rx_byte_clk)
                    rx_byte_data = 16'h0000;

            // line end
            @(posedge rx_byte_clk)
                rx_byte_data = 16'hB8B8;
            @(posedge rx_byte_clk)
                rx_byte_data = 16'h0003;
            @(posedge rx_byte_clk)
                rx_byte_data = 16'hEE00;

            repeat(50)
                @(posedge rx_byte_clk)
                    rx_byte_data = 16'h0000;
        end

        repeat(50)
            @(posedge rx_byte_clk)
                rx_byte_data = 16'h0000;

        // frame end
        @(posedge rx_byte_clk)
            rx_byte_data = 16'hB8B8;
        @(posedge rx_byte_clk)
            rx_byte_data = 16'h0001;
        @(posedge rx_byte_clk)
            rx_byte_data = 16'hEE00;
    end

    repeat(50)
        @(posedge rx_byte_clk)
            rx_byte_data = 16'h0000;

    $stop;
end

// rx_lp_ext are not used
initial begin
    rx_lp_ext = 2'b00;
end

initial begin
    rx_clk_p_out = 1;
    forever #(T_CSI/2 /4)
        rx_clk_p_out = ~rx_clk_p_out;
end

initial begin
    rx_clk_p_half = 1;
    #(T_CSI/2 /4 /2);
    forever #(T_CSI/2 /4 /2)
        rx_clk_p_half = ~rx_clk_p_half;
end

always @(posedge rx_clk_p_half) begin
    i <= i + 1'b1;
end

always @(posedge rx_clk_p_half) begin
    rx_data_p_out[0] <= rx_byte_data[i];
    rx_data_p_out[1] <= rx_byte_data[i+8];
end

initial begin
    clk_150m = 1;
    forever #(6.667/2)
        clk_150m = ~clk_150m;
end

GTP_GRS GRS_INST    (
    .GRS_N  (1'b1   )
);    

pgr_mipi_csi_rx_top #   (
    .MIPI_LANE      (MIPI_LANE      ),
    .MIPI_CLK_DLY   (MIPI_CLK_DLY   ),
    .MIPI_LP_EXT    (MIPI_LP_EXT    ),
    .MIPI_HS_ONLY   (MIPI_HS_ONLY   ) 
)
uut
(
    .rst_n          (rst_n          ),
    .dly_trigger    (dly_trigger    ),
    .rx_clk_p       (rx_clk_p       ),
    .rx_clk_n       (rx_clk_n       ),
    .rx_data_p      (rx_data_p      ),
    .rx_data_n      (rx_data_n      ),
    .rx_lp_ext      (rx_lp_ext      ),
    .csi_clk        (csi_clk        ),
    .csi_data       (csi_data       ),
    .csi_data_vld   (csi_data_vld   ),
    .csi_fv         (csi_fv         ),  
    .csi_lv         (csi_lv         )
);


raw10_to_rgb888_top # (
    .MIPI_LANE              (MIPI_LANE)
)
u_raw10_to_rgb888_top
(
    //输入接口
    .csi_clk                (csi_clk),           //csi数据时钟      
    .pixel_clk              (clk_150m),          //像素时钟150m        	
    .rst_n                  (rst_n),             //复位信号         
    .h_disp                 (H_DISP),            //摄像头输出垂直分辨率
    .v_disp                 (V_DISP),	         //摄像头输出水平分辨率
    .csi_data               (csi_data),          //csi输入数据
    .csi_data_vld           (csi_data_vld),      //csi输入数据有效使能
    .csi_fv                 (csi_fv),            //csi场同步信号
    //输出接口                                   
    .cmos_frame_vsync       (cmos_frame_vsync),  //输出帧有效信号        
    .cmos_frame_valid       (cmos_frame_valid),  //输出RGB数据有效使能信号
    .cmos_frame_data        (cmos_frame_data)    //输出RGB有效数据        
    );
endmodule

