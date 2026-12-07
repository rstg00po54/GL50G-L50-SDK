//****************************************Copyright (c)***********************************//
//原子哥在线教学平台：www.yuanzige.com
//技术支持：www.openedv.com
//淘宝店铺：http://openedv.taobao.com
//关注微信公众平台微信号："正点原子"，免费获取ZYNQ & FPGA & STM32 & LINUX资料。
//版权所有，盗版必究。
//Copyright(C) 正点原子 2018-2028
//All rights reserved
//----------------------------------------------------------------------------------------
// File name:           audio_record
// Last modified Date:  2020/05/28 20:28:08
// Last Version:        V1.0
// Descriptions:        录音实验顶层
//                      
//----------------------------------------------------------------------------------------
// Created by:          正点原子
// Created date:        2020/05/28 20:28:08
// Version:             V1.0
// Descriptions:        The original version
//
//----------------------------------------------------------------------------------------
//****************************************************************************************//

module audio_record(
    input             sys_clk    ,
    input             sys_rst_n  ,   
    //按键
    input   [1:0]     key        ,    
    //音频芯片     
    output            aud_mclk   ,
    output            aud_bclk   ,               
    output            aud_lrc    ,               
    input             aud_adcdat ,               
    output            aud_dacdat ,               
    output            aud_scl    ,               
    inout             aud_sda    ,
    //DDR3接口
    output            mem_rst_n  ,                       
    output            mem_ck     ,
    output            mem_ck_n   ,
    output            mem_cke    ,
    output            mem_ras_n  ,
    output            mem_cas_n  ,
    output            mem_we_n   , 
    output            mem_odt    ,
    output            mem_cs_n   ,
    output 	[13:0]    mem_a      ,   
    output 	[2:0]     mem_ba     ,   
    inout 	[1:0]     mem_dqs    ,
    inout 	[1:0]     mem_dqs_n  ,
    inout 	[15:0]    mem_dq     ,
    output 	[1:0]     mem_dm
    );
    
//parameter define    
parameter      WL = 6'd16;     // word length音频字长定义   
//录音时长控制 TIME_RECORD = 48000*2*录音时间(秒)
parameter      TIME_RECORD = 24'd960000;     

//wire define
wire           ddr3_init_done ;
wire           rx_done        ; // 一次采集完成
wire           tx_done        ; // 一次发送完成
wire   [15:0]  dac_data       ; // 输出的音频数据
wire   [15:0]  adc_data       ; // 输入的音频数据
wire   [ 1:0]  key_filter     ; //按键
wire           wr_load        ;     
wire           rd_load        ; 
wire           wr_en          ; //DDR3控制器模块写使能
wire   [15:0]  wr_data        ; //DDR3控制器模块写数据
wire           rd_en          ; //DDR3控制器模块读使能
wire   [15:0]  rd_data        ; //DDR3控制器模块读数据

//*****************************************************
//**                    main code
//***************************************************** 

pll u_pll (
    .pll_rst            (~sys_rst_n),       // input
    .clkin1             (sys_clk),          // input
    .pll_lock           ( ),                // output
    .clkout0            (aud_mclk)          // output
    );

//例化消抖模块
key_debounce u_key_debounce(
    .sys_clk            (sys_clk     ),     // 50MHz时钟
    .sys_rst_n          (sys_rst_n   ),     // 复位信号，低有效
    .key                (key         ),     // 外部按键输入
    .key_filter         (key_filter  )      // 按键消抖后的数据
    );    
    
//音频从机模式信号产生模块
slave_signal_gen u_slave_signal_gen(
    .clk                (aud_mclk),
    .rst_n              (sys_rst_n),

    .aud_bclk           (aud_bclk),         //位时钟
    .aud_lrc            (aud_lrc)           //左右通道时钟
    );

