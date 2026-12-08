NEORV32_HOME = ../upstream
MARCH = rv32imc_zicsr_zifencei
MABI = ilp32
RISCV_PREFIX ?= riscv-none-elf-
USER_FLAGS += -Wl,--defsym,__neorv32_rom_size=32k
USER_FLAGS += -Wl,--defsym,__neorv32_ram_size=16k
include $(NEORV32_HOME)/sw/common/common.mk
