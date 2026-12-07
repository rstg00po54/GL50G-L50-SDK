`timescale 1ns/1ns
module tb_top_hdmi_block_move();
 
 reg          sys_clk    ;
 reg          sys_rst_n  ;
                      
 wire         tmds_clk_n ;
 wire         tmds_clk_p ;
 wire  [2:0]  tmds_data_n;
 wire  [2:0]  tmds_data_p;

GTP_GRS GRS_INST(
     .GRS_N (1'b1)
 );
 
 initial begin
  sys_clk = 1'b1;
  sys_rst_n <= 1'b0;
  #201
  sys_rst_n <= 1'b1;
 end
 
 always #10 sys_clk <= ~sys_clk;
 
 defparam hdmi_block_move_top_inst.u_video_display.DIV_CNT_MAX = 75;
 
 hdmi_block_move_top hdmi_block_move_top_inst(
     .sys_clk     (sys_clk    ),
     .sys_rst_n   (sys_rst_n  ),
 
     .tmds_clk_n  (tmds_clk_n ),
     .tmds_clk_p  (tmds_clk_p ),
     .tmds_data_n (tmds_data_n),
     .tmds_data_p (tmds_data_p)
 );
 
 endmodule