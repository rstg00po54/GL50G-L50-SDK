# PGL50G / VexRiscv Linux 移植实验

**状态：2026-12-11 实板启动成功，已登录 Buildroot root Shell。实验归档，暂不继续性能优化。**

目标板：正点原子 ATK-L50，紫光同创 Logos PGL50G-6 MBG324。首次成功运行的硬件设计对应提交 `c612eb7d6e1b0763d490f208f29cae36bc6b48eb`（experiment/vexriscv-linux）。以下数据来自本次用户提供的 PDS、串口和 Linux 测试日志，不是仿真估算。未验证项目单独注明。

## 1. 系统配置

| 项目 | 配置 |
|---|---|
| CPU | VexRiscv-SMP Linux variant，单核 RV32IMA，M/S/U，Sv32 MMU |
| CPU / DDR UI 时钟 | 100 MHz，共用 vendor ddrphy_clkin；板载 50 MHz 输入 |
| I/D Cache | 各 4 KiB，32-bit 接口 |
| 主总线 | Wishbone 32-bit data / 32-bit address |
| CSR | 32-bit data, big ordering（CSR 字排序，不是 CPU 大端） |
| BIOS ROM / SRAM | 配置 64 KiB / 16 KiB |
| 主内存 | DDR3 256 MiB，0x40000000–0x4fffffff |
| DDR 原生接口 | 128-bit data，16 byte strobes，27-bit native address（16-bit 字单位） |
| 中断 / 定时器 | PLIC / CLINT |
| UART | 115200 8N1，TX C15、RX A15，LVCMOS33 |
| OpenSBI | v0.8-1-gecf7701，SBI 0.2 |
| Linux | 5.14.0，riscv32，2021-09-21 构建，Buildroot 2021.08-381-g279167ee8d |
| 根文件系统 | initramfs / BusyBox，RAM 中运行，无持久化存储 |
| FPGA 配置 | FT232H JTAG，10 MHz，IR length 10，IDCODE 0x105a1899，CRAM-only SVF |

启动链：FPGA 配置 → DDR 校准 → LiteX BIOS → UART SFL 加载四个镜像到 DDR → OpenSBI → Linux → /init → Buildroot 登录 → root Shell。

## 2. 验证记录

- Wishbone/DDR 协议模型仿真 PASS；DDR BIST 正常及故障注入仿真 PASS。
- 独立 DDR UART 实板输出 `DDR BIST PASS`；重复输出是同一锁存结果，不代表持续压力测试。
- BIST 写入 29 个不同地址，检查四个 32-bit lane、采样高位地址/顶端字及地址别名、部分字节写与回读。非全容量遍历。
- PDS 综合、布局、布线、优化、报告时序及 sbit 生成成功。
- LiteX BIOS CRC PASS (`d163f803`)，DDR 2 MiB Memtest OK。
- UART 四个镜像上传完成；OpenSBI 运行；Linux 正确识别单核、Sv32、256 MiB DDR，定时器与 PLIC 初始化完成；initramfs 解包成功；syslogd、klogd、sysctl、random seed、network 初始化完成；root 登录成功。
- Linux 命令 uname、cpuinfo、free、ls、dd、interrupts 已在板上执行。

## 3. PDS 资源与时序（首次成功版本）

PDS 2025.2-SP3-EN build 231170，compile → gen_bit_stream 总耗时 3m27s；以下采用最终 Route Optimize 资源统计（含路由插入的常量/旁路 LUT）。

| 资源 | 使用 | 总量 | 使用率（按数量计算） |
|---|---:|---:|---:|
| LUT (CLMA + CLMS) | 9150 | 42800 | 21.38% |
| FF | 7408 | 64200 | 11.54% |
| CLMA | 1650 | 6450 | 25.58% |
| CLMS | 1073 | 4250 | 25.25% |
| DRM | 30 | 134 | 22.39% |
| APM | 4 | 84 | 4.76% |
| IO | 54 | 218 | 24.77% |
| BKCL | 3 | 4 | 75% |
| PLL | 1 | 5 | 20% |
| DLL | 1 | 10 | 10% |
| DQSL | 5 | 18 | 27.78% |
| IOCKDIV | 1 | 20 | 5% |
| IOCKGATE | 3 | 20 | 15% |
| IOL | 54 | 400 | 13.5% |
| HARD0N1 | 262 | 6672 | 3.93% |
| START | 1 | 1 | 100% |
| USCM | 3 | 30 | 10% |

