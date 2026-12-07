# PGL50G 命令行下载与 SPI Flash 固化实验记录

> 日期：2026-12-07。目标：使用 PDS 离线生成下载文件，使用 Windows OpenOCD + FT232H 完成 JTAG 下载，避免依赖官方 GUI。本文记录实际日志和复现命令，不代表厂商正式支持的烧录流程。

## 1. 当前结论

| 项目 | 状态 |
| --- | --- |
| FT232H + Windows OpenOCD | 已验证 |
| FPGA IDCODE / JTAG 扫描 | 已验证 |
| CRAM 临时下载 | 已验证，KEY0 控制 LED 实物测试通过 |
| SPI Flash JEDEC ID | 已验证：C8 60 18 |
| PDS 自定义 Flash 数据库 | 已验证，SFC/SVF 生成成功 |
| 增加初始化后的 Flash ID SVF | 已验证，无 TDO 校验报错 |
| Flash 完整擦除、编程、校验 | 首次完整 SVF 正常退出，EXIT_CODE=0；739.3391925 秒 |
| 断电重新上电自动加载 | PASS，KEY0 控制 LED 实物验证通过 |

## 2. 硬件与软件环境

- 正点原子 L50 系列 PGL50G FPGA 开发板；官方下载器 JTAG18M02HS3（FT232H，USB VID:PID `0403:6014`）。
- Windows：xPack OpenOCD `0.12.0+dev-02228-ge5888bda3-dirty`，实验目录 `D:\code\dap\xpack-openocd-0.12.0-7`。
- WSL：PDS `2025.2-SP3-EN build 231170`，目录 `~/tools/pango/pds-2025.2/PDS_2025.2-SP3-EN-ads-CentOS7.3-x64`。
- Windows 与 WSL 通过 `C:\fpga` / `/mnt/c/fpga` 共享文件。
- PGL50G TAP：IR 长度 10，实测 IDCODE `0x105a1899`。PDS 使用 `0x005a1899` 和掩码 `0x0fffffff`，忽略版本高四位。

### 2.1 下载器方案选择

Windows 直接使用 WinUSB 驱动和 OpenOCD 已经成功。切换驱动后曾遇到 libusb 打开失败，物理拔插后恢复。官方 GUI 若依赖原有 FTDI 驱动，可能需要切回原驱动；不要在同一接口上同时运行两个 JTAG 客户端。

WSL USBIPD 转发 FT232H 曾反复遇到设备描述符读取错误（`error -32`）；Windows 的旧版 PDS CLI（2022.2-SP4.2 build 132111）未能正确识别目标器件，WSL 新版 PDS 与旧版 Windows JTAG Server 也存在版本不匹配问题。因此采用 WSL 离线生成文件、Windows OpenOCD 实际下载的组合，不再依赖 USBIPD。

STM32F103 DAPLink 当时只检测到 HID 接口，Bulk 未确认。暂时保留官方 FT232H 作为主力 FPGA 下载器。

### 2.2 OpenOCD 配置

在 Windows OpenOCD 目录建立 `pango-ftdi.cfg`：

```tcl
adapter driver ftdi
ftdi vid_pid 0x0403 0x6014
ftdi channel 0
ftdi layout_init 0x0008 0x000b
transport select jtag
```

扫描测试（PowerShell，以下命令均可单行复制）：

```powershell
.\bin\openocd.exe -f pango-ftdi.cfg -c "adapter speed 1000; reset_config none; jtag newtap pgl50g tap -irlen 10 -expected-id 0x105a1899; init; shutdown"
```

实测输出 `JTAG tap: pgl50g.tap tap/device found: 0x105a1899`。没有 CPU target 时出现 GDB services warning，不影响 SVF 操作。

### 2.3 JTAG 传输性能

以下是当日 BYPASS 约 1 MiB 数据测试记录，不等于 Flash 实际烧录速度。

| 请求频率 | 实测吞吐量 |
| --- | ---: |
| 2 MHz | 210.2 KiB/s |
| 5 MHz | 392.7 KiB/s |
| 10 MHz | 695.1 KiB/s |
| 15 MHz | 1093.1 KiB/s |
| 18 MHz | 866.1 KiB/s |

18 MHz 请求被适配器取整到 15 MHz；30 MHz 扫描失败，下降沿采样测试也失败。后续建议从 10 MHz 开始验证完整烧录，再考虑 15 MHz。首次固化使用 1 MHz。

## 3. CRAM 临时下载（已通过）

文件关系：

```text
Verilog + FDC -> PDS 综合/布局布线 -> led.sbit -> led_1m.svf -> OpenOCD -> FPGA CRAM
```

测试工程逻辑不是自动闪灯，而是 KEY0 控制单个 LED：

