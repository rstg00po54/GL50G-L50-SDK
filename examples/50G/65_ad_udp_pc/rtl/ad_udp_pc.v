//****************************************Copyright (c)***********************************//
//原子哥在线教学平台：www.yuanzige.com
//技术支持：www.openedv.com
//淘宝店铺：http://openedv.taobao.com 
//关注微信公众平台微信号："正点原子"，免费获取ZYNQ & FPGA & STM32 & LINUX资料。
//版权所有，盗版必究。
//Copyright(C) 正点原子 2018-2028
//All rights reserved                                  
//----------------------------------------------------------------------------------------
// File name:           ov5640_udp_pc
// Last modified Date:  2020/2/18 9:20:14
// Last Version:        V1.0
// Descriptions:        以太网传输AD波形顶层模块
//----------------------------------------------------------------------------------------
// Created by:          正点原子
// Created date:        2020/2/18 9:20:14
// Version:             V1.0
// Descriptions:        The original version
//
//----------------------------------------------------------------------------------------
//****************************************************************************************//

module ad_udp_pc(
    input              sys_clk     ,   //系统时钟  
    input              sys_rst_n   ,   //系统复位信号，低电平有效 
    //以太网接口
    input              eth_rxc     ,   //RGMII接收数据时钟
    input              eth_rx_ctl  ,   //RGMII输入数据有效信号
    input       [3:0]  eth_rxd     ,   //RGMII输入数据
    output             eth_txc     ,   //RGMII发送数据时钟    
    output             eth_tx_ctl  ,   //RGMII输出数据有效信号
    output      [3:0]  eth_txd     ,   //RGMII输出数据              
    //第一路ADC
    input       [9:0]  ad_data_1   /* synthesis PAP_MARK_DEBUG="true" */,  //第一路ADC数据
    input              ad_otr_1    /* synthesis PAP_MARK_DEBUG="true" */,  //第一路ADC输入电压超过量程标志
    output             ad_clk_1    ,  //第一路ADC驱动时钟
    output             ad_oe_1     ,  //第一路ADC输出使能
    //第二路ADC
    input       [9:0]  ad_data_2   /* synthesis PAP_MARK_DEBUG="true" */,  //第二路ADC数据
    input              ad_otr_2    /* synthesis PAP_MARK_DEBUG="true" */,  //第二路ADC输入电压超过量程标志
    output             ad_clk_2    ,  //第二路ADC驱动时钟
    output             ad_oe_2       //第二路ADC输出使能     
);

//parameter define
//开发板MAC地址 00-11-22-33-44-55
parameter  BOARD_MAC = 48'h00_11_22_33_44_55;     
//开发板IP地址 192.168.1.10
parameter  BOARD_IP  = {8'd192,8'd168,8'd1,8'd10};  
//目的MAC地址 ff_ff_ff_ff_ff_ff
parameter  DES_MAC   = 48'hff_ff_ff_ff_ff_ff;    
//目的IP地址 192.168.1.102     
parameter  DES_IP    = {8'd192,8'd168,8'd1,8'd102};

//wire define
wire            clk_50m         ;   //50Mhz时钟
wire            clk_50m_deg250  /* synthesis PAP_MARK_DEBUG="<0/c0/0>" */;//50Mhz时钟相位偏移250度
wire            eth_tx_clk      ;   //以太网发送时钟
wire            locked          ; 
wire            rst_n           ; 
wire            i2c_dri_clk     ;   //I2C操作时钟
wire            i2c_done        ;   //I2C读写完成信号
wire   [7:0]    i2c_data_r      ;   //I2C读到的数据
wire            i2c_exec        ;   //I2C触发信号
wire   [23:0]   i2c_data        ;   //I2C写地址+数据
wire            i2c_rh_wl       ;   //I2C读写控制信号
wire            cam_init_done   ;   //摄像头出初始化完成信号 
wire            transfer_flag   ;   //图像开始传输标志,0:开始传输 1:停止传输
wire            eth_rx_clk      ;   //以太网接收时钟
wire            udp_tx_start_en ;   //以太网开始发送信号
wire   [15:0]   udp_tx_byte_num ;   //以太网发送的有效字节数
wire   [7:0]    udp_tx_data     ;   //以太网发送的数据    
wire            udp_rec_pkt_done;   //以太网单包数据接收完成信号
wire            udp_rec_en      ;   //以太网接收使能信号
wire   [7:0]    udp_rec_data    ;   //以太网接收到的数据
wire   [15:0]   udp_rec_byte_num;   //以太网接收到的字节个数
wire            udp_tx_req      ;   //以太网发送请求数据信号
wire            udp_tx_done     ;   //以太网发送完成信号
wire   [15:0]   ad_out          ; 
wire   [1:0]    ctrl            ; 
  
