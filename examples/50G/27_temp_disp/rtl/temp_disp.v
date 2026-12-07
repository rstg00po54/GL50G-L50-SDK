//****************************************Copyright (c)***********************************//
//原子哥在线教学平台：www.yuanzige.com
//技术支持：http://www.openedv.com/forum.php
//淘宝店铺：https://zhengdianyuanzi.tmall.com
//关注微信公众平台微信号："正点原子"，免费获取ZYNQ & FPGA & STM32 & LINUX资料。
//版权所有，盗版必究。
//Copyright(C) 正点原子 2023-2033
//All rights reserved  
//----------------------------------------------------------------------------------------
// File name:           temp_disp
// Last modified Date:  2018-03-30 14:45:44
// Last Version:        V1.0
// Descriptions:        温度传感器显示
//----------------------------------------------------------------------------------------
// Created by:          正点原子
// Created date:        2018-03-30 14:46:40
// Version:             V1.0
// Descriptions:        The original version
//
//----------------------------------------------------------------------------------------
//****************************************************************************************//
module temp_disp#(
    //parameter define
    parameter    CHAR_POS_X  = 11'd1     ,    // 字符区域起始点横坐标
    parameter    CHAR_POS_Y  = 11'd1     ,    // 字符区域起始点纵坐标
    parameter    CHAR_WIDTH  = 11'd88    ,    // 字符区域宽度
    parameter    CHAR_HEIGHT = 11'd16    ,    // 字符区域高度
    parameter    WHITE       = 24'hFFFFFF,    // 背景色，白色
    parameter    BLACK       = 24'h0          // 字符颜色，黑色
)(
    input              sys_clk  ,    // 输入的系统时钟
    input              sys_rst_n,    // 输入的复位信号
    inout              dq       ,    // DS18B20温度传感器单总线
    output             lcd_hs   ,    // LCD行同步信号
	output             lcd_vs   ,    // LCD场同步信号
	output             lcd_de   ,    // LCD数据输入使能
	inout    [23:0]    lcd_rgb  ,    // LCD RGB颜色数据
	output             lcd_bl   ,    // LCD背光控制信号
	output             lcd_clk  ,    // LCD采样时钟
    output             lcd_rst  

);

//wire define
wire    [19:0]  temp_data ;    // 温度数值
wire            sign      ;    // 符号位
//*****************************************************
//**                    main code
//*****************************************************
//例化LCD显示模块
lcd_rgb_char 
#(
    .CHAR_POS_X     (CHAR_POS_X ),
    .CHAR_POS_Y     (CHAR_POS_Y ),
    .CHAR_WIDTH     (CHAR_WIDTH ),
    .CHAR_HEIGHT    (CHAR_HEIGHT),
    .WHITE          (WHITE      ),
    .BLACK          (BLACK      )
)
u_lcd_rgb_char(
    .sys_clk        (sys_clk    ),
    .sys_rst_n      (sys_rst_n  ),
    .data           (temp_data  ),     
    .lcd_hs         (lcd_hs     ),    // LCD行同步信号
    .lcd_vs         (lcd_vs     ),    // LCD场同步信号
    .lcd_de         (lcd_de     ),    // LCD数据输入使能
    .lcd_rgb        (lcd_rgb    ),    // LCD RGB888颜色数据
    .lcd_bl         (lcd_bl     ),    // LCD背光控制信号
    .lcd_clk        (lcd_clk    ),    // LCD采样时钟
    .lcd_rst        (lcd_rst    ),
    .sign           (sign       )
);

//例化DS18B20驱动模块
ds18b20_dri u1_ds18b20_dri(
    //module clock
    .clk            (sys_clk    ),    // 时钟信号（50MHz）
    .rst_n          (sys_rst_n  ),    // 复位信号
    //user interface
    .dq             (dq         ),    // DS18B20的DQ引脚数据
    .temp_data      (temp_data  ),    // 转换后得到的温度值
    .sign           (sign       )     // 符号位
);

endmodule