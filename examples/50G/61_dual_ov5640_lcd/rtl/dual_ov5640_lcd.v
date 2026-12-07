//****************************************Copyright (c)***********************************//
//原子哥在线教学平台：www.yuanzige.com
//技术支持：www.openedv.com
//淘宝店铺：http://openedv.taobao.com
//关注微信公众平台微信号："正点原子"，免费获取ZYNQ & FPGA & STM32 & LINUX资料。
//版权所有，盗版必究。
//Copyright(C) 正点原子 2018-2028
//All rights reserved
//----------------------------------------------------------------------------------------
// File name:           dual_ov5640_lcd
// Last modified Date:  2020/10/14 9:19:08
// Last Version:        V1.0
// Descriptions:        双目OV5640摄像TFT-LCD自适应尺寸显示实验
//                      
//----------------------------------------------------------------------------------------
// Created by:          正点原子
// Created date:        2019/05/04 9:19:08
// Version:             V1.0
// Descriptions:        The original version
//
//----------------------------------------------------------------------------------------
//****************************************************************************************//

module dual_ov5640_lcd(
    input                 sys_clk        ,  //系统时钟
    input                 sys_rst_n      ,  //系统复位，低电平有效
    //摄像头1接口                       
    input                 cam_pclk_1     ,  //cmos 数据像素时钟
    input                 cam_vsync_1    ,  //cmos 场同步信号
    input                 cam_href_1     ,  //cmos 行同步信号
    input   [7:0]         cam_data_1     ,  //cmos 数据
    output                cam_rst_n_1    ,  //cmos 复位信号，低电平有效
    output                cam_pwdn_1     ,  //电源休眠模式选择 0：正常模式 1：电源休眠模式
    output                cam_scl_1      ,  //cmos SCCB_SCL线
    inout                 cam_sda_1      ,  //cmos SCCB_SDA线
    //摄像头2接口     
    input                 cam_pclk_2     ,  //cmos 数据像素时钟
    input                 cam_vsync_2    ,  //cmos 场同步信号
    input                 cam_href_2     ,  //cmos 行同步信号
    input   [7:0]         cam_data_2     ,  //cmos 数据
    output                cam_rst_n_2    ,  //cmos 复位信号，低电平有效
    output                cam_pwdn_2     ,  //电源休眠模式选择 0：正常模式 1：电源休眠模式
    output                cam_scl_2      ,  //cmos SCCB_SCL线
    inout                 cam_sda_2      ,  //cmos SCCB_SDA线   
    // DDR3                            
    output                mem_rst_n      ,                       
    output                mem_ck         ,
    output                mem_ck_n       ,
    output                mem_cke        ,
    output                mem_ras_n      ,
    output                mem_cas_n      ,
    output                mem_we_n       , 
    output                mem_odt        ,
    output                mem_cs_n       ,
    output  [13:0]        mem_a          ,   
    output  [2:0]         mem_ba         ,   
    inout   [1:0]         mem_dqs        ,
    inout   [1:0]         mem_dqs_n      ,
    inout   [15:0]        mem_dq         ,
    output  [1:0]         mem_dm         ,									   
    //lcd接口                         
    output                lcd_hs         ,  //LCD 行同步信号
    output                lcd_vs         ,  //LCD 场同步信号
    output                lcd_de         ,  //LCD 数据输入使能
    inout  [23:0]         lcd_rgb        ,  //LCD 颜色数据
    output                lcd_bl         ,  //LCD 背光控制信号
    output                lcd_rst        ,  //LCD 复位信号
    output                lcd_pclk          //LCD 采样时钟 
);                                 
//parameter define    
parameter BURST_LENGTH = 8'd64           ;  //ddr3读写突发长度，64个128bit的数据
//wire define  
wire  [12:0] h_disp                      ;  //ov5640水平分辨率
wire  [12:0] v_disp                      ;  //ov5640垂直分辨率
wire  [12:0] total_h_pixel               ;  //水平总像素大小
wire  [12:0] total_v_pixel               ;  //垂直总像素大小
wire  [27:0] ddr3_addr_max               ;  //存入DDR3的最大读写地址
wire  [15:0] lcd_id                      ;  //LCD屏的ID号
wire  [12:0] h_disp_lcd                  ;                       
wire         clk_locked                  ;  //时钟锁定信号
wire         rst_n                       ;  //全局复位 								            
wire         cam_init_done               ;  //摄像头初始化完成							    
wire         rdata_req                   ;  //DDR3控制器模块读使能
wire  [15:0] rddata                      ;  //DDR3控制器模块读数据
wire         cmos_frame_valid_1          ;  //数据1有效使能信号
wire  [15:0] wr_data_1                   ;  //DDR3控制器模块写数据1
wire         cmos_frame_valid_2          ;  //数据2有效使能信号
wire  [15:0] wr_data_2                   ;  //DDR3控制器模块写数据2
wire         init_calib_complete         ;  //DDR3初始化完成init_calib_complete
wire         sys_init_done               ;  //系统初始化完成(DDR初始化+摄像头初始化)
wire         cmos_frame_vsync_1          ;  //输出帧1有效场同步信号
wire         cmos_frame_vsync_2          ;  //输出帧2有效场同步信号
//PLL
wire         pixel_clk                   ;  //像素时钟75M
wire         pixel_clk_5x                ;  //5倍像素时钟375M
wire         clk_50m                     ;  //output 50M
wire         clk_locked                  ;
//HDMI
wire         video_vs                    ;  //场同步信号