//*****************************************************
//**                    main code
//*****************************************************

assign  rst_n = sys_rst_n & locked;
assign  ad_oe_1 =  1'b0;
assign  ad_oe_2 =  1'b0;
assign  ad_clk_1 = clk_50m;
assign  ad_clk_2 = clk_50m;

//例化时钟IP核
clk_wiz_0 u_clk_wiz_0 (
  .clkout0     (clk_50m       ),    // output
  .clkout1     (clk_50m_deg250),    // output 相位偏移250度
  .pll_lock    (locked        ),    // output
  .clkin1      (sys_clk       ),    // input
  .pll_rst     (~sys_rst_n    )     // input
);	

//AD数据十位转十六位
ad_10bit_to_16bit ad_10bit_to_16bit(
   .clk       (clk_50m_deg250),
   .rst_n     (rst_n         ),
   .sel       (ctrl          ),
   .ad_in1    (ad_data_1     ),
   .ad_in2    (ad_data_2     ),
   .ad_out_0  (ad_out        )   
   );

//开始传输控制模块   
start_transfer_ctrl u_start_transfer_ctrl(
    .clk                (eth_rx_clk      ),
    .rst_n              (rst_n           ),
    .udp_rec_pkt_done   (udp_rec_pkt_done),
    .udp_rec_en         (udp_rec_en      ),
    .udp_rec_data       (udp_rec_data    ),
    .udp_rec_byte_num   (udp_rec_byte_num),
    .ctrl               (ctrl            ),
    .transfer_flag      (transfer_flag   ) //图像开始传输标志,1:开始传输 0:停止传输
    );       
     
//图像封装模块     
img_data_pkt u_img_data_pkt(    
    .rst_n              (rst_n          ),               
    .clk                (clk_50m_deg250 ),
    .img_data           (ad_out         ),
    .transfer_flag      (transfer_flag  ),            
    .eth_tx_clk         (eth_tx_clk     ),
    .udp_tx_req         (udp_tx_req     ),
    .udp_tx_done        (udp_tx_done    ),
    .udp_tx_start_en    (udp_tx_start_en),
    .udp_tx_data        (udp_tx_data    ),
    .udp_tx_byte_num    (udp_tx_byte_num)
    );  

//以太网顶层模块    
eth_top  #(
    .BOARD_MAC     (BOARD_MAC), //参数例化
    .BOARD_IP      (BOARD_IP ),          
    .DES_MAC       (DES_MAC  ),          
    .DES_IP        (DES_IP   )          
    )          
    u_eth_top(          
    .sys_rst_n       (rst_n     ), //系统复位信号，低电平有效            
    //以太网RGMII接口             
    .eth_rxc         (eth_rxc   ), //RGMII接收数据时钟
    .eth_rx_ctl      (eth_rx_ctl), //RGMII输入数据有效信号
    .eth_rxd         (eth_rxd   ), //RGMII输入数据
    .eth_txc         (eth_txc   ), //RGMII发送数据时钟    
    .eth_tx_ctl      (eth_tx_ctl), //RGMII输出数据有效信号
    .eth_txd         (eth_txd   ), //RGMII输出数据           

    .gmii_rx_clk     (eth_rx_clk      ),
    .gmii_tx_clk     (eth_tx_clk      ),       
    .udp_tx_start_en (udp_tx_start_en ),
    .tx_data         (udp_tx_data     ),
    .tx_byte_num     (udp_tx_byte_num ),
    .udp_tx_done     (udp_tx_done     ),
    .tx_req          (udp_tx_req      ),
    .rec_pkt_done    (udp_rec_pkt_done),
    .rec_en          (udp_rec_en      ),
    .rec_data        (udp_rec_data    ),
    .rec_byte_num    (udp_rec_byte_num)
    );

endmodule