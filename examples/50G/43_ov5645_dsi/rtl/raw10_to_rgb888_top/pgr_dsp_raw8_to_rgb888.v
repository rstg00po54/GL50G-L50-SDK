//=============================================================================
//
//  COPYRIGHT (c) 2019 PANGO MICROSYSTEMS, INC.
//  ALL RIGHTS RESERVED.
// 
//  THE SOURCE CODE CONTAINED HEREIN IS PROPRIETARY TO PANGO MICROSYSTEMS, INC.
//****************************************Copyright (c)***********************************//
//原子哥在线教学平台：www.yuanzige.com
//技术支持：http://www.openedv.com/forum.php
//淘宝店铺：https://zhengdianyuanzi.tmall.com
//关注微信公众平台微信号："正点原子"，免费获取ZYNQ & FPGA & STM32 & LINUX资料。
//版权所有，盗版必究。
//Copyright(C) 正点原子 2023-2033
//All rights reserved                                  
//----------------------------------------------------------------------------------------
// File name:           raw8_to_rgb888
// Created by:          正点原子
// Created date:        2023年10月30日17:52:55
// Version:             V1.0
// Descriptions:        raw8转rgb888模块
//
//----------------------------------------------------------------------------------------
//****************************************************************************************//

module raw8_to_rgb888(
    input                   clk         ,  
    input                   rst_n       ,  
    input       [7:0]   	in_data     , //输入数据
    input                   in_vld      , //输入数据有效使能	
    input       [10:0]      h_disp      , //摄像头输出水平分辨率
    input       [10:0]      v_disp      , //摄像头输出垂直分辨率 
    output  reg [23:0]      out_data    , //输出数据
    output  reg             out_vld       //输出数据有效使能
);

//reg define
reg [10:0]  cnt_h           ;
reg [10:0]  cnt_v           ;
reg         in_vld_r0       ;
reg         in_vld_r1       ;
reg         in_vld_r2       ;
reg         in_vld_r3       ;
reg         wr_en0          ;
reg [7:0]   wr_data0        ;
reg         wr_en1          ;
reg [7:0]   wr_data0_r0     ;
reg [7:0]   wr_data0_r1     ;
reg [7:0]   rd_data0_r0     ;
reg [7:0]   rd_data0_r1     ;
reg [7:0]   rd_data1_r0     ;
reg [7:0]   rd_data1_r1     ;
reg [7:0]   matrix_00       ;
reg [7:0]   matrix_01       ;
reg [7:0]   matrix_02       ;
reg [7:0]   matrix_10       ;
reg [7:0]   matrix_11       ;
reg [7:0]   matrix_12       ;
reg [7:0]   matrix_20       ;
reg [7:0]   matrix_21       ;
reg [7:0]   matrix_22       ;
reg [1:0]   index           ;
reg [1:0]   index_d0        ;
reg [7:0]   pixel_red       ;
reg [7:0]   pixel_green     ;
reg [7:0]   pixel_blue      ;
reg [10:0]   pixel_red_add       ;
reg [10:0]   pixel_green_add     ;
reg [10:0]   pixel_blue_add      ;

//wire define
wire [11:0] 	wr_water_level0;
wire [11:0] 	wr_water_level1;
wire            h_last;
wire            frame_end;
wire            rd_en0;
wire[7:0]   	rd_data0;
wire[7:0]   	wr_data1;
wire            rd_en1;
wire[7:0]   	rd_data1;

//*****************************************************
//**                    main code
//*****************************************************	