LUT 分项：CLMA 5017 logic + 426 const + 54 bypass；CLMS 3310 logic + 87 distributed RAM + 214 const + 42 bypass。布局阶段 LUT 8414，最终布线 9150；不能将两种统计混用。

布线优化阶段日志：WNS +1397 ps、TNS 0；hold fix 后 WHS +53 ps、THS 0；13151/13151 nets routed。最终 report_timing 执行成功，但 DDR DQ/DQS、地址/控制、UART、复位等端口有未约束警告，未保存/审计完整逐时钟域静态时序报告，不能声明全部路径完成时序签核。100 MHz 已实板运行；若 WNS 确实属于 100 MHz CPU 关键路径，按 1/(10ns−1.397ns) 粗估约 116 MHz，仅为条件性估计，不是实测 Fmax。110/120/150/200 MHz 均未测试。

## 4. 实测性能

| 测试 | 结果 |
|---|---|
| BIOS ROM 编译占用 | 23.62 KiB / 64 KiB (36.91%)，初始化内容 0x5e84 bytes |
| BIOS SRAM 编译占用 | 0.97 KiB / 16 KiB (6.05%)，栈余量 15.03 KiB |
| DDR Memtest | 0x40000000–0x401fffff，2 MiB，PASS |
| BIOS 顺序 DDR 写 | 18.6 MiB/s |
| BIOS 顺序 DDR 读 | 11.3 MiB/s |
| UART 内核/根文件系统/OpenSBI 上传 | 10.9 KB/s（工具显示） |
| UART DTB 上传 | 10.6 KB/s |
| Linux /init | 80.505400 s（内核时间） |
| random seed 初始化 | 301.214434 s（内核时间），之后进入登录；登录准确时刻未记录 |
| Linux free -m | total 246 / used 4 / free 236 / shared 0 / buff/cache 5 / available 233 MiB；swap 0 |
| busybox true（第一次） | real 2.15 / user 1.04 / sys 0.68 s |
| busybox true（第二次） | real 1.94 / user 0.93 / sys 0.72 s |
| ls -R /usr >/dev/null（第一次） | real 5.41 / user 2.48 / sys 2.28 s |
| ls -R /usr >/dev/null（第二次） | real 5.25 / user 2.33 / sys 2.36 s |
| dd if=/dev/zero of=/dev/null bs=1M count=32 | real 9.15 / user 1.00 / sys 7.68 s；约 3.50 MiB/s，非原始 DDR 带宽 |
| time true | real 1.91 / user 0.94 / sys 0.67 s |
| time /bin/true | real 2.02 / user 0.99 / sys 0.67 s |

Linux 计时尚未与独立墙钟核对。/proc/interrupts 一次采样：RISC-V INTC timer IRQ 5 = 207361，全部 IPI 计数 0；没有 UART IRQ 行。不能仅凭累计计数推导中断占用率。

### 实板 Shell 摘录

```text
root@buildroot:~# uname -a
Linux buildroot 5.14.0 #1 SMP Tue Sep 21 12:57:31 CEST 2021 riscv32 GNU/Linux
root@buildroot:~# cat /proc/cpuinfo
processor       : 0
hart            : 0
isa             : rv32i2p0_ma
mmu             : sv32
root@buildroot:~# free -m
              total        used        free      shared  buff/cache   available
Mem:            246           4         236           0           5         233
Swap:             0           0           0
root@buildroot:~# ls /
bin      init     linuxrc  opt      run      tmp
dev      lib      media    proc     sbin     usr
etc      lib32    mnt      root     sys     var
```

其他启动证据：ASID allocator 9 bits/512 entries，PLIC @0xf0c00000 mapped 32 interrupts/2 contexts，sched_clock 100MHz，Linux brought up 1 node/1 CPU；内核报告 248068K/262144K available。OpenSBI 固件报告 HART Count 8，与单核硬件不符（旧预编译平台配置，未修正）；Linux DTB 正确识别 1 核。

