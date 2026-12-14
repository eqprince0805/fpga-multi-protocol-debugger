# 基于 FPGA 的多功能协议调试器（FPGA Multi-Protocol Debugger）

> 2025 全国大学生嵌入式芯片与系统设计竞赛 · **全国三等奖**
> 平台：高云 Gowin GW5A-LV25UG324（小梅哥 ACG525 开发板）

## 项目简介

基于高云 FPGA 实现的多功能协议调试器。上位机通过 **USB 2.0 HS (CDC)** 下发指令，FPGA 内部完成命令解析与路由，实现：

- USB ↔ **UART / SPI / I²C** 协议转换（参数可配置）
- 多路 **PWM** 输出（周期 / 脉宽独立配置）
- 数字信号 **频率 / 占空比 / 高电平时间** 测量
- （完整版）ADC 触发采样、DAC/DDS 波形输出、以太网 UDP 传输、8 通道逻辑分析

## 系统架构

```
 上位机 ──USB2.0 HS──► USB SoftPHY ─► USB Device Controller ─► USB FIFO
                                                                 │ EP2 OUT
                                                                 ▼
                                                           cdc_bridge  (帧解析 / 参数配置)
                                                                 │
                    ┌──────────────┬──────────────┬──────────────┼──────────────┐
                    ▼              ▼              ▼              ▼              ▼
                  UART           SPI            I²C            PWM       signal_measure
                    └──────────────┴──────┬───────┴──────────────┴──────────────┘
                                          ▼
                                     signal_mux  ──EP2 IN──► 上位机
```

### 通信帧格式（EP2）

| 字节 | `0x55` | `0xAA` | CMD | LEN_H | LEN_L | Payload … |
|------|--------|--------|-----|-------|-------|-----------|

| CMD | 功能 | CMD | 功能 |
|-----|------|-----|------|
| `0x01` | SPI 配置（分频 / CPOL / CPHA） | `0x06` | UART 发送 |
| `0x02` | SPI 传输 | `0x07` | PWM 配置（周期 / 脉宽） |
| `0x03` | I²C 配置（100k / 400k，8/16 位寄存器地址） | `0x08` | PWM 使能 |
| `0x04` | I²C 寄存器读写 | `0x09` | PWM 频率 / 占空比测量 |
| `0x05` | UART 配置（波特率 / 校验 / 数据位 / 停止位） | | |

## 目录结构

```
project/
├── usb_refdesign.gprj            # Gowin EDA 工程文件
├── sim/TOP_tb.v                  # 顶层仿真
└── src/
    ├── TOP.v                     # 顶层：时钟、USB 子系统、外设例化
    ├── cdc_bridge.v              # USB EP2 帧解析状态机 → 各外设参数/数据
    ├── signal_mux.v              # 外设回传数据汇聚 → EP2 IN
    ├── signal_measure.v          # 频率 / 高电平时间测量
    ├── freq_measurement.v
    ├── digital_signal_measurement_top.v
    ├── i2c_control.v / i2c_bit_shift.v   # I²C 主机（寄存器读写）
    ├── spi_drive.v               # SPI 主机（CPOL/CPHA、分频可调）
    ├── pwm.v / pwm_top.v         # PWM 发生
    ├── usb_descriptor.v          # USB 描述符
    ├── usb_ref.cst / usb_ref.sdc # 引脚与时序约束
    ├── uart/  sync_fifo/         # UART、USB 包 FIFO（参考设计）
    ├── gowin_pll/  Gowin_PLL_24/ # PLL IP
    └── usb2_0_softphy/ usb_device_controller/ usb_to_multi_serial/ fixed_point_divider/
                                  # 高云 IP 配置文件（.ipc），需在 Gowin EDA 中重新生成
```

## 构建

1. 安装 Gowin EDA（V1.9.9 及以上），打开 `project/usb_refdesign.gprj`。
2. 通过 IP Core Generator 打开各 IP 目录下的 `.ipc` 文件重新生成 IP（USB 2.0 SoftPHY、USB Device Controller、USB to Multi-Serial、Fixed Point Divider）。
3. 综合、布局布线后下载到 ACG525 开发板。

## 我的工作

- 负责 **100 MHz 频率测量** 与 **ADC/DAC** 模块的 Verilog 实现
- 完成 **I²C 功能验证电路**（基于 ADC081C021 的自制测试板）的设计与调试
- 参与上位机 UI 开发与系统联调

## 说明

- 本仓库为项目**中期版本**（2025.10）的 FPGA 工程，包含 USB-CDC 协议桥、UART/SPI/I²C、PWM 与频率测量部分；**ADC/DAC 波形发生、以太网 UDP、逻辑分析仪等模块未包含在本版本中**。
- USB 子系统基于高云官方 USB 2.0 参考设计；高云 IP 网表因版权原因未上传，仅保留 `.ipc` 配置文件。
- `uart_rx.vhd` / `uart_tx.vhd` 来自 [jakubcabal/uart_for_fpga](https://github.com/jakubcabal/uart_for_fpga)（MIT License）。