assign h_last = wr_en0 && cnt_h == h_disp - 1'b1;
assign frame_end = h_last && cnt_v == v_disp - 1'b1;
assign wr_data1 = rd_data0;
assign rd_en0 = (wr_water_level0 == (h_disp - 1'b1)) && wr_en0;
assign rd_en1 = (wr_water_level1 == (h_disp - 1'b1)) && wr_en1;

//对输入的信号寄存一拍
always @(posedge clk or negedge rst_n) begin
    if(!rst_n)begin
        wr_en0 <= 1'b0;
		wr_data0 <= 8'd0;
	end	
    else begin
        wr_en0 <= in_vld;
        wr_data0 <= in_data;		
	end	
end

always @(posedge clk or negedge rst_n) begin
    if(!rst_n)
        wr_en1 <= 1'b0;
    else
        wr_en1 <= rd_en0;
end

always @(posedge clk or negedge rst_n) begin
    if(!rst_n)
        index_d0 <= 1'b0;
    else
        index_d0 <= index;
end

//对输入的使能进行列计数
always @(posedge clk or negedge rst_n) begin
    if(!rst_n)
        cnt_h <= 11'd0;
    else if(wr_en0) begin
        if(cnt_h == h_disp - 1'b1)
            cnt_h <= 11'd0;
        else
            cnt_h <= cnt_h + 11'd1;
    end
end

//对输入的使能进行行计数
always @(posedge clk or negedge rst_n) begin
    if(!rst_n)
        cnt_v <= 11'd0;
    else if(h_last) begin
        if(frame_end)
            cnt_v <= 11'd0;
        else
            cnt_v <= cnt_v + 11'd1;
    end
end


//生成3x3的矩阵matrix
// matrix_00 matrix_01 matrix_02
// matrix_10 matrix_11 matrix_12
// matrix_20 matrix_21 matrix_22
always @(posedge clk or negedge rst_n) begin
    if(!rst_n) begin
        wr_data0_r0 <= 8'd0;
        wr_data0_r1 <= 8'd0;
    end
    else begin
        wr_data0_r0 <= wr_data0;
        wr_data0_r1 <= wr_data0_r0;
    end
end

always @(posedge clk or negedge rst_n) begin
    if(!rst_n) begin
        rd_data0_r0 <= 8'd0;
        rd_data0_r1 <= 8'd0;
    end
    else begin
        rd_data0_r0 <= rd_data0;
        rd_data0_r1 <= rd_data0_r0;
    end
end

always @(posedge clk or negedge rst_n) begin
    if(!rst_n) begin
        rd_data1_r0 <= 8'd0;
        rd_data1_r1 <= 8'd0;
    end
    else begin
        rd_data1_r0 <= rd_data1;
        rd_data1_r1 <= rd_data1_r0;
    end
end

always @(posedge clk or negedge rst_n) begin
    if(!rst_n) begin
        {matrix_00,matrix_01,matrix_02} <= 24'd0;
        {matrix_10,matrix_11,matrix_12} <= 24'd0;
        {matrix_20,matrix_21,matrix_22} <= 24'd0;
    end
    else begin
        if(cnt_v == 11'd0) begin
            if(wr_en0 && cnt_h == 11'd0) begin
                {matrix_00,matrix_01,matrix_02} <= {3{wr_data0}};
                {matrix_10,matrix_11,matrix_12} <= {3{wr_data0}};
                {matrix_20,matrix_21,matrix_22} <= {3{wr_data0}};
            end
            else if(wr_en0 && cnt_h == 11'd1) begin
                {matrix_00,matrix_01,matrix_02} <= {wr_data0,wr_data0_r0,wr_data0};
                {matrix_10,matrix_11,matrix_12} <= {wr_data0,wr_data0_r0,wr_data0};
                {matrix_20,matrix_21,matrix_22} <= {wr_data0,wr_data0_r0,wr_data0};
            end
            else if(wr_en0) begin
                {matrix_00,matrix_01,matrix_02} <= {wr_data0_r1,wr_data0_r0,wr_data0};
                {matrix_10,matrix_11,matrix_12} <= {wr_data0_r1,wr_data0_r0,wr_data0};
                {matrix_20,matrix_21,matrix_22} <= {wr_data0_r1,wr_data0_r0,wr_data0};
            end
			else;
        end
        else if(cnt_v == 11'd1) begin
            if(wr_en0 && cnt_h == 11'd0) begin
                {matrix_00,matrix_01,matrix_02} <= {wr_data0,wr_data0,wr_data0};
                {matrix_10,matrix_11,matrix_12} <= {rd_data0,rd_data0,rd_data0};
                {matrix_20,matrix_21,matrix_22} <= {wr_data0,wr_data0,wr_data0};
            end
            else if(wr_en0 && cnt_h == 11'd1) begin
                {matrix_00,matrix_01,matrix_02} <= {wr_data0,wr_data0_r0,wr_data0};
                {matrix_10,matrix_11,matrix_12} <= {rd_data0,rd_data0_r0,rd_data0};
                {matrix_20,matrix_21,matrix_22} <= {wr_data0,wr_data0_r0,wr_data0};
            end
            else if(wr_en0) begin
                {matrix_00,matrix_01,matrix_02} <= {wr_data0_r1,wr_data0_r0,wr_data0};
                {matrix_10,matrix_11,matrix_12} <= {rd_data0_r1,rd_data0_r0,rd_data0};
                {matrix_20,matrix_21,matrix_22} <= {wr_data0_r1,wr_data0_r0,wr_data0};
            end
			else;
        end
        else begin
            if(wr_en0 && cnt_h == 11'd0) begin
                {matrix_00,matrix_01,matrix_02} <= {rd_data1,rd_data1,rd_data1};
                {matrix_10,matrix_11,matrix_12} <= {rd_data0,rd_data0,rd_data0};
                {matrix_20,matrix_21,matrix_22} <= {wr_data0,wr_data0,wr_data0};
            end
            else if(wr_en0 && cnt_h == 11'd1) begin
                {matrix_00,matrix_01,matrix_02} <= {rd_data1,rd_data1_r0,rd_data1};
                {matrix_10,matrix_11,matrix_12} <= {rd_data0,rd_data0_r0,rd_data0};
                {matrix_20,matrix_21,matrix_22} <= {wr_data0,wr_data0_r0,wr_data0};
            end
            else if(wr_en0) begin
                {matrix_00,matrix_01,matrix_02} <= {rd_data1_r1,rd_data1_r0,rd_data1};
                {matrix_10,matrix_11,matrix_12} <= {rd_data0_r1,rd_data0_r0,rd_data0};
                {matrix_20,matrix_21,matrix_22} <= {wr_data0_r1,wr_data0_r0,wr_data0};
            end
			else;
        end
    end
end
//////////////////////////////////////////////////////////////////////////////////////

// 摄像头输出的拜尔阵列
// r g r g 
// g b g b 
// r g r g 
// g b g b 
always @(posedge clk or negedge rst_n) begin
    if(!rst_n)
        index <= 0;
    else
        index <= {cnt_v[0],cnt_h[0]};
end

//进行双线性插值
always @(posedge clk or negedge rst_n) begin
    if(!rst_n) begin
        pixel_red_add   <= 0;
        pixel_green_add <= 0;
        pixel_blue_add  <= 0;
    end
    else begin
        case(index)
            2'b00: begin
                pixel_red_add   <= matrix_11;
                pixel_green_add <= matrix_01+matrix_10+matrix_12+matrix_21;
                pixel_blue_add  <= matrix_00+matrix_02+matrix_20+matrix_22;
            end
            2'b01: begin
                pixel_red_add   <= matrix_10+matrix_12;
                pixel_green_add <= matrix_00+matrix_02+matrix_11+matrix_11+matrix_11+matrix_11+matrix_20+matrix_22;
                pixel_blue_add  <= matrix_01+matrix_21;
            end
            2'b10: begin
                pixel_red_add   <= matrix_01+matrix_21;
                pixel_green_add <= matrix_00+matrix_02+matrix_11+matrix_11+matrix_11+matrix_11+matrix_20+matrix_22;
                pixel_blue_add  <= matrix_10+matrix_12;
            end
            2'b11: begin
                pixel_red_add   <= matrix_00+matrix_02+matrix_20+matrix_22;
                pixel_green_add <= matrix_01+matrix_10+matrix_12+matrix_21;
                pixel_blue_add  <= matrix_11;
            end
        endcase
    end
end

//进行双线性插值
always @(posedge clk or negedge rst_n) begin
    if(!rst_n) begin
        pixel_red   <= 0;
        pixel_green <= 0;
        pixel_blue  <= 0;
    end
    else begin
        case(index_d0)
            2'b00: begin
                pixel_red   <= pixel_red_add[7:0];
                pixel_green <= pixel_green_add[9:2];
                pixel_blue  <= pixel_blue_add[9:2];
            end
            2'b01: begin
                pixel_red   <= pixel_red_add[8:1];
                pixel_green <= pixel_green_add[10:3];
                pixel_blue  <= pixel_blue_add[8:1];
            end
            2'b10: begin
                pixel_red   <= pixel_red_add[8:1];
                pixel_green <= pixel_green_add[10:3];
                pixel_blue  <= pixel_blue_add[8:1];
            end
            2'b11: begin
                pixel_red   <= pixel_red_add[9:2];
                pixel_green <= pixel_green_add[9:2];
                pixel_blue  <= pixel_blue_add[7:0];
            end
        endcase
    end
end


// output
always @(posedge clk or negedge rst_n) begin
    if(!rst_n)
        out_data <= 0;
    else
        out_data <= {pixel_red,pixel_green,pixel_blue};
end

//前面处理数据总共消耗了5个周期，这里打5拍
always @(posedge clk or negedge rst_n) begin
    if(!rst_n) begin
        in_vld_r0 <= 0;
        in_vld_r1 <= 0;
        in_vld_r2 <= 0;
        out_vld   <= 0;
    end
    else begin
        in_vld_r0 <= in_vld;
        in_vld_r1 <= in_vld_r0;
        in_vld_r2 <= in_vld_r1;
        in_vld_r3 <= in_vld_r2;        
        out_vld   <= in_vld_r3;
    end
end

fifo_shift          u_fifo_shift0   (
    .clk            (clk            ),
    .rst            (~rst_n         ),
    .wr_en          (wr_en0         ),
    .wr_data        (wr_data0       ),
    .wr_full        (               ),
    .almost_full    (               ), 
	.wr_water_level (wr_water_level0),
    .rd_en          (rd_en0         ),
    .rd_data        (rd_data0       ),
    .rd_empty       (               ),
    .almost_empty   (               )
);

fifo_shift          u_fifo_shift1   (
    .clk            (clk            ),
    .rst            (~rst_n         ),
    .wr_en          (wr_en1         ),
    .wr_data        (wr_data1       ),
    .wr_full        (               ),
    .almost_full    (               ), 
	.wr_water_level (wr_water_level1),
    .rd_en          (rd_en1         ),
    .rd_data        (rd_data1       ),
    .rd_empty       (               ),
    .almost_empty   (               )
);

endmodule

