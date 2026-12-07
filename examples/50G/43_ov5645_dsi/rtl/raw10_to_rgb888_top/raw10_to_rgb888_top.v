//****************************************Copyright (c)***********************************//
//原子哥在线教学平台：www.yuanzige.com
//技术支持：http://www.openedv.com/forum.php
//淘宝店铺：https://zhengdianyuanzi.tmall.com
//关注微信公众平台微信号："正点原子"，免费获取ZYNQ & FPGA & STM32 & LINUX资料。
//版权所有，盗版必究。
//Copyright(C) 正点原子 2023-2033
//All rights reserved                                  
//----------------------------------------------------------------------------------------
// File name:           raw10_to_rgb888_top
// Created by:          正点原子
// Created date:        2023年10月30日17:52:55
// Version:             V1.0
// Descriptions:        raw10转rgb888顶层模块
//
//----------------------------------------------------------------------------------------
//****************************************************************************************//

module raw10_to_rgb888_top # ( 
    parameter MIPI_LANE       = 2             
)(
    //输入接口  
    input                 			csi_clk,    		//csi数据时钟      
    input                 			pixel_clk,  		//像素时钟100m        	
    input                 			rst_n,      		//复位信号         
							
    input       [MIPI_LANE*8-1:0]   csi_data,       	//csi输入数据
    input                 			csi_data_vld,   	//csi输入数据有效使能
    input                 			csi_fv,         	//csi场同步信号
    input       [10:0]          	h_disp,         	//摄像头输出水平分辨率
    input       [10:0]          	v_disp,         	//摄像头输出垂直分辨率
	
    //输出接口 
    output                			cmos_frame_vsync ,  //输出帧有效信号    
    output                			cmos_frame_valid ,  //输出RGB数据有效使能信号
    output       [23:0]   			cmos_frame_data     //输出RGB有效数据        
    );
	
//reg define
reg						csi_fv_r;
reg						csi_data_vld_d0;	
reg						mask_csi_data;
reg						frame_data_en;
reg						data_raw10_vld;
reg	[MIPI_LANE*8-1:0]	data_raw10;
reg						rd_en_r;
reg						csi_fv_t;
reg						csi_fv_t0;
reg					    rd_en;
reg					    csi_fv_rise;
reg [7:0] 				csi_fv_t_d;
reg  					csi_fv_rise_p;
reg [10:0] 				h_disp_t;
reg [10:0] 				h_disp_t0;
reg [10:0] 				v_disp_t;
reg [10:0] 				v_disp_t0;
reg [10:0] 				cnt_rd_en;

//wire define
wire					data_raw8_vld;
wire [MIPI_LANE*8-1:0]	data_raw8;
wire [7:0]				rd_data;
wire [23:0]				data_rgb888;
wire [11:0] 			rd_water_level;
wire                    data_rgb888_vld;
 
//*****************************************************
//**                    main code
//*****************************************************	

assign cmos_frame_vsync = csi_fv_t_d[0];
assign cmos_frame_valid = data_rgb888_vld;
assign cmos_frame_data = data_rgb888;

//对异步信号做同步处理
always @(posedge pixel_clk or negedge rst_n) begin
    if(!rst_n)begin
        csi_fv_t <= 1'b0;
        csi_fv_t0 <= 1'b0;
        csi_fv_rise_p <= 1'b0;
		h_disp_t <= 11'd0;
		h_disp_t0 <= 11'd0;	
		v_disp_t <= 11'd0;
		v_disp_t0 <= 11'd0;			
	end	
    else begin
        csi_fv_t <= csi_fv;
        csi_fv_t_d <= {csi_fv_t_d[6:0],csi_fv_t};
        csi_fv_rise_p <= csi_fv_t_d[0] && ~csi_fv_t_d[6];
		h_disp_t <= h_disp;
		h_disp_t0 <= h_disp_t;	
		v_disp_t <= v_disp;
		v_disp_t0 <= v_disp_t;			
	end	
end

always @(posedge csi_clk or negedge rst_n) begin
    if(!rst_n)begin
        csi_fv_r <= 1'b0;
        csi_fv_rise <= 1'b0;
	end	
    else begin
        csi_fv_r <= csi_fv;
        csi_fv_rise <= 	csi_fv && ~csi_fv_r;	
	end	
end

//产生fifo的读使能信号
always @(posedge pixel_clk or negedge rst_n) begin
    if(!rst_n)
        rd_en <= 0;
    else if(rd_water_level >= h_disp_t0 - 1)
        rd_en <= 1;
    else if(cnt_rd_en >= h_disp_t0 - 1)
        rd_en <= 0;
    else
        rd_en <= rd_en;
end

//对读使能进行计数
always @(posedge pixel_clk or negedge rst_n) begin
    if(!rst_n)
        cnt_rd_en <= 11'd0;
    else if(rd_en)
        cnt_rd_en <= cnt_rd_en + 11'd1;
    else
        cnt_rd_en <= 11'd0;
end

// fifo的输出数据是晚读使能一拍的
always @(posedge pixel_clk or negedge rst_n) begin
    if(!rst_n)
        rd_en_r <= 0;
    else 
        rd_en_r <= rd_en;
end

//raw10转raw8模块
raw10_to_raw8 #   (
    .MIPI_LANE       (MIPI_LANE       )
)
u_raw10_to_raw8
(
    .clk            (csi_clk        ),
    .rst_n          (rst_n          ),
    .in_data        (csi_data     ),
    .in_vld         (csi_data_vld ),
    .out_data       (data_raw8      ),
    .out_vld        (data_raw8_vld  )
);	


fifo_lane  u_fifo_lane    (
    .wr_clk         (csi_clk        ),
    .wr_rst         (~rst_n || csi_fv_rise),
    .wr_en          (data_raw8_vld  ),
    .wr_data        (data_raw8 ),
    .wr_full        (),
    .almost_full    (),
	.rd_water_level (rd_water_level),
    .rd_clk         (pixel_clk),
    .rd_rst         (~rst_n || csi_fv_rise_p ),
    .rd_en          (rd_en),
    .rd_data        (rd_data),
    .rd_empty       (),
    .almost_empty   ()
);

//raw8转rgb888模块
raw8_to_rgb888  u_raw8_to_rgb888
(
    .clk            (pixel_clk       ),
    .rst_n          (rst_n && ~csi_fv_rise_p  ),
    .h_disp         (h_disp_t0),
    .v_disp         (v_disp_t0),		
    .in_data        (rd_data[7:0]        ),
    .in_vld         (rd_en_r        ),
    .out_data       (data_rgb888   ),
    .out_vld        (data_rgb888_vld)
);

    
endmodule