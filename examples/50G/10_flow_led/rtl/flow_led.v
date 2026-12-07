//****************************************Copyright (c)***********************************//
//原子哥在线教学平台：www.yuanzige.com
//技术支持：http://www.openedv.com/forum.php
//淘宝店铺：https://zhengdianyuanzi.tmall.com
//关注微信公众平台微信号："正点原子"，免费获取ZYNQ & FPGA & STM32 & LINUX资料。
//版权所有，盗版必究。
//Copyright(C) 正点原子 2023-2033
//All rights reserved                                  
//----------------------------------------------------------------------------------------
// File name:           flow_led
// Created by:          正点原子
// Created date:        2023年2月22日14:17:02
// Version:             V1.0
// Descriptions:        流水灯实验
//
//----------------------------------------------------------------------------------------
//****************************************************************************************//

module flow_led(
    input               sys_clk,
    input               sys_rst_n,
    output reg [3:0]    led
);  
//parameter define
parameter               CNT_500MS = 25'd25_000_000; //50Mhz 0.5s

//reg define
reg [24:0]              cnt_500ms; //计数器

//wire define
wire                    add_cnt_500ms; //计数器加1
wire                    end_cnt_500ms; //计数器结束

assign  add_cnt_500ms = 1;
assign  end_cnt_500ms = add_cnt_500ms && (cnt_500ms == CNT_500MS);

/* ================================================  *\
                    main code
\* ================================================  */

//0.5秒计数器
always @(posedge sys_clk or negedge sys_rst_n)begin
    if(!sys_rst_n)
        cnt_500ms <= 25'd0;
    else if(end_cnt_500ms) 
        cnt_500ms <= 25'd0;
    else if(add_cnt_500ms)
        cnt_500ms <= cnt_500ms + 1;
    else
        cnt_500ms <= cnt_500ms;
end

//led循环左移
always  @(posedge sys_clk or negedge sys_rst_n)begin 
    if(!sys_rst_n) 
        led <= 4'b0001; 
    else if(end_cnt_500ms)
        led <= {led[2:0],led[3]}; //循环左移
    else
        led <= led; 
end
endmodule
