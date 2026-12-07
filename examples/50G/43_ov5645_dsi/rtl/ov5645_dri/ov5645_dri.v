//****************************************Copyright (c)***********************************//
//原子哥在线教学平台：www.yuanzige.com
//技术支持：www.openedv.com
//淘宝店铺：http://openedv.taobao.com
//关注微信公众平台微信号："正点原子"，免费获取ZYNQ & FPGA & STM32 & LINUX资料。
//版权所有，盗版必究。
//Copyright(C) 正点原子 2018-2028
//All rights reserved
//----------------------------------------------------------------------------------------
// File name:			ov5645_dri
// Last modified Date:	2023/10/10 9:19:08
// Last Version:		V1.0
// Descriptions:		OV5645摄像头驱动
//						
//----------------------------------------------------------------------------------------
// Created by:			正点原子
// Created date:		2023/10/10 9:19:08
// Version:				V1.0
// Descriptions:		The original version
//
//----------------------------------------------------------------------------------------
//****************************************************************************************//

module ov5645_dri (
	input			clk				,  //时钟
	input			rst_n			,  //复位信号,低电平有效
	
	input  [1:0]    mipi_dsi_id     ,
	//摄像头接口 
	output			cam_rst_n		,  //cmos 复位信号，低电平有效
	output			cam_pwdn		,  //cmos 电源休眠模式选择信号
	output			cam_scl			,  //cmos SCCB_SCL线
	inout			cam_sda			,  //cmos SCCB_SDA线
	output			cam_init_done	
);

//parameter define
parameter SLAVE_ADDR = 7'h3C		  ; //OV5645的器件地址7'h1a
parameter BIT_CTRL	 = 1'b1			  ; //OV5645的字节地址为16位  0:8位 1:16位
parameter CLK_FREQ	 = 27'd50_000_000 ; //i2c_dri模块的驱动时钟频率 
parameter I2C_FREQ	 = 18'd250_000	  ; //I2C的SCL时钟频率,不超过400KHz

//wire difine
wire		i2c_exec	   ;  //I2C触发执行信号
wire [23:0] i2c_data	   ;  //I2C要配置的地址与数据(高8位地址,低8位数据)		   
wire		i2c_done	   ;  //I2C寄存器配置完成信号
wire		i2c_dri_clk	   ;  //I2C操作时钟
wire [ 7:0] i2c_data_r	   ;  //I2C读出的数据
wire		i2c_rh_wl	   ;  //I2C读写控制信号

//*****************************************************
//**					main code					   
//*****************************************************

//I2C配置模块
i2c_ov5645_rgb565_cfg u_i2c_cfg(
	.clk				(i2c_dri_clk),
	.rst_n				(rst_n),
	 
	.cam_rst_n			(cam_rst_n),	  
	.cam_pwdn			(cam_pwdn),		
	.i2c_exec			(i2c_exec),
	.i2c_data			(i2c_data),
	.i2c_rh_wl			(i2c_rh_wl),		//I2C读写控制信号
	.i2c_done			(i2c_done), 
	.i2c_data_r			(i2c_data_r),	
	
	.mipi_dsi_id        (mipi_dsi_id),				  
	.init_done			(cam_init_done) 
	);	  

//I2C驱动模块
i2c_dri #(
	.SLAVE_ADDR			(SLAVE_ADDR),		//参数传递
	.CLK_FREQ			(CLK_FREQ  ),			   
	.I2C_FREQ			(I2C_FREQ  ) 
	)
u_i2c_dri(
	.clk				(clk),
	.rst_n				(rst_n	   ),

	.i2c_exec			(i2c_exec  ),	
	.bit_ctrl			(BIT_CTRL  ),	
	.i2c_rh_wl			(i2c_rh_wl),		//固定为0，只用到了IIC驱动的写操作   
	.i2c_addr			(i2c_data[23:8]),	
	.i2c_data_w			(i2c_data[7:0]),   
	.i2c_data_r			(i2c_data_r),	
	.i2c_done			(i2c_done  ),
	
	.scl				(cam_scl   ),	
	.sda				(cam_sda   ),	

	.dri_clk			(i2c_dri_clk)		//I2C操作时钟
	);

endmodule 