## 5. 复现构建

工作目录：仓库 `projects/vexriscv-linux`。使用 WSL Ubuntu、Python 3.12、xPack riscv-none-elf GCC 14.2.0-3、PDS 2025.2-SP3、iverilog/vvp、dtc。工具链 bin 和 venv bin 需要在 PATH。

依赖版本：
- LiteX 2026.8，commit 210fd960858244439d7cb0d3a5073fa0803930a5
- pythondata-cpu-vexriscv-smp 1.0.1.post325，commit 0b753ec77b18da33a056ff77c5b100309cfe6b59
- Migen 0.10.0，Meson 1.12.1，Ninja 1.13.2，pyserial 3.5
- pythondata-software-compiler-rt 0.0.post6206
- pythondata-software-picolibc 1.7.9.post181（实际成功编译使用下述手动替换源码）
- picolibc 源码：litex-hub/picolibc commit 16ff442da4b92e28d0753fabed18ad4a15254498

原 setup_litex.sh 可用于初始安装，但 PyPI 提供的 Picolibc 目录/文件不匹配导致 libc 编译失败（缺少 strtoull.c、memcpy-asm.S 等）。成功方案：替换 venv 中 Picolibc 数据目录，保留原目录备份。SSH 代理只是下载环境选择，不是构建依赖。

```bash
# 仓库项目目录；已配置 GitHub SSH 认证时可使用 SSH。
mkdir -p build/litex-deps
fetch_pin() {
    local name="$1" url="$2" rev="$3"
    mkdir -p "build/litex-deps/$name"
    git -C "build/litex-deps/$name" init &&
    git -C "build/litex-deps/$name" fetch --depth=1 --progress "$url" "$rev" &&
    git -C "build/litex-deps/$name" checkout --detach FETCH_HEAD
}
fetch_pin litex ssh://git@ssh.github.com:443/enjoy-digital/litex.git 210fd960858244439d7cb0d3a5073fa0803930a5
fetch_pin vexriscv_smp ssh://git@ssh.github.com:443/litex-hub/pythondata-cpu-vexriscv_smp.git 0b753ec77b18da33a056ff77c5b100309cfe6b59
fetch_pin picolibc ssh://git@ssh.github.com:443/litex-hub/picolibc.git 16ff442da4b92e28d0753fabed18ad4a15254498
python3 -m venv build/litex-venv
export PATH="$PWD/build/litex-venv/bin:$HOME/tools/riscv/xpack-riscv-none-elf-gcc-14.2.0-3/bin:$PATH"
python -m pip install ./build/litex-deps/litex ./build/litex-deps/vexriscv_smp \
    pythondata-software-picolibc==1.7.9.post181 pythondata-software-compiler-rt==0.0.post6206 \
    migen==0.10.0 meson==1.12.1 ninja==1.13.2
PICO="$(python -c 'import pythondata_software_picolibc as p; print(p.data_location)')"
# 首次替换；若 backup 已存在则停止，不覆盖已有备份。
test -d "$PICO" && test ! -e "$PICO.backup" && mv "$PICO" "$PICO.backup" &&
    mkdir -p "$PICO" && git -C build/litex-deps/picolibc archive HEAD | tar -x -C "$PICO"
python scripts/generate_soc.py --out build/litex-soc-v2
python scripts/prepare_linux_soc.py --soc build/litex-soc-v2 --out /mnt/d/pgl50g-linux-soc
```

以上为成功操作的整理版，未重新执行整段。输出目录应不存在或使用新路径；不要覆盖已成功的位流。PDS 项目生成后：

```bash
PDS="$HOME/tools/pango/pds-2025.2/PDS_2025.2-SP3-EN-ads-CentOS7.3-x64"
cd /mnt/d/pgl50g-linux-soc
set -o pipefail
"$PDS/bin/pds_shell" -project "$PWD/pgl50g_vexriscv_linux.pds" -run gen_bit_stream 2>&1 | tee pds.log
```

成功位流：`/mnt/d/pgl50g-linux-soc/prj_tasks/pnr_1/generate_bitstream/pgl50g_vexriscv_linux.sbit`。

CRAM 下载（沿用已有 FT232H/OpenOCD 配置，不写 SPI Flash）：