//音频控制模块
audio_ctrl  #(
    .WL                 (WL)
)u_audio_ctrl(
    .clk                (sys_clk    ),      //时钟信号
    .rst_n              (sys_rst_n  ),      //复位信号
    
    .aud_bclk           (aud_bclk   ),      //位时钟
    .aud_lrc            (aud_lrc    ),      //左右通道时钟
    .aud_adcdat         (aud_adcdat ),      //音频输入
    .aud_dacdat         (aud_dacdat ),      //音频输出
        
    .aud_scl            (aud_scl    ),      //音频的SCL信号
    .aud_sda            (aud_sda    ),      //音频的SDA信号
        
    .adc_data           (adc_data   ),      //输入的音频数据
    .dac_data           (dac_data   ),      //输出的音频数据
    .rx_done            (rx_done    ),      //一次接收完成
    .tx_done            (tx_done    )       //一次发送完成
);

//例化录音控制模块
record_ctrl #(.TIME_RECORD (TIME_RECORD)
) u_record_ctrl(
    .clk                (aud_bclk),
    .rst_n              (sys_rst_n),
    //按键 
    .record_key         (key_filter[0]),    // 消抖后的key0做为录音按键
    .play_key           (key_filter[1]),    // 消抖后的key1做为播放按键
    //音频用户接口            
    .rx_done            (rx_done),
    .adc_data           (adc_data),
    .tx_done            (tx_done),
    .dac_data           (dac_data),
    //SDRAM/DDR3控制器用户接口          
    .init_calib_complete(ddr3_init_done),
    .rd_data            (rd_data),
    .wr_en              (wr_en  ),
    .wr_data            (wr_data),
    .rd_en              (rd_en  ),
    .wr_load            (wr_load),
    .rd_load            (rd_load)
);
  
// ddr3控制模块
ddr3_ctrl_top u_ddr3_ctrl_top(
    .clk              (sys_clk      ),
    .rst_n            (sys_rst_n    ),
    .ddr3_init_done   (ddr3_init_done),     //ddr初始化完成信号
    // 用户接口           
    .wd_clk           (aud_bclk     ),      //写时钟
    .rd_clk           (aud_bclk     ),      //读时钟
    .wd_en            (wr_en        ),      //数据有效使能信号
    .wd_data          (wr_data      ),      //写有效数据
    .rd_en            (rd_en        ),      //DDR3 读使能
    .rd_data          (rd_data      ),      //rfifo输出数据
    .addr_rd_min      (28'b0        ),      //读DDR3的起始地址
    .addr_rd_max      (TIME_RECORD  ),      //读DDR的结束地址
    .rd_burst_len     (32           ),      //从DDR3中读数据的突发长度
    .addr_wd_min      (28'b0        ),      //写DDR3的起始地址
    .addr_wd_max      (TIME_RECORD  ),      //写DDR的结束地址
    .wd_burst_len     (32           ),      //写到DDR3中数据的突发长度
    //用户接口            
    .wr_load          (wr_load      ),      //输入源更新信号
    .rd_load          (rd_load      ),      //输出源更新信号
    .ddr3_pingpang_en (1'b0         ),      //DDR3 乒乓操作
    .ddr3_read_valid  (1'b1         ),      //请求数据输入
    //DDR3 interface
    .mem_rst_n        (mem_rst_n    ),
    .mem_ck           (mem_ck       ),
    .mem_ck_n         (mem_ck_n     ),
    .mem_cke          (mem_cke      ),
    .mem_ras_n        (mem_ras_n    ),
    .mem_cas_n        (mem_cas_n    ),
    .mem_we_n         (mem_we_n     ),
    .mem_odt          (mem_odt      ),
    .mem_cs_n         (mem_cs_n     ),
    .mem_a            (mem_a        ),
    .mem_ba           (mem_ba       ),
    .mem_dqs          (mem_dqs      ),
    .mem_dqs_n        (mem_dqs_n    ),
    .mem_dq           (mem_dq       ),
    .mem_dm           (mem_dm       )
);

endmodule 