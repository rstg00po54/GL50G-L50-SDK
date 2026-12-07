//****************************************Copyright (c)***********************************//
//原子哥在线教学平台：www.yuanzige.com
//技术支持：http://www.openedv.com/forum.php
//淘宝店铺：https://zhengdianyuanzi.tmall.com
//关注微信公众平台微信号："正点原子"，免费获取ZYNQ & FPGA & STM32 & LINUX资料。
//版权所有，盗版必究。
//Copyright(C) 正点原子 2023-2033
//All rights reserved                                  
//----------------------------------------------------------------------------------------
// File name:           raw10_to_raw8
// Created by:          正点原子
// Created date:        2023年10月30日17:52:55
// Version:             V1.0
// Descriptions:        raw10转raw8模块
//
//----------------------------------------------------------------------------------------
//****************************************************************************************//

module raw10_to_raw8 #    (
    parameter MIPI_LANE  = 4
)(
    input                               clk         ,
    input                               rst_n       ,
    input       [MIPI_LANE*8    -1:0]   in_data     ,
    input                               in_vld      ,
    output  reg [MIPI_LANE*8    -1:0]   out_data    ,
    output  reg                         out_vld    
);

//reg define
reg [2:0]   cnt_in_vld;
reg [MIPI_LANE*8    -1:0]   in_data_r;

//*****************************************************
//**                    main code
//*****************************************************	

//对输入信号进行计数，当计满5个时钟周期后清零
always @(posedge clk or negedge rst_n) begin
    if(!rst_n)
        cnt_in_vld <= 0;
    else if(in_vld) begin
        if(cnt_in_vld == 4)
            cnt_in_vld <= 0;
        else
            cnt_in_vld <= cnt_in_vld + 1;
    end
    else 
         cnt_in_vld <= 0;
end

always @(posedge clk or negedge rst_n) begin
    if(!rst_n)
        in_data_r <= 0;
    else
        in_data_r <= in_data;
end

//csi raw10数据传输结构
// raw1[9:2]->raw2[9:2]->raw3[9:2]->raw4[9:2]
//->{raw4[1:0],raw3[1:0],raw2[1:0],raw1[1:0]}
//->raw5[9:2]->raw6[9:2]->raw7[9:2]->raw8[9:2]
//->{raw8[1:0],raw7[1:0],raw6[1:0],raw5[1:0]}
//输入数据传输结构
// {raw2[9:2],raw1[9:2]}->{raw4[9:2],raw3[9:2]}
//->{raw5[9:2],raw4[1:0],raw3[1:0],raw2[1:0],raw1[1:0]}
//->{raw7[9:2],raw6[9:2]}->{raw8[1:0],raw7[1:0],raw6[1:0],raw5[1:0],raw8[9:2]}
always @(posedge clk or negedge rst_n) begin
    if(!rst_n)
        out_data <= 8'd0;
    else if(in_vld) 
		if(cnt_in_vld == 0 || cnt_in_vld == 1)
			out_data <= in_data;
		else if(cnt_in_vld == 3)
			out_data <= {in_data[7:0],in_data_r[15:8]};
		else if(cnt_in_vld == 4)
			out_data <= {in_data[7:0],in_data_r[15:8]};
		else;
	else
		out_data <= 8'd0;		
end

//产生输出使能信号
always @(posedge clk or negedge rst_n) begin
    if(!rst_n)
        out_vld <= 0;
    else if(in_vld)
		if(cnt_in_vld == 2)
			out_vld <= 1'b0;
		else
			out_vld <= 1'b1;
	else
		out_vld <= 1'b0;	
end

endmodule

