//****************************************Copyright (c)***********************************//
//原子哥在线教学平台：www.yuanzige.com
//技术支持：www.openedv.com
//淘宝店铺：http://openedv.taobao.com
//关注微信公众平台微信号："正点原子"，免费获取ZYNQ & FPGA & STM32 & LINUX资料。
//版权所有，盗版必究。
//Copyright(C) 正点原子 2018-2028
//All rights reserved
//----------------------------------------------------------------------------------------
// File name:           flash_rw
// Last modified Date:  2020/12/01 10:39:20
// Last Version:        V1.0
// Descriptions:        FLASH读写实验
//                      
//----------------------------------------------------------------------------------------
// Created by:          正点原子
// Created date:        2020/12/01 10:39:20
// Version:             V1.0
// Descriptions:        The original version
//
//----------------------------------------------------------------------------------------
//****************************************************************************************//
module flash_rw(

	input            sys_clk      ,
	input            sys_rst_n    ,
	
	input            idle_flag_p  ,
	input            w_data_req   ,
	output reg[3:0 ] cmd_cnt      ,
	output reg       spi_start    ,//spi开启使能。
	output reg[7:0 ] spi_cmd      ,
	output reg[7:0 ] spi_data      
   
);

//指令集
parameter WEL_CMD      	= 16'h06;
parameter SE_CMD    	= 16'hd8;
parameter BE_CMD    	= 16'hc7;
parameter READ_CMD     	= 16'h03;
parameter WRITE_CMD    	= 16'h02;
parameter R_STA_REG_CMD	= 16'h05;

//reg define
reg[3:0] flash_start;

//*****************************************************
//**                    main code
//*****************************************************

always @(posedge sys_clk or negedge sys_rst_n )begin
	if(!sys_rst_n)
		flash_start <= 0;
	else if(flash_start <= 5)
	    flash_start <= flash_start + 1;
	else
		flash_start <= flash_start;
end

always @(posedge sys_clk or negedge sys_rst_n )begin
	if(!sys_rst_n)
		cmd_cnt <= 0;
	else if(flash_start == 4)
	    spi_start <= 1'b1;
	else if(idle_flag_p && cmd_cnt < 10)begin
	    cmd_cnt <= cmd_cnt+1;
		spi_start <= 1'b1;
	end
	else begin
		cmd_cnt <= cmd_cnt;
		spi_start <= 1'b0;
	end
end

always @(posedge sys_clk or negedge sys_rst_n )begin
	if(!sys_rst_n)
		spi_data <= 8'd0;
	else if(w_data_req)
		spi_data <= spi_data+1'b1;
	else
		spi_data <= spi_data;
end

always @(*)begin
	case(cmd_cnt)
		0 : spi_cmd = WEL_CMD		;			//写使能
		1 : spi_cmd = BE_CMD		;			//全擦除
		2 : spi_cmd = R_STA_REG_CMD	;			//轮询
		3 : spi_cmd = WEL_CMD		;			//写使能
		4 : spi_cmd = WRITE_CMD		;			//写数据
		5 : spi_cmd = R_STA_REG_CMD	;			//轮询
		6 : spi_cmd = READ_CMD		;			//读数据
		7 : spi_cmd = WEL_CMD		;			//写使能
		8 : spi_cmd = SE_CMD		;			//块擦除
		9 : spi_cmd = R_STA_REG_CMD	;			//轮询
		10: spi_cmd = READ_CMD		;			//读状态
		
	default:;
	endcase
end

endmodule