```verilog
module led(input key, output led);
    assign led = ~key;
endmodule
```

实验约束：LED C8（LVCMOS33），KEY V12（LVCMOS18）。其他 LED 未分配，不应以其他灯是否响应判断结果。

WSL 中进入 PDS 安装目录，确保 `/mnt/c/fpga/led.sbit` 为当前工程编译产物。实验时源文件来自 `~/fpga-work/1_led/prj/prj_tasks/pnr_1/generate_bitstream/led.sbit`。

```bash
echo 'cfg_one_step_create_svf -sbit /mnt/c/fpga/led.sbit -svf_file_name /mnt/c/fpga/led_1m.svf -svf_property 0x40C4E -jtag_chain 0x00000000 -not_create_pef TRUE' > /tmp/gen_led.tcl; ./bin/cdt_cfg_shell -file /tmp/gen_led.tcl
```

Windows PowerShell：

```powershell
.\bin\openocd.exe -f pango-ftdi.cfg -c "adapter speed 1000; reset_config none; jtag newtap pgl50g tap -irlen 10 -expected-id 0x105a1899; init; svf C:/fpga/led_1m.svf; shutdown"
```

读取配置状态寄存器：

```powershell
.\bin\openocd.exe -f pango-ftdi.cfg -c "adapter speed 1000; reset_config none; jtag newtap pgl50g tap -irlen 10 -expected-id 0x105a1899; init; irscan pgl50g.tap 0x159; echo [drscan pgl50g.tap 32 0]; irscan pgl50g.tap 0x283; shutdown"
```

回读 `001ffca0`，其中 DONE 位 12 为 1，CRC 错误位 1 和 ID 错误位 0 为 0。实际 KEY0 控制 LED 验证成功。CRAM 为易失配置，断电后不能依靠本次下载保留程序。

## 4. 外部 SPI Flash 识别（已通过）

未初始化直接发送 JTAG 指令 `0x150` 和 32 位数据 `0x000000F9`，回读全零；仅复用官方生成 SVF 的 ID 检查段也失败。增加如下初始化后，成功得到 Flash ID：

```powershell
.\bin\openocd.exe -f pango-ftdi.cfg -c "adapter speed 1000; reset_config none; jtag newtap pgl50g tap -irlen 10 -expected-id 0x105a1899; init; irscan pgl50g.tap 0x28a; runtest 1000; sleep 20; irscan pgl50g.tap 0x14f; runtest 1000; irscan pgl50g.tap 0x150; echo [drscan pgl50g.tap 32 0x000000F9]; irscan pgl50g.tap 0x283; shutdown"
```

实际回读：`180613ff`。

掩码 `0xffffff00` 后为 `0x18061300`；按每字节位反转并调整字节顺序解释为 JEDEC ID `C8 60 18`，对应 GigaDevice GD25LQ128 系列（128 Mbit / 16 MiB）。具体型号后缀尚未通过芯片丝印确认，本文使用 `GD25LQ128E` 作为自定义数据库名称。

此前假设的 Winbond `EF4018` 已被实际回读排除。注意本初始化序列可能中断 FPGA 当前用户逻辑；不包含已知 Flash 擦写数据指令。

## 5. PDS 自定义 Flash 数据库（已通过）

原始 PDS 对 `GD25LQ128E` 和 `GD25LQ128` 均报告 `is not supported`。数据库是 JSON 文件：

```text
arch/vendor/pango/arch/cdt/flash_list_cd.cfl
```

其中已有 `GD25Q128C`（JEDEC `0x00C84018`，容量字段 `0x8000000`，单位为 bit），但没有实测的 `0x00C86018`。

在 PDS 安装目录执行（先备份，保留原有条目）：

```bash
f=arch/vendor/pango/arch/cdt/flash_list_cd.cfl; cp -n "$f" "$f.bak" && python3 -c 'import json,sys,copy; p=sys.argv[1]; d=json.load(open(p)); a=d["GIGA"]["GD25Q"]; x=copy.deepcopy(next(v for v in a if v[0]=="GD25Q128C")); x[0]="GD25LQ128E"; x[1]="0x00C86018"; a[:]=[v for v in a if v[0]!="GD25LQ128E"]; a.append(x); open(p,"w").write(json.dumps(d,indent=4)); print(x)' "$f"
```

新增器件采用原有 GD25Q128C 的容量、SPI 模式和时序字段，仅修改名称与 JEDEC ID。其字段 `['2400','600','400','300','120000','60000','false']` 为借用值，**不是已经完整验证的 GD25LQ128E 时序定义**。只确认工具成功接受该定义。需要独立核实准确芯片型号和所有时序参数。

恢复原始数据库（如需）：

```bash
f=arch/vendor/pango/arch/cdt/flash_list_cd.cfl; cp "$f.bak" "$f"
```

