//****************************************Copyright (c)***********************************//
//原子哥在线教学平台：www.yuanzige.com
//技术支持：http://www.openedv.com/forum.php
//淘宝店铺：https://zhengdianyuanzi.tmall.com
//关注微信公众平台微信号："正点原子"，免费获取ZYNQ & FPGA & STM32 & LINUX资料。
//版权所有，盗版必究。
//Copyright(C) 正点原子 2023-2033
//All rights reserved                                  
//----------------------------------------------------------------------------------------
// File name:           ov5645_hdmi
// Created by:          正点原子
// Created date:        2023年10月30日17:52:55
// Version:             V1.0
// Descriptions:        OV5645摄像头HDMI显示实验
//
//----------------------------------------------------------------------------------------
//****************************************************************************************//
`include "./param_define.h" 

module ov5645_dsi # (          
    parameter MIPI_LANE       = 2             
)(
    input                       sys_clk,
    input                       sys_rst_n,
 
    //摄像头接口                     
    output                      camera_rst,  // if this signal is high, the camera reset is low
    output                      camera_pwdn, // if this signal is high, the camera power down is low
    output                      camera_scl,  // external pull-up
    inout                       camera_sda,  // external pull-up

    inout   [MIPI_LANE  -1:0]   rx_data_p,
    inout   [MIPI_LANE  -1:0]   rx_data_n,
    inout                       rx_clk_p,             
    inout                       rx_clk_n,

    //DDR3接口
    output                      mem_rst_n,                       
    output                      mem_ck,
    output                      mem_ck_n,
    output                      mem_cke,
    output                      mem_ras_n,
    output                      mem_cas_n,
    output                      mem_we_n, 
    output                      mem_odt,
    output                      mem_cs_n,
    output  [13:0]              mem_a,
    output  [2:0]               mem_ba, 
    inout   [1:0]               mem_dqs,
    inout   [1:0]               mem_dqs_n,
    inout   [15:0]              mem_dq ,
    output  [1:0]               mem_dm,

    //MIPI DSI显示接口
    output                      mipi_dsi_rst_n   ,  //MIPI DSI复位信号
    output                      mipi_dsi_bl      ,  //MIPI DSI背光亮度控制信号
    inout   [3:0]               mipi_dsi_data_p  ,  //四对差分数据线P
    inout   [3:0]               mipi_dsi_data_n  ,  //四对差分数据线N
    inout                       mipi_dsi_clk_p   ,  //一对差分时钟线P
    inout                       mipi_dsi_clk_n      //一对差分时钟线N     
    
);
//parameter define
parameter MIPI_LP_EXT   = "FALSE"; // TRUE -> use external lp signals  //PGL22 TRUE other FALSE
parameter MIPI_HS_ONLY  = "FALSE"; // TRUE -> internal terminal resister always on
parameter MIPI_CLK_DLY  = 8'h20;   // change this value may cause CSI module unstable

//wire define
wire        	clk_150m        ; 
wire        	clk_50m         ;  
wire       		clk_locked      ;
wire        	cmos_frame_vsync;  //帧有效信号
wire        	cmos_frame_valid;  //数据有效使能信号
wire [23:0] 	cmos_frame_data ;  //OV5645写入DDR3控制器模块的数据
wire        	out_vsync       ;  //场同步信号
wire [23:0]		rd_data         ;  //DDR3控制器模块读数据给lcd
wire        	rdata_req       ;  //DDR3控制器模块读使能
wire        	fram_done       ;  //DDR中已经存入一帧画面标志
wire        	ddr_init_done   ;  //ddr3初始化完成
wire [23:0] 	csi_data        ; 
wire        	csi_data_vld    ; 
wire        	csi_fv          ;     
wire [27:0] 	ddr3_addr_max   ;  //存入DDR3的最大读写地址 
wire [23:0]     rgb_data        ;   
wire [15:0]     wd_data         ;
wire [10:0]     H_DISP          ;     
wire [10:0]     V_DISP          ;
wire            pll_csi_lock    ;

//*****************************************************
//**                    main code
//*****************************************************

//待时钟锁定后产生结束复位信号
assign  rst_n = sys_rst_n && pll_csi_lock;
assign  ddr3_addr_max = H_DISP * V_DISP;

//根据para_define.h文件定义的参数，判断是否用于仿真
`ifdef MIPI_DSI_720P
    assign mipi_dsi_id = 2'd1;  //以720P屏为例进行仿真
`else
    assign mipi_dsi_id = 2'd2;  //以1080P屏为例进行仿真
`endif 

pll_csi u_pll_csi (
    .clkin1         (pixel_clk),    // input
    .pll_lock       (pll_csi_lock),      // output
    .clkout0        (clk_150m),     // output
    .clkout1        (clk_50m)       // output
);

//ov5645 驱动 
ov5645_dri u_ov5645_dri(
    .clk			(clk_50m)	, 
    .rst_n			(rst_n)  ,
    .mipi_dsi_id    (mipi_dsi_id),            
    .cam_rst_n		(camera_rst)  , 
    .cam_pwdn		(camera_pwdn)  , 
    .cam_scl		(camera_scl)	, 
    .cam_sda		(camera_sda)	, 
    .cam_init_done	(cam_init_done) 
    );

