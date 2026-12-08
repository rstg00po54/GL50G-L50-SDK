.DEFAULT_GOAL := help
.PHONY: help import prepare firmware upload
help:
	@echo "make import    # import pinned upstream sources, if absent"
	@echo "make prepare   # GHDL conversion, then PDS project ready"
	@echo "make firmware RISCV_PREFIX=riscv-none-elf-"
	@echo "make upload UART_TTY=/dev/ttyUSB0 # reset CPU first"
import:
	bash scripts/import-upstream.sh
prepare:
	bash scripts/convert.sh
firmware:
	$(MAKE) -C firmware exe
upload:
	$(MAKE) -C firmware upload