## 6. SBIT -> SFC -> Flash SVF（已成功生成）

```text
led.sbit -> led_gd.sfc -> led_gd_flash.svf -> 补充初始化 -> led_gd_flash_fix.svf -> 调整等待时间 -> led_flash_final.svf
```

### 6.1 生成 SFC

```bash
echo 'cfg_gen_sfc -sbit /mnt/c/fpga/led.sbit -sbit_start_address 0x00000000 -sfc /mnt/c/fpga/led_gd.sfc -opcode 11 -device_name GD25LQ128E' > /tmp/gen_sfc.tcl; ./bin/cdt_cfg_shell -file /tmp/gen_sfc.tcl
```

`-opcode 11` 即 `0x0B`，本次使用单线、24 位地址方案；`-extra_byte` 未显式设置，沿用工具默认值，本次使用默认值的 SFC 已通过断电启动测试；其他配置模式是否需要额外字节尚未验证。

### 6.2 生成外部 Flash SVF

```bash
echo 'cfg_one_step_create_svf -device_index 0 -sbit /mnt/c/fpga/led.sbit -sfc /mnt/c/fpga/led_gd.sfc -svf_file_name /mnt/c/fpga/led_gd_flash.svf -svf_property 0x3C00070C4E -flash_id 0xC86018 -flash_start_address 0x00000000 -jtag_chain 0x00000000 -not_create_pef TRUE' > /tmp/gen_flash.tcl; ./bin/cdt_cfg_shell -file /tmp/gen_flash.tcl
```

外部 Flash 模式必须提供 `-device_index 0`；缺少时工具报 Configuration-4002。输出文件不存在并提示创建不代表生成失败，需检查最终 `successfully` 和文件内容。

`0x3C00070C4E` 中 bits 17:16 = 3（Outer Flash），19:18 = 1（1 MHz），34/35 = 1（烧录前擦除、烧录后校验），37:36 = 3（Sector 擦除）。保留其余 PDS 实验配置位。

```bash
ls -lh /mnt/c/fpga/led_gd_flash.svf; head -70 /mnt/c/fpga/led_gd_flash.svf
```

生成文件约 20 MiB，Flash ID 检查段如下：

```svf
SIR 10 TDI (150);
SDR 32 TDI (000000F9)
        TDO (18061300)
        MASK (FFFFFF00);
STATE IDLE;
STATE RESET;
```

## 7. 修复 Flash 初始化并进行无擦写检测（已通过）

原始 SVF 缺少实验所需的 Flash 初始化。在 Windows PowerShell 中生成独立修复文件，不覆盖原始输出：

```powershell
$s=Get-Content C:\fpga\led_gd_flash.svf -Raw; $s.Replace('// Write Read Flash ID Command',"SIR 10 TDI (28A);`nRUNTEST IDLE 1000 TCK 2.00E-2 SEC;`nSIR 10 TDI (14F);`nRUNTEST IDLE 1000 TCK;`n// Write Read Flash ID Command") | Set-Content -Encoding ascii C:\fpga\led_gd_flash_fix.svf
```

提取擦除前的所有指令，只用于验证 FPGA 与 Flash ID：

```powershell
$s=Get-Content C:\fpga\led_gd_flash_fix.svf -Raw; $i=$s.IndexOf('// Erase Flash Before Program'); if ($i -gt 0) {$s.Substring(0,$i) | Set-Content -Encoding ascii C:\fpga\flash_id_fix.svf} else {throw 'Erase marker not found'}
```

```powershell
.\bin\openocd.exe -f pango-ftdi.cfg -c "adapter speed 1000; reset_config none; jtag newtap pgl50g tap -irlen 10 -expected-id 0x105a1899; init; svf C:/fpga/flash_id_fix.svf; shutdown"
```

实际日志执行了 `28A`、`14F`、`150` 并正常 shutdown，无 TDO check error；确认修复序列能通过 Flash ID 校验。没有验证完整擦写操作。

## 8. 首次永久固化测试（PASS）

> 警告：下一节会擦除并覆盖原 Flash 启动程序。当前未建立可靠的完整 Flash 备份流程。如需保留出厂程序或其他数据，先停止在第 7 节，不要执行全量 SVF。只在匹配的实验板、确认允许覆盖的情况下进行。

检查擦除范围与全部 RUNTEST 等待：

```powershell
Select-String C:\fpga\led_gd_flash_fix.svf -Pattern '^//.*Erase' | Select-Object -Last 10; Get-Content C:\fpga\led_gd_flash_fix.svf | Where-Object {$_ -match '^RUNTEST'} | Group-Object | Select-Object Count,Name
```