//*****************************************************
//**                    main code
//*****************************************************

//待时钟锁定后产生复位结束信号
assign  rst_n = sys_rst_n & clk_locked;

//系统初始化完成：DDR3初始化完成
assign  sys_init_done = init_calib_complete;

//例化PLL IP核
pll_clk  u_pll_clk(
    .pll_rst           (~sys_rst_n      ),
    .clkin1            (sys_clk         ),
    .clkout0           (clk_50m         ), 
    .clkout1           (clk_100m        ), 
    .pll_lock          (clk_locked      )
);
//摄像头图像分辨率设置模块
picture_size u_picture_size (
    .rst_n              (rst_n         ),
    .clk                (clk_50m       ),    
    .ID_lcd             (lcd_id        ), //LCD的器件ID
                        
    .cmos_h_pixel       (h_disp        ), //摄像头水平分辨率
    .cmos_v_pixel       (v_disp        ), //摄像头垂直分辨率  
    .total_h_pixel      (total_h_pixel ), //水平总像素大小
    .total_v_pixel      (total_v_pixel ), //垂直总像素大小
    .sdram_max_addr     (ddr3_addr_max )  //ddr3最大读写地址
    );
//ov5640 驱动
ov5640_dri u_ov5640_dri_1(
    .clk               (clk_50m         ),
    .rst_n             (rst_n           ),

    .cam_pclk          (cam_pclk_1      ),
    .cam_vsync         (cam_vsync_1     ),
    .cam_href          (cam_href_1      ),
    .cam_data          (cam_data_1      ),
    .cam_rst_n         (cam_rst_n_1     ),
    .cam_pwdn          (cam_pwdn_1      ),
    .cam_scl           (cam_scl_1       ),
    .cam_sda           (cam_sda_1       ),

    .capture_start     (init_calib_complete),
    .cam_init_done     (cam_init_done_1    ),
    .cmos_h_pixel      (h_disp[12:1]       ),
    .cmos_v_pixel      (v_disp             ),
    .total_h_pixel     (total_h_pixel      ),
    .total_v_pixel     (total_v_pixel      ),
    .cmos_frame_vsync  (cmos_frame_vsync_1 ),
    .cmos_frame_href   (),
    .cmos_frame_valid  (cmos_frame_valid_1 ),
    .cmos_frame_data   (wr_data_1          )
);   

