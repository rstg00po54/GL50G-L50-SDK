//****************************************Copyright (c)***********************************//
//原子哥在线教学平台：www.yuanzige.com
//技术支持：www.openedv.com
//淘宝店铺：http://openedv.taobao.com
//关注微信公众平台微信号："正点原子"，免费获取ZYNQ & FPGA & STM32 & LINUX资料。
//版权所有，盗版必究。
//Copyright(C) 正点原子 2018-2028
//All rights reserved
//----------------------------------------------------------------------------------------
// File name:			top_ov5645_hdmi
// Last modified Date:	2023/10/10 9:19:08
// Last Version:		V1.0
// Descriptions:		OV5645摄像头HDMI显示顶层
//						
//----------------------------------------------------------------------------------------
// Created by:			正点原子
// Created date:		2023/10/10 9:19:08
// Version:				V1.0
// Descriptions:		The original version
//
//----------------------------------------------------------------------------------------
//****************************************************************************************//

module ip_cfg(

	input             clk              ,
	input             rst_n            ,
	
	input      [1:0]  mipi_dsi_id      ,
	output reg [10:0] h_disp           ,
	output reg [10:0] v_disp           ,
	output reg        axi_init_axi_txn

);

parameter H_DISP_1080 = 1080 ;
parameter V_DISP_1080 = 1920 ;
parameter H_DISP_720 = 720 ;
parameter V_DISP_720 = 1280 ;

always @(posedge clk or negedge rst_n )begin
	if(~rst_n)begin
		h_disp <= H_DISP_1080 ;
        v_disp <= V_DISP_1080 ;
	end
	else if(mipi_dsi_id == 2'd1)begin
		h_disp <= H_DISP_720 ;
        v_disp <= V_DISP_720 ;
	end
	else begin
		h_disp <= H_DISP_1080 ;
        v_disp <= V_DISP_1080 ;
	end
end

always @(posedge clk or negedge rst_n )begin
	if(~rst_n)
		axi_init_axi_txn <= 1'b0;
	else if(mipi_dsi_id != 0)
		axi_init_axi_txn <= 1'b1;
	else
		axi_init_axi_txn <= 1'b0;
end

endmodule