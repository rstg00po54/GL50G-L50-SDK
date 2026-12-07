//****************************************Copyright (c)***********************************//
//原子哥在线教学平台：www.yuanzige.com
//技术支持：http://www.openedv.com/forum.php
//淘宝店铺：https://zhengdianyuanzi.tmall.com
//关注微信公众平台微信号："正点原子"，免费获取ZYNQ & FPGA & STM32 & LINUX资料。
//版权所有，盗版必究。
//Copyright(C) 正点原子 2022-2032
//All rights reserved                                  
//----------------------------------------------------------------------------------------
// File name:           mipi_display
// Created by:          正点原子
// Created date:        2023年9月23日15:38:10
// Version:             V1.0
// Descriptions:        MIPI屏显示模块
//
//----------------------------------------------------------------------------------------
//****************************************************************************************//

`include "./../param_define.h" 

module mipi_display(
    input             pixel_clk        , //时钟
    input             rst_n            , //复位信号
                                       
    input      [10:0] pixel_ypos       , //像素点纵坐标
    input             rgb_data_req     , //RGB数据请求信号
    input      [23:0] rgb_data         , //输入数据
                                    
    output            display_data_req , //输出请求信号
    output     [23:0] display_data       //输出数据
    );    

//parameter define            
parameter  V_CMOS_DISP = 1600;  //垂直方向CMOS分辨率
parameter  V_ACTIVE    = 1920;  //MIPI屏垂直方向分辨率
localparam BLACK  = 24'h0;      //黑色

//reg define   
reg             data_val            ; //数据有效信号

//wire define
wire    [10:0]  display_border_pos_t; //上端边界的纵坐标
wire    [10:0]  display_border_pos_b; //下端边界的纵坐标

//*****************************************************
//**                    main code
//*****************************************************

//上端边界的纵坐标计算
assign display_border_pos_t  = (V_ACTIVE - V_CMOS_DISP)/2;

//下端边界的纵坐标计算
assign display_border_pos_b = V_CMOS_DISP + (V_ACTIVE - V_CMOS_DISP)/2;

`ifdef MIPI_DSI_720P
    //720P分辨率,不需要填充黑边
    assign display_data_req = rgb_data_req;
    assign display_data = rgb_data;
`else
    //1080P分辨率,上下部分填充黑边
    assign display_data_req = (pixel_ypos > display_border_pos_t &&
                              pixel_ypos <= display_border_pos_b) ? rgb_data_req : 1'b0;
    assign display_data = data_val ? rgb_data : BLACK;
`endif

//有效数据滞后于请求信号一个时钟周期,所以数据有效信号在此延时一拍
always @(posedge pixel_clk or negedge rst_n) begin
    if(!rst_n)
        data_val <= 1'b0;
    else
        data_val <= display_data_req;
end

endmodule
