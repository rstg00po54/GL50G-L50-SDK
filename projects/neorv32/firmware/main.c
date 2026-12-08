#include <neorv32.h>

int main(void) {
    neorv32_rte_setup();
    neorv32_uart0_setup(19200, 0);
    neorv32_uart0_puts("\r\nPGL50G RISC-V: Hello World!i hahaha\r\n");
    unsigned int state = 0;
    for (;;) {
        state ^= 1;
        neorv32_gpio_port_set(state);
        neorv32_aux_delay_ms(50000000, 300);
    }
    return 0;
}
