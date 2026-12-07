//****************************************Copyright (c)***********************************//
//原子哥在线教学平台：www.yuanzige.com
//技术支持：www.openedv.com
//淘宝店铺：http://openedv.taobao.com
//关注微信公众平台微信号："正点原子"，免费获取ZYNQ & FPGA & STM32 & LINUX资料。
//版权所有，盗版必究。
//Copyright(C) 正点原子 2018-2028
//All rights reserved
//----------------------------------------------------------------------------------------
// File name:           top_audio_sd
// Last modified Date:  2020/12/01 10:39:20
// Last Version:        V1.0
// Descriptions:        音乐播放器
//                      
//----------------------------------------------------------------------------------------
// Created by:          正点原子
// Created date:        2020/12/01 10:39:20
// Version:             V1.0
// Descriptions:        The original version
//
//----------------------------------------------------------------------------------------
//****************************************************************************************//

module top_audio_sd(    
    input                 sys_clk,      //系统时钟
    input                 sys_rst_n,    //系统复位，低电平有效                       
    //SD卡接口
    input                 sd_miso,      //SD卡SPI串行输入数据信号
    output                sd_clk ,      //SD卡SPI时钟信号
    output                sd_cs  ,      //SD卡SPI片选信号
    output                sd_mosi,      //SD卡SPI串行输出数据信号 
    //音频接口    
    output                aud_mclk  ,
    output                aud_bclk  ,               
    output                aud_lrc   ,               
    input                 aud_adcdat,               
    output                aud_dacdat,               
    output                aud_scl   ,               
    inout                 aud_sda   
    );

//parameter define    
parameter    WL         = 6'd16;       //word length音频字长定义     
parameter    START_ADDR = 20'd157984;  //音乐存放的起始地址
parameter    AUDIO_SEC  = 17'd79076;   //音乐占用的扇区数	    

//wire define  
wire         clk_50m        ;  //50mhz时钟
wire         clk_50m_180deg ;  //50Mhz相位偏移180度时钟
wire         locked         ;  //时钟锁定信号 
wire         rst_n          ;  //全局复位 

wire  [31:0] rd_sec_addr    ;  //读SD卡扇区地址
wire         rd_start_en    ;  //开始读出使能
wire         rd_busy        ;  //读忙信号
wire         rd_val_en      ;  //数据读取有效使能信号
wire  [15:0] music_data     ;  //音乐数据
wire  [ 9:0] wrusedw_cnt    ;  //fifo内剩余写入的字数
wire  [15:0] rd_val_data    ;  //读数据
wire         sd_init_done   ;  //SD卡初始化完成
wire         tx_done        ;  //一次发送完成
wire  [15:0] dac_data       ;  //音频数据

//*****************************************************
//**                    main code
//*****************************************************

//待时钟锁定后产生复位结束信号
assign  rst_n = sys_rst_n & locked;

//时钟IP核
pll u_pll (
  .pll_rst(1'b0),          // input
  .clkin1(sys_clk),        // input
  .pll_lock(locked),       // output
  .clkout0(clk_50m),       // output
  .clkout1(clk_50m_180deg),// output
  .clkout2(aud_mclk)       // output
);

//SD卡顶层控制模块
sd_ctrl_top u_sd_ctrl_top(
    .clk_ref           (clk_50m),
    .clk_ref_180deg    (clk_50m_180deg),
    .rst_n             (rst_n),
    //SD卡接口
    .sd_miso           (sd_miso),
    .sd_clk            (sd_clk),
    .sd_cs             (sd_cs),
    .sd_mosi           (sd_mosi),
    //用户写SD卡接口
    .wr_start_en       (1'b0),            //不需要写入数据,写入接口赋值为0
    .wr_sec_addr       (32'b0),
    .wr_data           (16'b0),
    .wr_busy           (),
    .wr_req            (),
    //用户读SD卡接口
    .rd_start_en       (rd_start_en),
    .rd_sec_addr       (rd_sec_addr),
    .rd_busy           (rd_busy),
    .rd_val_en         (rd_val_en),
    .rd_val_data       (rd_val_data),
    
    .sd_init_done      (sd_init_done)
    );     

//SD卡读音乐控制模块    
audio_sd_ctrl #(
	.START_ADDR   (START_ADDR),       //音乐存放的起始地址
	.AUDIO_SEC    (AUDIO_SEC )        //音乐占用的扇区数
) u_audio_sd_ctrl(                    
	//system clock                    
	.sd_clk       (clk_50m       ),   //SD卡时钟信号
	.aud_bclk     (aud_bclk      ),   //音频位时钟信号
	.rst_n        (rst_n         ),   //复位信号
	//user interface                  
	.sd_init_done (sd_init_done  ),   //SD卡初始化完成
	.rd_busy      (rd_busy       ),   //读忙信号
	.tx_done      (tx_done       ),   
	.music_data   (music_data    ),   //音乐数据
	.wrusedw_cnt  (wrusedw_cnt   ),   //fifo内剩余写入的字数
	.rd_start_en  (rd_start_en   ),   //开始读出使能
	.rd_sec_addr  (rd_sec_addr   ),   //读SD卡扇区地址
	.dac_data     (dac_data      )    //音频数据
);                                    
                                      
//异步FIFO                            
fifo u_fifo (
  .wr_clk(clk_50m),                       // input
  .wr_rst(~rst_n),                        // input
  .wr_en(rd_val_en),                      // input
  .wr_data(rd_val_data),                  // input [15:0]
  .wr_full(wrfull),                       // output
  .wr_water_level(wrusedw_cnt),           // output [10:0]
  .almost_full(),                         // output
  .rd_clk(aud_bclk),                      // input
  .rd_rst(~rst_n),                        // input
  .rd_en(tx_done),                        // input
  .rd_data(music_data),                   // output [15:0]
  .rd_empty(rdempty),                     // output
  .rd_water_level(),                      // output [10:0]
  .almost_empty()                         // output
);
//从机模式信号产生模块
slave_signal_gen u_slave_signal_gen(
    .clk                (aud_mclk),
    .rst_n              (rst_n),
                      
    .aud_bclk           (aud_bclk),   //位时钟
    .aud_lrc            (aud_lrc)     //左右通道时钟
    );

//音频控制模块
audio_ctrl  #(
    .WL                 (WL)
)u_audio_ctrl(
    .clk                (clk_50m    ),// 时钟信号
    .rst_n              (rst_n  ),    // 复位信号

    .aud_bclk           (aud_bclk   ),// 位时钟
    .aud_lrc            (aud_lrc    ),// 左右通道时钟
    .aud_adcdat         (aud_adcdat ),// 音频输入
    .aud_dacdat         (aud_dacdat ),// 音频输出
    
    .aud_scl            (aud_scl    ),// 音频的SCL信号
    .aud_sda            (aud_sda    ),// 音频的SDA信号
    
    .adc_data           (           ),// 输入的音频数据
    .dac_data           (dac_data   ),// 输出的音频数据
    .rx_done            (),           // 一次接收完成
    .tx_done            (tx_done)     // 一次发送完成
);
    
endmodule