```bash
mkdir -p /mnt/c/fpga
cp /mnt/d/pgl50g-linux-soc/prj_tasks/pnr_1/generate_bitstream/pgl50g_vexriscv_linux.sbit /mnt/c/fpga/vexriscv_linux.sbit
cat > /tmp/gen_vexriscv.tcl <<'EOF'
cfg_one_step_create_svf -sbit /mnt/c/fpga/vexriscv_linux.sbit -svf_file_name /mnt/c/fpga/vexriscv_linux.svf -svf_property 0x40C4E -jtag_chain 0x00000000 -not_create_pef TRUE
EOF
cd "$PDS"
./bin/cdt_cfg_shell -file /tmp/gen_vexriscv.tcl
cd /mnt/d/code/dap/xpack-openocd-0.12.0-7
./bin/openocd.exe -f pango-ftdi.cfg -c "adapter speed 10000; reset_config none; jtag newtap pgl50g tap -irlen 10 -expected-id 0x105a1899; init; svf C:/fpga/vexriscv_linux.svf -quiet -progress; shutdown"
```

## 6. Linux 镜像与启动

使用上游 [linux_2022_03_23.zip](https://github.com/litex-hub/linux-on-litex-vexriscv/files/8331338/linux_2022_03_23.zip)（[发布帖](https://github.com/litex-hub/linux-on-litex-vexriscv/issues/164)）。ZIP 5358911 bytes。没有自行构建内核/OpenSBI/根文件系统。镜像较旧，仅用于实验，不建议暴露到网络。

| 镜像 | 字节数 | 装载地址 |
|---|---:|---|
| Image | 7531468 | 0x40000000 |
| rv32.dtb（本板重生成） | 2333 | 0x40ef0000 |
| rootfs.cpio | 3781632 | 0x41000000 |
| opensbi.bin | 53640 | 0x40f00000 |

合计 11369073 bytes，约 10.84 MiB。原 DTB 1999 bytes，不能直接用于本板。115200 8N1 理论纯数据下限约 987 秒，实际耗时更长。

在项目目录下，先下载 ZIP 到 build/linux-images，再执行：

```bash
cd build/linux-images
unzip -o linux_2022_03_23.zip
cp -n rv32.dtb rv32.original.dtb
cp -n boot.json boot.original.json
../litex-venv/bin/python -m litex.tools.litex_json2dts_linux ../litex-soc-v2/csr.json --initrd rootfs.cpio > pgl50g.dts
dtc -I dts -O dtb -o rv32.dtb pgl50g.dts
cat > boot.json <<'EOF'
{
    "Image": "0x40000000",
    "rv32.dtb": "0x40ef0000",
    "rootfs.cpio": "0x41000000",
    "opensbi.bin": "0x40f00000"
}
EOF
mkdir -p /mnt/c/fpga/linux-boot
cp Image rv32.dtb rootfs.cpio opensbi.bin boot.json /mnt/c/fpga/linux-boot/
cp ../litex-deps/litex/litex/tools/litex_term.py /mnt/c/fpga/linux-boot/
```

Windows PowerShell（实测 COM9，按实际端口调整，先关闭占用串口的程序）：

```powershell
cd C:\fpga\linux-boot; py -m pip install pyserial; py -m serial.tools.list_ports
Copy-Item .\litex_term.py .\litex_term.py.bak; (Get-Content .\litex_term.py -Raw).Replace('from litex import RemoteClient','# from litex import RemoteClient').Replace('from litex.build.openocd import OpenOCD','# from litex.build.openocd import OpenOCD') | Set-Content -Encoding utf8 .\litex_term.py
py .\litex_term.py --images boot.json --serial-boot --speed 115200 COM9
```

上述修改只针对普通物理串口使用，禁用了不需要的 crossover/JTAG 模块导入。在 litex> 输入 reboot 触发自动上传；工具依 JSON 顺序加载，最后跳转到 OpenSBI。登录 root（实测未要求密码）。如终端因 Ctrl+C 退出，不要复位 FPGA，改用普通串口重连：

```powershell
py -m serial.tools.miniterm COM9 115200 --raw
```

## 7. 已知限制和研究记录（未实施）

- Linux 启动和命令执行明显缓慢；启动服务阶段尤其慢。DDR 桥为序列化 Wishbone classic，每次 32-bit CPU 请求对应一个 128-bit native beat，读取只取目标 lane，不缓存其余 96 bits；AWLEN/ARLEN 固定 0，无多 beat burst。4 KiB I/D Cache 也可能限制性能。尚无 IPC/Cache miss/DDR stall 计数实测，不能将全部耗时归因于内存。
- UART 驱动日志 irq=0，/proc/interrupts 无 UART 项，轮询接收可能造成粘贴丢字符；原因未彻底验证。慢速逐字发送是临时方案，未验证。
- JTAG 下载当前仅用于 FPGA 配置，不能直接写 DDR；研究发现第一代 Logos 存在 GTP_SCANCHAIN_E1 原语，PDS 仿真模型中 10-bit IR 用户链 USER1–4 = 0x286–0x289，IDCODE = 0x283，BYPASS = 0x3ff。PDS 公开原语列表有 Logos 支持；官方 JTAG to AXI Master IP 的支持列表不包含第一代 Logos，核心 RTL 加密。PGL50G 专用 TAP 到用户逻辑的接入、实际指令有效性、JTAG DDR Loader 均未实板验证或实现。不要把仿真模型的编码当作实测。
- 潜在优化：128-bit 内存访问、读缓冲/突发、多级或更大 Cache、UART IRQ/FIFO、性能计数器、独立 CPU 时钟域、JTAG/USB Loader、多核。全部为未实施研究方向。
- 目前 Linux 从 DDR 启动，掉电或重新配置需重新加载镜像；没有 SD/eMMC/Flash 持久化、以太网硬件或长期稳定性测试。

## 8. 原始接口依据与项目文件

Vendor 示例：`examples/50G/40_top_ddr3_rw`。原生接口无标准 AXI B、WVALID、RREADY；地址每 128-bit beat 增 8（16-bit word unit）；14 row、10 column、3 bank、x16 名义容量 256 MiB。WREADY+LAST 仅代表数据接受，并非标准 AXI 写响应；使用 DDR UI 时钟，在 PLL lock 与校准完成后释放 CPU/bridge reset。适配器接受对齐的字访问和字节选通，保持单笔事务，不使用视频 FIFO 控制器作为随机存储器。BIST 只验证采样，不构成全量 DDR 一致性证明。

- `rtl/pgl50g_ddr_wb.v`：DDR 桥。
- `rtl/pgl50g_ddr_bist.v` / `pgl50g_ddr_selftest.v` / `pgl50g_ddr_uart.v`：独立 DDR 自检。
- `scripts/generate_soc.py` / `scripts/prepare_linux_soc.py`：SoC 生成和 PDS 工程准备。
- [DDR_SELFTEST.md](DDR_SELFTEST.md) / [LINUX_SOC.md](LINUX_SOC.md)：早期阶段设计记录；其中未验证状态为当时记录，以本 README 的实板结果为准。

协议模型仿真（不代替 DDR 物理验证）：

```bash
iverilog -g2012 -s tb_ddr_wb -o /tmp/pgl-ddr-wb rtl/pgl50g_ddr_wb.v sim/tb_ddr_wb.v && vvp /tmp/pgl-ddr-wb
iverilog -g2012 -s tb_ddr_bist -o /tmp/pgl-ddr-bist rtl/pgl50g_ddr_bist.v sim/tb_ddr_bist.v && vvp /tmp/pgl-ddr-bist
iverilog -g2012 -s tb_ddr_uart -o /tmp/pgl-ddr-uart rtl/pgl50g_ddr_uart.v sim/tb_ddr_uart.v && vvp /tmp/pgl-ddr-uart
```

上游：[LiteX](https://github.com/enjoy-digital/litex)、[Linux-on-LiteX-VexRiscv](https://github.com/litex-hub/linux-on-litex-vexriscv)、[VexRiscv-SMP pregenerated netlists](https://github.com/litex-hub/pythondata-cpu-vexriscv_smp)。

本归档仅修改 README，不修改已运行成功的 RTL、脚本、NEORV32 或 USB 工程，不提交生成位流或第三方镜像。
