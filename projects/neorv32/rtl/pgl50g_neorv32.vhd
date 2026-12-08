library ieee;
use ieee.std_logic_1164.all;
library neorv32;

entity pgl50g_neorv32 is
  port (
    sys_clk   : in  std_ulogic;
    sys_rst_n : in  std_ulogic;
    uart_rxd  : in  std_ulogic;
    uart_txd  : out std_ulogic;
    led       : out std_ulogic
  );
end entity;

architecture rtl of pgl50g_neorv32 is
  signal gpio : std_ulogic_vector(7 downto 0);
begin
  soc: entity neorv32.neorv32_test_setup_bootloader
    generic map (
      CLOCK_FREQUENCY => 50000000,
      IMEM_SIZE => 32*1024,
      DMEM_SIZE => 16*1024
    )
    port map (
      clk_i => sys_clk,
      rstn_i => sys_rst_n,
      gpio_o => gpio,
      uart0_txd_o => uart_txd,
      uart0_rxd_i => uart_rxd
    );
  led <= not gpio(0);
end architecture;