pgr_mipi_csi_rx_top #   (
    .MIPI_LANE      (MIPI_LANE          ),
    .MIPI_CLK_DLY   (MIPI_CLK_DLY       ),
    .MIPI_LP_EXT    (MIPI_LP_EXT        ),
    .MIPI_HS_ONLY   (MIPI_HS_ONLY       )
)
u_pgr_mipi_csi_rx_top
(
    .rst_n          (sys_rst_n          ),
    .rx_clk_p       (rx_clk_p           ),
    .rx_clk_n       (rx_clk_n           ),
    .rx_data_p      (rx_data_p          ),
    .rx_data_n      (rx_data_n          ),
    .rx_lp_ext      (2'd0               ),
    .csi_clk        (csi_clk            ),
    .csi_data       (csi_data           ),
    .csi_data_vld   (csi_data_vld       ),
    .csi_fv         (csi_fv             ),
    .csi_lv         (csi_lv             )
    );

raw10_to_rgb888_top # (
    .MIPI_LANE              (MIPI_LANE)
)
u_raw10_to_rgb888_top
(
    //输入接口
    .csi_clk                (csi_clk),           //csi数据时钟      
    .pixel_clk              (clk_150m),          //像素时钟150m        	
    .rst_n                  (rst_n),             //复位信号         
    .h_disp                 (H_DISP),            //摄像头输出垂直分辨率
    .v_disp                 (V_DISP),	         //摄像头输出水平分辨率
    .csi_data               (csi_data),          //csi输入数据
    .csi_data_vld           (csi_data_vld),      //csi输入数据有效使能
    .csi_fv                 (csi_fv),            //csi场同步信号
    //输出接口                                   
    .cmos_frame_vsync       (cmos_frame_vsync),  //输出帧有效信号        
    .cmos_frame_valid       (cmos_frame_valid),  //输出RGB数据有效使能信号
    .cmos_frame_data        (cmos_frame_data)    //输出RGB有效数据        
    );                                           

// ddr3控制模块
ddr3_ctrl_top u_ddr3_ctrl_top(
    .clk              (clk_50m),
    .rst_n            (rst_n),
    .ddr3_init_done   (ddr_init_done),          //ddr初始化完成信号
    // 用户接口           
    .wd_clk           (clk_150m),               //写时钟
    .rd_clk           (pixel_clk),              //读时钟
    .wd_en            (cmos_frame_valid),       //数据有效使能信号
    .wd_data          (cmos_frame_data),        //写有效数据
    .rd_en            (rdata_req),              //DDR3 读使能
    .rd_data          (rd_data),                //rfifo输出数据
    .addr_rd_min      (28'b0),                  //读DDR3的起始地址
    .addr_rd_max      ({ddr3_addr_max,1'b0 }),  //读DDR的结束地址
    .rd_burst_len     (H_DISP[10:3]),           //从DDR3中读数据的突发长度
    .addr_wd_min      (28'b0),                  //写DDR3的起始地址
    .addr_wd_max      ({ddr3_addr_max,1'b0 }),  //写DDR的结束地址
    .wd_burst_len     (H_DISP[10:3]),           //写到DDR3中数据的突发长度           
    .wr_load          (cmos_frame_vsync),       //输入源更新信号
    .rd_load          (video_vs),               //输出源更新信号
    .ddr3_pingpang_en (1'b1),                   //DDR3 乒乓操作
    .ddr3_read_valid  (1'b1),                    
    //DDR3 interface
    .mem_rst_n        (mem_rst_n),
    .mem_ck           (mem_ck),
    .mem_ck_n         (mem_ck_n),
    .mem_cke          (mem_cke),
    .mem_ras_n        (mem_ras_n),
    .mem_cas_n        (mem_cas_n),
    .mem_we_n         (mem_we_n),
    .mem_odt          (mem_odt),
    .mem_cs_n         (mem_cs_n),
    .mem_a            (mem_a),
    .mem_ba           (mem_ba),
    .mem_dqs          (mem_dqs),
    .mem_dqs_n        (mem_dqs_n),
    .mem_dq           (mem_dq),
    .mem_dm           (mem_dm)
);

//MIPI DSI LCD屏驱动代码    
mipi_dsi_top  u_mipi_dsi_top(
    .sys_clk          (sys_clk),
    .sys_rst_n        (sys_rst_n), 

    .rgb_data         (rd_data), 
    .data_req         (rdata_req),
    .pixel_clk        (pixel_clk),          //65Mhz
    .video_vs         (video_vs),
    
    .mipi_dsi_rst_n   (mipi_dsi_rst_n ),
    .mipi_dsi_bl      (mipi_dsi_bl    ),
    .mipi_dsi_data_p  (mipi_dsi_data_p),
    .mipi_dsi_data_n  (mipi_dsi_data_n),
    .mipi_dsi_clk_p   (mipi_dsi_clk_p ),
    .mipi_dsi_clk_n   (mipi_dsi_clk_n )
    );  

ip_cfg u_ip_cfg(
    .clk              (clk_150m),              
    .rst_n            (sys_rst_n),              
    .mipi_dsi_id      (mipi_dsi_id),
    .h_disp           (H_DISP),
    .v_disp           (V_DISP),
    .axi_init_axi_txn (axi_init_axi_txn)
    );

endmodule