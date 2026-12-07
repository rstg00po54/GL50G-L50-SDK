//****************************************Copyright (c)***********************************//
//原子哥在线教学平台：www.yuanzige.com
//技术支持：http://www.openedv.com/forum.php
//淘宝店铺：https://zhengdianyuanzi.tmall.com
//关注微信公众平台微信号："正点原子"，免费获取ZYNQ & FPGA & STM32 & LINUX资料。
//版权所有，盗版必究。
//Copyright(C) 正点原子 2023-2033
//All rights reserved                                  
//----------------------------------------------------------------------------------------
// File name:           audio_loopback
// Created by:          正点原子
// Created date:        2024年4月15日14:17:02
// Version:             V1.0
// Descriptions:        音频环回实验
//
//----------------------------------------------------------------------------------------
//****************************************************************************************//

module audio_loopback(
    input           sys_clk   ,   // 系统时钟(50MHz)
    input           sys_rst_n ,   // 系统复位

    //音频接口
    output          aud_lrc   ,   // 左右通道时钟
    output          aud_bclk  ,   // 位时钟
    input           aud_adcdat,   // 音频输入
    output          aud_mclk  ,   // 主时钟
    output          aud_dacdat,   // 音频输出

    //音频配置接口
    output          aud_scl   ,   // 音频的SCL信号
    inout           aud_sda       // 音频的SDA信号
);

//parameter define
parameter    WL = 6'd16;          // word length音频字长定义

//*****************************************************
//**                    main code
//*****************************************************

//例化PLL，输出音频的主时钟
pll_clk u_pll_clk (
    .pll_rst            (~sys_rst_n),       // input
    .clkin1             (sys_clk),          // input
    .pll_lock           ( ),                // output
    .clkout0            (aud_mclk)          // output
);

//从机模式信号产生模块
slave_signal_gen u_slave_signal_gen(
    .clk                (aud_mclk),
    .rst_n              (sys_rst_n),

    .aud_bclk           (aud_bclk),           //位时钟
    .aud_lrc            (aud_lrc)             //左右通道时钟
    );

//音频控制模块
audio_ctrl  #(
    .WL                 (WL)
)u_audio_ctrl(
    .clk                (sys_clk    ),        // 时钟信号
    .rst_n              (sys_rst_n  ),        // 复位信号

    .aud_bclk           (aud_bclk   ),        // 位时钟
    .aud_lrc            (aud_lrc    ),        // 左右通道时钟
    .aud_adcdat         (aud_adcdat ),        // 音频输入
    .aud_dacdat         (aud_dacdat ),        // 音频输出
    
    .aud_scl            (aud_scl    ),        // 音频的SCL信号
    .aud_sda            (aud_sda    )         // 音频的SDA信号
);

endmodule 