本次输出：Sector 0 到 513，共 514 个 4 KiB 扇区，即预计覆盖 `0x000000–0x201FFF`（按顺序连续扇区计算）。每个扇区固定等待 600 ms，仅擦除等待合计 308.4 s；另有 8724 条 1.5 ms 等待、8210 条 1.6 ms 等待以及其他等待。检查自己的实际生成文件，不能直接套用本次范围。

由于数据库时序是借用值，实验将 `1.60E-03 SEC` 统一替换为 `5.00E-03 SEC` 作为保守的页编程相关等待设置。该调整不代表其他等待已经符合准确器件数据手册。

```powershell
(Get-Content C:\fpga\led_gd_flash_fix.svf -Raw).Replace('1.60E-03 SEC','5.00E-03 SEC') | Set-Content -Encoding ascii C:\fpga\led_flash_final.svf
```

实际启动的首次固化命令：

```powershell
Measure-Command { .\bin\openocd.exe -f pango-ftdi.cfg -c "adapter speed 1000; reset_config none; jtag newtap pgl50g tap -irlen 10 -expected-id 0x105a1899; init; svf C:/fpga/led_flash_final.svf -quiet; shutdown" | Out-Host; Write-Host "EXIT_CODE=$LASTEXITCODE" } | Select-Object TotalSeconds
```

`-quiet` 不逐条显示 SVF，不能用输出停顿判断具体进度。

### 8.1 首次完整下载实测结果

```text
svf processing file: "C:/fpga/led_flash_final.svf"
adapter speed: 1000 kHz
shutdown command invoked
EXIT_CODE=0

TotalSeconds
------------
 739.3391925
```

完整 SVF 执行正常退出，日志无 TDO 或其他校验错误。实际耗时 739.3391925 秒（约 12 分 19 秒），比此前估计的 6–8 分钟更长。仅扇区擦除的固定等待为 308.4 秒，约占总耗时 41.7%；剩余耗时包含其他等待、JTAG 传输、状态切换、USB 通信与工具开销，尚未单独测量。该日志证明本次 SVF 烧录流程完成。随后用户确认断电启动及 LED 功能正常；独立 Flash 读回比对仍未实施。

### 8.2 断电启动验收（PASS）

验收条件：

1. OpenOCD 完成，无 TDO/校验错误，并检查 `EXIT_CODE=0`；必要时结合最后输出确认没有提前退出。
2. 下载完成后开发板完全断电，断开 JTAG，再重新上电（启动模式应正确）。
3. KEY0 仍能控制 LED，才证明 Flash 配置可正常上电加载。

实际结果：用户完成上电验证后确认“能控制，固化好用”。本次 SFC（`-extra_byte` 沿用默认值）、修复后的 SVF 和 1 MHz FT232H/OpenOCD 流程已实现可正常启动的永久固化。此结果仅适用于本次实验板和 LED 工程，不代表所有 Flash 型号、配置模式及时序均已验证。

## 9. 后续优化方向（未验证）

- 将擦除策略由 514 个 4 KiB 扇区改为 32 个 64 KiB 块 + 2 个 4 KiB 扇区的混合方案，前提是确认擦除边界和指令。不能盲目改成整片擦除。
- 先测试 10 MHz，再考虑 15 MHz；必须同时检查 SVF 的 `FREQUENCY` 指令，因为它会改变 OpenOCD 的实际 JTAG 时钟。
- 研究 JTAG-SPI 操作，使用状态寄存器 BUSY/WIP 轮询取代大量固定延时，设置超时、检查 WEL 和读回校验；先完善可靠的只读备份。
- 在已验证的 FT232H 基础上实现独立 `pglprog` 或 OpenOCD Tcl 工具，逐步支持 `info`、`write-cram`、`read-flash`、`write-flash`、`verify`、`reboot`。这些命令是规划，不是现有可执行程序。
- 自制高速 CMSIS-DAP v2 下载器可考虑 STM32H743 + 外置 ULPI 高速 PHY，结合 SPI/DMA 和本地 JTAG 状态机。普通 GPIO DAPLink 或仅支持 USB Bulk 不保证比 FT232H 更快，实际速度需测量。当前优先完善软件，保留 FT232H。

## 10. 待补充实验结果

- [x] 首次 Flash 固化最终退出日志、总耗时：EXIT_CODE=0，739.3391925 秒。
- [x] 断电启动验证：KEY0 控制 LED 正常。
- [ ] 确认 Flash 精确型号丝印、数据手册时序、其他 SFC 配置模式的 `extra_byte` 需求。
- [ ] 可靠备份/恢复及独立读回比对。
- [ ] 优化后的块擦除、10/15 MHz 性能实测。

本文仅提交操作记录，不包含 PDS 安装文件、二进制 bitstream 或厂商数据库副本。所有路径均为实验路径，使用时按环境调整。
