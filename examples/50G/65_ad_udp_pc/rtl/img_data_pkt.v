//****************************************Copyright (c)***********************************//
//原子哥在线教学平台：www.yuanzige.com
//技术支持：www.openedv.com
//淘宝店铺：http://openedv.taobao.com 
//关注微信公众平台微信号："正点原子"，免费获取ZYNQ & FPGA & STM32 & LINUX资料。
//版权所有，盗版必究。
//Copyright(C) 正点原子 2018-2028
//All rights reserved                                  
//----------------------------------------------------------------------------------------
// File name:           img_data_pkt
// Last modified Date:  2020/2/18 9:20:14
// Last Version:        V1.0
// Descriptions:        数据封装模块   
//----------------------------------------------------------------------------------------
// Created by:          正点原子
// Created date:        2020/2/18 9:20:14
// Version:             V1.0
// Descriptions:        The original version
//
//----------------------------------------------------------------------------------------
//****************************************************************************************//

module img_data_pkt(
    input                 rst_n          ,   //复位信号，低电平有效
    input                 clk            ,   //时钟
    input        [15 :0]  img_data       ,   //有效数据     
    input                 transfer_flag  ,   //开始传输标志,1:开始传输 0:停止传输
    //以太网相关信号 
    input                 eth_tx_clk     ,   //以太网发送时钟
    input                 udp_tx_req     ,   //udp发送数据请求信号
    input                 udp_tx_done    ,   //udp发送数据完成信号                               
    output  reg           udp_tx_start_en,   //udp开始发送信号
    output       [7 :0]   udp_tx_data    ,   //udp发送的数据
    output  reg  [15:0]   udp_tx_byte_num    //udp单包发送的有效字节数
    );       

//reg define
reg             tx_busy_flag    ;  //发送忙信号标志                 
//wire define                   
wire   [11:0]   fifo_rdusedw    ;  //当前FIFO缓存的个数

//*****************************************************
//**                    main code
//*****************************************************

//控制以太网发送的字节数
always @(posedge eth_tx_clk or negedge rst_n) begin
    if(!rst_n)
        udp_tx_byte_num <= 1'b0;
    else    
        udp_tx_byte_num <= 1200;
end

//控制以太网发送开始信号
always @(posedge eth_tx_clk or negedge rst_n) begin
    if(!rst_n) begin
        udp_tx_start_en <= 1'b0;
        tx_busy_flag <= 1'b0;
    end
    //上位机未发送"开始"命令时,以太网不发送数据
   else if(transfer_flag == 1'b0) begin
        udp_tx_start_en <= 1'b0;
        tx_busy_flag <= 1'b0;        
    end
    else begin
        udp_tx_start_en <= 1'b0;
        //当FIFO中的个数满足需要发送的字节数时
        if(tx_busy_flag == 1'b0 && fifo_rdusedw >= 1200) begin
            udp_tx_start_en <= 1'b1;                     //开始控制发送一包数据
            tx_busy_flag <= 1'b1;
        end
        else if(udp_tx_done) 
            tx_busy_flag <= 1'b0;
    end
end


async_fifo_2048x8b async_fifo_2048x8b_inst (
  .wr_clk            (clk)                     ,    // input
  .wr_rst            (~transfer_flag)          ,    // input
  .wr_en             (~full)                   ,    // input
  .wr_data           (img_data)                ,    // input [15:0]
  .wr_full           (full)                    ,    // output
 
  .almost_full       ()                        ,    // output
  .rd_clk            (eth_tx_clk)              ,    // input
  .rd_rst            (~transfer_flag)          ,    // input
  .rd_en             (udp_tx_req && ~empty)    ,    // input
  .rd_data           (udp_tx_data)             ,    // output [7:0]
  .rd_empty          (empty)                   ,    // output
  .rd_water_level    (fifo_rdusedw)            ,    // output [12:0]
  .almost_empty      ()                             // output
);

endmodule