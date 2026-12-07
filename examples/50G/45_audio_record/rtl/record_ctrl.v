//****************************************Copyright (c)***********************************//
//原子哥在线教学平台：www.yuanzige.com
//技术支持：www.openedv.com
//淘宝店铺：http://openedv.taobao.com
//关注微信公众平台微信号："正点原子"，免费获取ZYNQ & FPGA & STM32 & LINUX资料。
//版权所有，盗版必究。
//Copyright(C) 正点原子 2018-2028
//All rights reserved
//----------------------------------------------------------------------------------------
// File name:           record_ctrl
// Last modified Date:  2020/05/28 20:28:08
// Last Version:        V1.0
// Descriptions:        录音播放控制
//                      
//----------------------------------------------------------------------------------------
// Created by:          正点原子
// Created date:        2020/05/28 20:28:08
// Version:             V1.0
// Descriptions:        The original version
//
//----------------------------------------------------------------------------------------
//****************************************************************************************//

module record_ctrl(
    input                   clk            ,// 时钟信号
    input                   rst_n          ,// 复位信号
    //按键
    input                   record_key     ,// 录音按键
    input                   play_key       ,// 播放按键    
    //音频用户接口
    input                   rx_done        ,// 音频数据接收完成
    input          [15:0]   adc_data       ,// FPGA接收的音频数据
    input                   tx_done        ,// 音频数据发送完成
    output   reg   [15:0]   dac_data       ,// FPGA发送的音频数据
    //DDR控制器用户接口
    input                   init_calib_complete,// DDR 初始化完成信号
    input          [15:0]   rd_data        ,// DDR FIFO读出的数据
    output   reg            wr_en          ,// DDR FIFO接口写入数据使能
    output   reg   [15:0]   wr_data        ,// DDR FIFO接口写入数据    
    output   reg            rd_en          ,// DDR FIFO接口读出数据使能
    output                  wr_load        ,// 写地址寄存 & FIFO清空
    output                  rd_load         // 读地址寄存 & FIFO清空
);

//parameter define
parameter TIME_RECORD = 24'd5760000;// 录音时长参数（48K*2*录音时间s）

//reg define
reg  [23:0]    wr_cnt            ;  // 控制写使能与数据计数器
reg  [23:0]    rd_cnt            ;  // 控制读使能与数据计数器
reg            play_key_dy0      ;  // 采play_key的下降沿打拍0
reg            play_key_dy1      ;  // 采play_key的下降沿打拍1
reg            rx_done_dy0       ;  // 采rx_done的下降沿打拍0
reg            rx_done_dy1       ;  // 采rx_done的下降沿打拍1
reg            tx_done_dy0       ;  // 采tx_done的下降沿打拍0
reg            tx_done_dy1       ;  // 采tx_done的下降沿打拍1
reg            record_key_dy0    ;  // 采record_key的下降沿打拍0
reg            record_key_dy1    ;  // 采record_key的下降沿打拍1
reg            init_calib_complete_d0;  // DDR初始化完成信号打拍采样
reg            init_calib_complete_d1;  // DDR初始化完成信号打拍采样
reg            play_ctrl         ;  // 回放录音控制
reg  [23:0]    time_cnt          ;  // 录音长度计时

//wire define
wire           pos_rx_done       ;  // rx_done的上升沿
wire           pos_tx_done       ;  // tx_done的上升沿

//*****************************************************
//**                    main code
//*****************************************************

assign  rd_load = (~play_key_dy0) & play_key_dy1;    // 采play_key下降沿
assign  pos_rx_done  = rx_done_dy0 & (~rx_done_dy1); // 采rx_done上升沿
assign  pos_tx_done  = tx_done_dy0 & (~tx_done_dy1); // 采tx_done上升沿
assign  wr_load = record_key_dy0 & (~record_key_dy1);// 采record_key上升沿

//寄存DDR初始化完成信号
always @(posedge clk or negedge rst_n) begin
    if(!rst_n) begin
        init_calib_complete_d0 <= 1'b0;
        init_calib_complete_d1 <= 1'b0;
    end
    else begin
        init_calib_complete_d0 <= init_calib_complete;
        init_calib_complete_d1 <= init_calib_complete_d0;
    end 
end

//对rx_done和tx_done信号打拍，用于采沿
always @(posedge clk or negedge rst_n) begin
    if(!rst_n) begin
        rx_done_dy0 <= 1'b0;
        rx_done_dy1 <= 1'b0;
        tx_done_dy0 <= 1'b0;
        tx_done_dy1 <= 1'b0;
    end
    else begin
        rx_done_dy0 <= rx_done;
        rx_done_dy1 <= rx_done_dy0 ;
        tx_done_dy0 <= tx_done;
        tx_done_dy1 <= tx_done_dy0 ;
    end
end

//对record_key和play_key信号打拍，用于采沿
always @(posedge clk or negedge rst_n) begin
    if(!rst_n) begin
        record_key_dy0 <= 1'b0;
        record_key_dy1 <= 1'b0;
        play_key_dy0   <= 1'd0;
        play_key_dy1   <= 1'd0;
    end
    else begin
        record_key_dy0 <= record_key    ;
        record_key_dy1 <= record_key_dy0;
        play_key_dy0   <= play_key      ;
        play_key_dy1   <= play_key_dy0  ;
    end
end

//回放录音控制
always @(posedge clk or negedge rst_n) begin
    if(!rst_n) begin
        play_ctrl <= 1'b0;
    end
    else if(rd_load == 1'b1)
        play_ctrl <= 1'b1;
    else if(record_key == 1'b0)
        play_ctrl <= 1'b0;
    else if(rd_cnt == time_cnt)
        play_ctrl <= 1'b0;
end

//DDR fifo接口写入音频数据
always @(posedge clk or negedge rst_n) begin
    if(!rst_n) begin
        wr_en   <=  1'b0;
        wr_cnt  <= 24'd0;
        wr_data <= 16'd0;
        time_cnt<= 24'd0;
    end
    else if(init_calib_complete_d1 && record_key == 1'b0) begin
        if(pos_rx_done && wr_cnt < TIME_RECORD) begin
            wr_en    <= 1'b1;
            wr_cnt   <= wr_cnt + 1'b1 ;
            wr_data  <= adc_data[15:0];
            time_cnt <= wr_cnt;
        end 
        else
            wr_en <= 1'b0;
    end
    else begin
        wr_en  <= 1'b0;
        wr_cnt <= 24'd0;
    end
end

//DDR fifo接口读取音频数据
always @(posedge clk or negedge rst_n) begin
    if(!rst_n) begin
        rd_en    <=  1'b0;
        rd_cnt   <= 24'd0;
    end
    else if(play_ctrl == 1'b1) begin
        if(pos_tx_done && rd_cnt <= time_cnt) begin
            rd_en  <= 1'b1;
            rd_cnt <= rd_cnt + 1'b1  ;
        end
        else
            rd_en <= 1'b0;
    end
    else begin
        rd_en  <=  1'b0;
        rd_cnt <= 24'd0;
    end
end

//将读到的音频数据赋值给dac_data
always @(posedge clk or negedge rst_n) begin
    if(!rst_n) begin
        dac_data <= 16'd0;
    end
    else if(rd_en == 1'b1)
        dac_data[15:0] <= rd_data;
    else if(play_ctrl == 1'b0)
        dac_data <= 16'd0;
end

endmodule