//ov5640 驱动
ov5640_dri u_ov5640_dri_2(
    .clk               (clk_50m),
    .rst_n             (rst_n),

    .cam_pclk          (cam_pclk_2      ),
    .cam_vsync         (cam_vsync_2     ),
    .cam_href          (cam_href_2      ),
    .cam_data          (cam_data_2      ),
    .cam_rst_n         (cam_rst_n_2     ),
    .cam_pwdn          (cam_pwdn_2      ),
    .cam_scl           (cam_scl_2       ),
    .cam_sda           (cam_sda_2       ),
    
    .capture_start     (init_calib_complete),
    .cam_init_done     (cam_init_done_2   ),
    .cmos_h_pixel      (h_disp[12:1]      ),
    .cmos_v_pixel      (v_disp            ),
    .total_h_pixel     (total_h_pixel     ),
    .total_v_pixel     (total_v_pixel     ),
    .cmos_frame_vsync  (cmos_frame_vsync_2),
    .cmos_frame_href   (),
    .cmos_frame_valid  (cmos_frame_valid_2),
    .cmos_frame_data   (wr_data_2         )
);    

//DDR3
ddr3_ctrl_top u_ddr3_ctrl_top(
    .clk              (clk_50m          ),
    .rd_clk           (lcd_clk          ),
    .rst_n            (rst_n            ),
    .ddr3_init_done   (init_calib_complete),
    //用户接口
    .wd_en_1          (cmos_frame_valid_1),
    .wd_en_2          (cmos_frame_valid_2),
    .wd_data_1        (wr_data_1         ),
    .wd_data_2        (wr_data_2         ),
    .wd_clk_1         (cam_pclk_1        ),
    .wd_clk_2         (cam_pclk_2        ),
    .wd_load_1        (cmos_frame_vsync_1),
    .wd_load_2        (cmos_frame_vsync_2),

    .rd_en            (rdata_req         ),
    .rd_data          (rddata            ),
    .rd_load          (video_vs          ),
    .ddr3_pingpang_en (1'b1              ),
    .ddr3_read_valid  (1'b1              ),
    .h_disp           (h_disp_lcd        ),
    //地址接口
    .addr_rd_min      (28'b0             ),
    .addr_rd_max      (ddr3_addr_max[27:1]),
    .rd_burst_len     (BURST_LENGTH),
    .addr_wd_min      (28'b0            ),
    .addr_wd_max      (ddr3_addr_max[27:1]),
    .wd_burst_len     (BURST_LENGTH),
    //DDR3 IO接口
    .mem_rst_n        (mem_rst_n        ),
    .mem_ck           (mem_ck           ),
    .mem_ck_n         (mem_ck_n         ),
    .mem_cke          (mem_cke          ),
    .mem_ras_n        (mem_ras_n        ),
    .mem_cas_n        (mem_cas_n        ),
    .mem_we_n         (mem_we_n         ),
    .mem_odt          (mem_odt          ),
    .mem_cs_n         (mem_cs_n         ),
    .mem_a            (mem_a            ),
    .mem_ba           (mem_ba           ),
    .mem_dqs          (mem_dqs          ),
    .mem_dqs_n        (mem_dqs_n        ),
    .mem_dq           (mem_dq           ),
    .mem_dm           (mem_dm           )
);

//LCD驱动显示模块
lcd_rgb_top  u_lcd_rgb_top(
    .sys_clk               (clk_50m       ),
    .clk_100m              (clk_100m      ),
    .sys_rst_n             (rst_n         ),
    .sys_init_done         (init_calib_complete ),
    //lcd接口
    .lcd_id                (lcd_id        ), //LCD屏的ID号 
    .lcd_hs                (lcd_hs        ), //LCD 行同步信号
    .lcd_vs                (lcd_vs        ), //LCD 场同步信号
    .lcd_de                (lcd_de        ), //LCD 数据输入使能
    .lcd_rgb               (lcd_rgb       ), //LCD 颜色数据
    .lcd_bl                (lcd_bl        ), //LCD 背光控制信号
    .lcd_rst               (lcd_rst       ), //LCD 复位信号
    .lcd_pclk              (lcd_pclk      ), //LCD 采样时钟
    .lcd_clk               (lcd_clk       ), //LCD 驱动时钟
    //用户接口                                  
    .h_disp                (h_disp_lcd    ), //行分辨率
    .v_disp                (              ), //场分辨率
    .pixel_xpos            (              ),
    .pixel_ypos            (              ), 
    .out_vsync             (video_vs      ), 
    .data_in               (rddata        ), //rfifo输出数据
    .data_req              (rdata_req     )  //请求数据输入
    );   

endmodule