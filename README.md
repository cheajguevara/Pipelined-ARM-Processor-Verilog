
阿杰·库马尔·达什与吉特哈布代码助手合作开发了此设计，仍需进一步研究。
AJAY DASH 
🎸 ✈️ ❤️ 😴 😴

<img src="docs/figures/china_flag.svg" alt="Flag of China" width="96" height="96">

---
# **Design Prepared for Release to JP and Team**

## Linux/WSL Simulation Guidelines

The commands below are suggested workflows; they have not been run as part of
this documentation update. Run them from the repository's `sim` directory so
the testbench can find `program.hex`.

### Verilator

On Debian or Ubuntu, install Verilator and its build dependencies:

```sh
sudo apt update
sudo apt install verilator make g++
```

Build and run the existing `tb_arm` testbench:

```sh
cd /path/to/Pipelined-ARM-Processor-Verilog/sim
mkdir -p build/verilator
RTL="../rtl/adder.v ../rtl/pc.v ../rtl/mux2to1.v ../rtl/mux2to1_4.v ../rtl/mux2to1_9.v ../rtl/mux3to1_32.v ../rtl/alu.v ../rtl/condition_check.v ../rtl/status_register.v ../rtl/register_file.v ../rtl/val2_generator.v ../rtl/controller.v ../rtl/hazard_unit.v ../rtl/forwarding_unit.v ../rtl/if_id_reg.v ../rtl/id_ex_reg.v ../rtl/ex_mem_reg.v ../rtl/mem_wb_reg.v ../rtl/if_stage.v ../rtl/id_stage.v ../rtl/ex_stage.v ../rtl/sram_controller.v ../rtl/sram_model.v ../rtl/arm_core.v"
verilator --binary --timing --top-module tb_arm -Wno-fatal \
  --Mdir build/verilator $RTL ../tb/instruction_memory.v ../tb/tb_arm.v
./build/verilator/Vtb_arm
```

`--timing` is needed for the testbench's clock and delays. Existing RTL may
produce Verilator warnings; `-Wno-fatal` lets the build continue while still
printing them. This is a functional RTL simulation, not a timing-accurate
FPGA simulation.

### GTKWave

GTKWave can open VCD or FST waveform files, but `tb_arm` does not currently
write one. The commands above therefore print the testbench results but do
not produce a waveform. To view waves, use a testbench that writes a VCD/FST
file (for example with `$dumpfile` and `$dumpvars`) or an existing waveform:

```sh
gtkwave path/to/waveform.vcd
```

In WSL, GTKWave's window requires a working graphical display (such as WSLg).
Alternatively, open a VCD/FST file from Windows with a Windows GTKWave
installation.

### Cadence Xcelium

If Cadence Xcelium is installed and licensed on Linux, this is a suggested
batch-mode invocation using the same testbench and source list:

```sh
cd /path/to/Pipelined-ARM-Processor-Verilog/sim
RTL="../rtl/adder.v ../rtl/pc.v ../rtl/mux2to1.v ../rtl/mux2to1_4.v ../rtl/mux2to1_9.v ../rtl/mux3to1_32.v ../rtl/alu.v ../rtl/condition_check.v ../rtl/status_register.v ../rtl/register_file.v ../rtl/val2_generator.v ../rtl/controller.v ../rtl/hazard_unit.v ../rtl/forwarding_unit.v ../rtl/if_id_reg.v ../rtl/id_ex_reg.v ../rtl/ex_mem_reg.v ../rtl/mem_wb_reg.v ../rtl/if_stage.v ../rtl/id_stage.v ../rtl/ex_stage.v ../rtl/sram_controller.v ../rtl/sram_model.v ../rtl/arm_core.v"
xrun -64bit -access +rwc -top tb_arm $RTL \
  ../tb/instruction_memory.v ../tb/tb_arm.v
```

For interactive debug, add `-gui` to launch SimVision, if available in your
Xcelium installation. Simulator switches and GUI behavior can vary by release;
consult the installed Cadence documentation. These commands are reference
guidance only and have not been verified with Xcelium.

---

### Additional Info: UART Baud Rate & USB-to-PC Output

#### 1. UART Baud Rate (`8-N-1`)
In `rtl/uart_mmio.v`, the serial baud rate is determined by `Baud Rate = f_clk / CLKS_PER_BIT`:
- **RTL Default (`CLKS_PER_BIT = 868`)**:
  - At **100 MHz** clock: `100,000,000 / 868 ≈ 115,207` → **115200 baud**
  - At **50 MHz** clock (matching the `20.000 ns` period in `sim/arm_core_50mhz.xdc`): `50,000,000 / 868 ≈ 57,604` → **57600 baud** *(or set `CLKS_PER_BIT = 434` for **115200 baud** at 50 MHz)*
- **Simulation Override (`tb/tb_uart_c.v`)**: `CLKS_PER_BIT = 16` at 100 MHz (`10 ns` period) = **6.25 Mbaud** (used only to keep simulation fast).

#### 2. Reading UART TX on a PC via USB
Yes, a PC can receive the UART TX output via a **USB-to-UART bridge** (appearing as a COM port on Windows or `/dev/ttyUSB*` on Linux) using either of these two methods:
- <u>**Method 1 — Onboard USB-UART Bridge:**</u> Most Xilinx FPGA boards (such as Nexys A7, Arty, Basys 3, or Zynq-7000 boards with PL-wired UART) include an onboard FTDI/CP2102 USB-to-UART chip. Route `uart_mmio.tx` to the board's USB-UART pin in your `.xdc` file, connect the USB cable, and open a serial terminal (PuTTY, Tera Term, etc.) at **115200 baud, 8-N-1** (or **57600** if running at 50 MHz with `CLKS_PER_BIT = 868`).
- <u>**Method 2 — External 3.3V USB-to-TTL Adapter:**</u> Connect a 3.3V USB-to-TTL UART dongle's **RXD** pin to the FPGA PL pin assigned to `uart_mmio.tx` (plus **GND** to board ground).

#### 3. Using an AMD/Xilinx Kria KV260 Board
If **Kria KV260** (Zynq UltraScale+ MPSoC) is used:
- **Method 1 (Onboard USB-UART `J4`) will NOT work directly** with `uart_mmio.tx` in the PL, because the KV260's onboard FTDI USB-UART (`J4`) is hardwired to the **Processing System (PS) MIO pins (`MIO 36/37`)** rather than PL pins (it would require routing PL → PS via EMIO/AXI and forwarding in PS software).
- **Method 2 (External 3.3V USB-to-TTL Adapter) WILL work directly**: map `uart_mmio.tx` in `.xdc` (`LVCMOS33`) to any PL pin on the KV260's 12-pin 3.3V **PMOD connector (`J2`)** (for example, PMOD Pin 1 = `H12`) and connect your USB-to-TTL adapter's **RXD** and **GND** to it.

> **Note:** Currently `uart_mmio` is only wired in `tb/tb_uart_c.v`, not in `rtl/arm_wrapper.v`. To run on an FPGA, you will need a top-level wrapper connecting `arm_core`, instruction ROM/BRAM, data memory, and `uart_mmio` (with `tx`, `clk`, and `rst` mapped in `.xdc`).

---

<img src="docs/figures/marilyn.png" alt="Marilyn" width="160">
<img src="docs/figures/git_clone_now.gif" alt="git clone now !!" width="360">

# 5-Stage Pipelined ARM Processor in Verilog HDL
### Hardware Implementation with Dynamic Forwarding, Hazard Detection, and Multi-Cycle SRAM Controller

[![Verilog-2001](https://img.shields.io/badge/HDL-Verilog--2001-blue.svg)](https://en.wikipedia.org/wiki/Verilog)
[![EDA Tool](https://img.shields.io/badge/EDA-Xilinx%20Vivado%20%7C%20ModelSim-red.svg)](https://www.xilinx.com/products/design-tools/vivado.html)
[![FPGA Target](https://img.shields.io/badge/FPGA-Xilinx%20Zynq--7000%20(XC7Z010)-orange.svg)](https://www.xilinx.com/products/silicon-devices/soc/zynq-7000.html)
[![Synthesis](https://img.shields.io/badge/Synthesis-Vivado%20Verified-brightgreen.svg)](#fpga-implementation--synthesis-results)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

A high-performance, synthesizable **32-bit 5-Stage Pipelined RISC Processor** implementing an **ARMv4T-compatible integer instruction set** in Verilog HDL.

The core features full hardware handling of structural, data, and control hazards via a **Dynamic Operand Forwarding Unit** (zero-bubble bypassing from EX/MEM and MEM/WB stages) and a **Load-Use Hazard Detection Unit**. To interface with narrow physical memories, a multi-cycle **SRAM Controller FSM** transparently serializes 32-bit word transactions into 4 sequential 8-bit byte bursts with automated pipeline freezing. Physical implementation of the full board wrapper (`ARM_wrapper`, including the processor core, VIO core, and debouncer) on a **Xilinx Zynq-7000 SoC (XC7Z010)** uses **1,567 Slice LUTs (8.90%)**, **1,152 Slice Flip-Flops (3.27%)**, and **0.50 BRAM tiles (0.83%)**.

---

## Table of Contents
- [Architectural Highlights](#architectural-highlights)
- [System Architecture & Datapath](#system-architecture--datapath)
- [Pipeline Stage Details](#pipeline-stage-details)
  - [1. Instruction Fetch (IF)](#1-instruction-fetch-if)
  - [2. Instruction Decode & Register File (ID)](#2-instruction-decode--register-file-id)
  - [3. Execution & Arithmetic Logic Unit (EX)](#3-execution--arithmetic-logic-unit-ex)
  - [4. Memory Access & SRAM Controller (MEM)](#4-memory-access--sram-controller-mem)
  - [5. Write-Back (WB)](#5-write-back-wb)
- [Hazard Resolution & Dynamic Forwarding](#hazard-resolution--dynamic-forwarding)
- [Multi-Cycle SRAM Subsystem](#multi-cycle-sram-subsystem)
- [Empirical Benchmarks & Speedup](#empirical-benchmarks--speedup)
- [FPGA Implementation & Synthesis Results](#fpga-implementation--synthesis-results)
- [Repository Structure](#repository-structure)
- [Verification & Simulation Guide](#verification--simulation-guide)
- [Architecture Overview](#architecture-overview)

---

## Architectural Highlights

- **Classic 5-Stage RISC Pipeline**: Instruction Fetch (`IF`), Instruction Decode (`ID`), Execution (`EX`), Memory Access (`MEM`), and Write-Back (`WB`).
- **Dynamic Operand Forwarding**: Resolves Read-After-Write (RAW) data hazards across both EX/MEM and MEM/WB pipeline stages with dynamic priority routing (MEM stage prioritised over WB stage).
- **Load-Use Hazard Detection**: Detects RAW data dependencies following `LDR` instructions, automatically freezing `PC` and `IF/ID` stage registers while inserting a bubble into `ID/EX`.
- **Branch Penalty Minimization**: Branch evaluation in the `EX` stage with a 2-cycle flush mechanism clearing speculatively fetched instructions on branch taken.
- **Architectural Condition Code Evaluator**: Full support for 15 ARM condition codes (`EQ`, `NE`, `CS/HS`, `CC/LO`, `MI`, `PL`, `VS`, `VC`, `HI`, `LS`, `GE`, `LT`, `GT`, `LE`, `AL`) against `NZCV` flags.
- **Flexible Shifter Operand (Barrel Shifter)**: Supports an 8-bit immediate rotated right by `2 * rotate_imm`, and register shifts (`LSL`, `LSR`, `ASR`, `ROR`).
- **Multi-Cycle SRAM Controller**: 3-state Finite State Machine (`IDLE`, `WORK`, `DONE`) managing 4-cycle sequential byte access over an 8-bit bidirectional memory bus with `cpu_ready` handshaking.
- **Banked Register File**: 16 32-bit registers (`R0`–`R15`) featuring dual asynchronous read ports and negative-edge synchronous writing to prevent write-after-read hazards within the same clock cycle.
- **Hardware Verified**: Board-level wrapper with debounce filtering and Integrated Logic Analyzer (ILA) real-time hardware probing on Xilinx Zynq-7000 FPGA.

---

## System Architecture & Datapath

```mermaid
graph TD
    subgraph IF_STAGE ["1. Instruction Fetch (IF)"]
        PC["Program Counter (PC)"] -->|PC Address| IMEM["Instruction Memory"]
        PC -->|PC| ADD1["Adder (PC + 1)"]
        ADD1 -->|PC+1| MUX_PC{"PC MUX"}
        BR_TARGET["Branch Target Address"] -->|Branch Address| MUX_PC
        MUX_PC -->|Next PC| PC
    end

    subgraph ID_STAGE ["2. Instruction Decode (ID)"]
        IF_ID_REG["IF/ID Pipeline Register"] -->|Instruction| CTRL["Control Unit"]
        IF_ID_REG -->|Rn, Rm, Rd| RF["16x32 Register File"]
        IF_ID_REG -->|Condition Field| COND_CHK["Condition Evaluator"]
        CTRL -->|Micro-ops| BUBBLE_MUX{"Bubble MUX"}
        COND_CHK -->|Condition Met| BUBBLE_MUX
    end

    subgraph EX_STAGE ["3. Execution (EX)"]
        ID_EX_REG["ID/EX Pipeline Register"] -->|Val Rn| FWD_MUX_A{"Forward MUX A"}
        ID_EX_REG -->|Val Rm| FWD_MUX_B{"Forward MUX B"}
        FWD_MUX_B --> VAL2_GEN["Val2 / Shifter Generator"]
        FWD_MUX_A --> ALU["32-bit ALU"]
        VAL2_GEN --> ALU
        ALU -->|NZCV Flags| SR["Status Register"]
        ID_EX_REG -->|PC, Signed Imm24| BR_ADD["Branch Adder"]
        BR_ADD -->|Branch Target| BR_TARGET
    end

    subgraph MEM_STAGE ["4. Memory Access (MEM)"]
        EX_MEM_REG["EX/MEM Pipeline Register"] -->|Address, Write Data| SRAM_CTRL["SRAM Controller FSM"]
        SRAM_CTRL <-->|8-bit DataIO| SRAM_CHIP["2KB External SRAM"]
        SRAM_CTRL -->|cpu_ready| HAZARD_UNIT["Hazard Detection Unit"]
    end

    subgraph WB_STAGE ["5. Write-Back (WB)"]
        MEM_WB_REG["MEM/WB Pipeline Register"] -->|ALU Result, Mem Read Val| WB_MUX{"WB MUX"}
        WB_MUX -->|Write-Back Data| RF
    end

    FWD_UNIT["Forwarding Unit"] -.->|sel_src1| FWD_MUX_A
    FWD_UNIT -.->|sel_src2| FWD_MUX_B
    EX_MEM_REG -.->|Forward from MEM| FWD_UNIT
    MEM_WB_REG -.->|Forward from WB| FWD_UNIT

    HAZARD_UNIT -.->|Freeze PC & IF/ID| IF_STAGE
    HAZARD_UNIT -.->|Inject Bubble| ID_STAGE
```

<p align="center">
  <img src="docs/figures/arm_architecture_overview.png" alt="ARM Architecture Overview" width="85%"><br>
  <em>Figure 1: Complete 5-Stage Pipelined ARM Processor Datapath with Forwarding and Hazard Detection.</em>
</p>

---

## Pipeline Stage Details

### 1. Instruction Fetch (IF)
- **Program Counter (`pc.v`)**: 32-bit synchronous register with asynchronous active-high reset and freeze control.
- **PC Increment Adder (`adder.v`)**: Adds `32'd1` each cycle (word-aligned addressing in local memory model).
- **Branch Multiplexer (`mux2to1.v`)**: Selects between sequential `PC + 1` and the branch target address computed in the `EX` stage.
- **Pipeline Freeze Support**: Holds the current PC value unconditionally whenever `hazard_detected` or `~sram_ready` is asserted.

<p align="center">
  <img src="docs/figures/if_stage_waveform.png" alt="IF Stage Waveform" width="85%"><br>
  <em>Figure 2: Cycle-accurate simulation of the IF stage showing sequential PC increments and branch redirection.</em>
</p>

---

### 2. Instruction Decode & Register File (ID)
- **Control Unit (`controller.v`)**: Decodes 4-bit Opcode, 2-bit Mode, and S-bit to emit 9-bit execution and pipeline control words (`wb_en`, `mem_r_en`, `mem_w_en`, `b`, `s_out`, `exe_cmd`).
- **Banked Register File (`register_file.v`)**: A 16-register, 32-bit register array (`R0`–`R15`). Writes occur on `negedge clk` while reads are asynchronous (`assign reg1 = rf[src1]`), eliminating intra-cycle RAW structural races.
- **Condition Evaluator (`condition_check.v`)**: Asserts `cond_met` based on active status flags (`Z`, `C`, `N`, `V`). If the condition fails, the instruction is converted into a pipeline `NOP` via bubble injection.
- **Second Source Selector (`mux2to1_4.v`)**: Selects register index $R_m$ (`Inst[3:0]`) for data-processing operations, or register index $R_d$ (`Inst[15:12]`) for store operations (`STR`), since $R_d$ serves as the data source to be written to memory.

<p align="center">
  <img src="docs/figures/id_stage_waveform_1.png" alt="ID Stage Waveform" width="85%"><br>
  <em>Figure 3: Instruction Decode simulation displaying operand decoding, RF readouts, and condition evaluation.</em>
</p>

---

### 3. Execution & Arithmetic Logic Unit (EX)
- **32-bit ALU (`alu.v`)**: Supports arithmetic (`ADD`, `ADC`, `SUB`, `SBC`), logical (`AND`, `ORR`, `EOR`, `MOV`, `MVN`), and comparison operations (`CMP`, `TST`). Computes condition flags:
  - **Zero (`Z`)**: Set when `alu_res == 0`.
  - **Negative (`N`)**: The most significant result bit, `alu_res[31]`.
  - **Carry (`C`)**: The carry output of addition or subtraction.
  - **Overflow (`V`)**: Indicates signed overflow in arithmetic operations.
- **Val2 Generator (`val2_generator.v`)**: Implements flexible shifter operand hardware:
  - Immediate mode (`I=1`): 8-bit immediate rotated right by `2 * rotate_imm`.
  - Memory offset mode: 12-bit immediate zero-extended.
  - Register shift mode (`I=0`): `LSL` (00), `LSR` (01), `ASR` (10, using `$signed`), `ROR` (11).
- **Branch Target Adder (`adder.v`)**: Computes `branch target = PC + sign-extended Imm24`.

<p align="center">
  <img src="docs/figures/exe_stage_waveform.png" alt="EXE Stage Waveform" width="85%"><br>
  <em>Figure 4: Execution stage waveform showing 32-bit ALU computations, shifter operand generation, and status flag updates.</em>
</p>

---

### 4. Memory Access & SRAM Controller (MEM)
- **SRAM Controller FSM (`sram_controller.v`)**: Multi-cycle memory interface connecting the 32-bit CPU bus to an external 8-bit byte-addressable SRAM.
- **Pipeline Handshake**: While the 4-byte memory transfer is ongoing, the controller deasserts `cpu_ready`, halting the entire pipeline (`freeze_all_stages = ~cpu_ready`).

<p align="center">
  <img src="docs/figures/sram_architecture_diagram.png" alt="SRAM Architecture Diagram" width="85%"><br>
  <em>Figure 5: ARM processor core interfaced with the multi-cycle SRAM Controller and physical 8-bit memory chip.</em>
</p>

---

### 5. Write-Back (WB)
- **Result Multiplexer (`mux2to1.v`)**: Selects between the registered ALU execution result (`alu_result_wb`) and the loaded memory data (`mem_read_val_wb`) guided by `mem_r_en_wb`.
- The selected word is routed back to the Register File write port and simultaneously made available to the Forwarding Unit.

---

## Hazard Resolution & Dynamic Forwarding

### 1. Dynamic Forwarding Unit (`forwarding_unit.v`)
Without operand forwarding, any Read-After-Write (RAW) data dependency requires 2 stall cycles until the result is written back to the Register File. The Dynamic Forwarding Unit monitors stage registers and dynamically routes calculated values directly to ALU inputs:

For each source (`src1` and `src2`), the forwarding selector uses the first
matching rule:

| Priority | Condition | Selector | Source |
| :--- | :--- | :--- | :--- |
| 1 | Forwarding enabled, `wb_en_mem` and `dest_mem == src` | `2'b01` | MEM stage |
| 2 | Forwarding enabled, `wb_en_wb` and `dest_wb == src` | `2'b10` | WB stage |
| 3 | Otherwise | `2'b00` | Register file |

### 2. Load-Use Hazard Detection Unit (`hazard_unit.v`)
Because memory read data is only available at the conclusion of the `MEM` stage, an instruction immediately following an `LDR` that consumes the loaded register cannot be satisfied by forwarding alone. In this case:
1. The Hazard Detection Unit asserts `hazard_detected = 1'b1`.
2. `PC` and `IF/ID` registers are frozen for 1 cycle.
3. A `NOP` bubble is inserted into the `ID/EX` stage.
4. On the subsequent cycle, the loaded value is forwarded from `MEM` stage to `EX` stage with zero additional penalty.

<p align="center">
  <img src="docs/figures/forwarding_unit_waveform.png" alt="Forwarding Waveform" width="85%"><br>
  <em>Figure 6: Waveform comparison verifying zero-stall dynamic operand bypassing from MEM and WB stages into the ALU.</em>
</p>

---

## Multi-Cycle SRAM Subsystem

The SRAM memory controller serializes 32-bit word accesses across an 8-bit external bus utilizing a 3-state Finite State Machine:

<p align="center">
  <img src="docs/figures/sram_fsm_state_diagram.jpeg" alt="SRAM FSM State Diagram" width="55%"><br>
  <em>Figure 7: Finite State Machine transition diagram for the multi-cycle SRAM controller.</em>
</p>

1. **`IDLE` (State `2'd0`)**: `cpu_ready = 1`. When `cpu_mem_read` or `cpu_mem_write` is asserted, transitions to `WORK` and deasserts `cpu_ready = 0`.
2. **`WORK` (State `2'd1`)**: Steps a 2-bit counter from `0` to `3`:
   - **Store (`STR`)**: Asserts `sram_we_n = 0`, sequentially placing `cpu_wdata[7:0]`, `[15:8]`, `[23:16]`, and `[31:24]` on `sram_data` while incrementing `sram_addr`.
   - **Load (`LDR`)**: Asserts `sram_oe_n = 0`, reading 4 consecutive bytes from `sram_data` into internal latch registers.
   - When `counter == 3`, transitions to `DONE`.
3. **`DONE` (State `2'd2`)**: Re-asserts `cpu_ready = 1`, presents the assembled 32-bit word `cpu_rdata = {sram_data, read_data_temp[23:0]}` to the processor datapath, and transitions back to `IDLE`.

---

## Empirical Benchmarks & Speedup

The processor was rigorously benchmarked using a standard 47-instruction verification program testing arithmetic operations, load-use hazards, branch loops, and multi-cycle memory transfers:

| Architectural Configuration | Clock Cycles ($T_{\text{clk}}=10\text{ ns}$) | Total Execution Time | Average CPI | Speedup from Forwarding |
| :--- | :---: | :---: | :---: | :---: |
| **Ideal Memory (No Forwarding)** | 292 | 2,920 ns | 6.213 | Baseline |
| **Ideal Memory (With Forwarding)** | **200** | **2,000 ns** | **4.255** | **+31.51%** |
| **Multi-Cycle SRAM (No Forwarding)** | 529 | 5,290 ns | 11.255 | Baseline |
| **Multi-Cycle SRAM (With Forwarding)** | **437** | **4,370 ns** | **9.298** | **+17.39%** |

- **Ideal memory cycle reduction**: (292 - 200) / 292 = **31.51%**.
- **SRAM cycle reduction**: (529 - 437) / 529 = **17.39%**.

<p align="center">
  <img src="docs/figures/sram_waveform_forwarding.png" alt="SRAM Waveform with Forwarding" width="49%">
  <img src="docs/figures/sram_waveform_no_forwarding.png" alt="SRAM Waveform without Forwarding" width="49%"><br>
  <em>Figure 8: Comparative simulation waveforms with SRAM: (Left) Forwarding Enabled (437 cycles); (Right) Forwarding Disabled (529 cycles).</em>
</p>

---

## FPGA Implementation & Synthesis Results

### Artix-7 core synthesis

The repeatable synthesis flow targets `xc7a100tcsg324-1`, the part used by the
referenced project. Confirm that package and speed grade match your board. It
synthesizes `arm_core` as the top with `ARM_COMPATIBLE=1`, `IRQ_SUPPORT=1`,
and a 20 ns (50 MHz) clock constraint. This is a core-only synthesis, not a
complete SoC. The separate interrupt controller, instruction memory and UART
are not included. The current `arm_wrapper` has an undriven instruction input
and does not provide a usable complete system.

From Windows PowerShell, with Vivado installed at the shown path:

```powershell
$root = 'F:\ARM_EXP\Pipelined-ARM-Processor-Verilog'
New-Item -ItemType Directory -Force (Join-Path $root 'sim\build\synth') | Out-Null
Push-Location (Join-Path $root 'sim\build\synth')
& 'C:\Xilinx\2025.1\Vivado\bin\vivado.bat' -mode batch -notrace `
    -source (Join-Path $root 'sim\run_synth.tcl') -log vivado.log -journal vivado.jou
$synthExit = $LASTEXITCODE
Pop-Location
if ($synthExit -ne 0) { throw "Vivado synthesis failed: $synthExit" }
```

The script writes a synthesized checkpoint, utilization and timing reports, and
the Vivado log to `sim\build\synth\`, which is ignored by Git. It checks that
the design retains registers and all eight bidirectional SRAM I/O buffers.
Full top-level synthesis is used because out-of-context synthesis converted the
SRAM tristates to logic with critical warnings. The SRAM controller uses only
address bits `[10:0]` in this configuration, so higher addresses alias; a real
SoC needs appropriate decoding and memory interfaces.

With Vivado 2025.1, the synthesized core used 1,494 LUTs (2.36%), 1,075
flip-flops (0.85%), 91 I/O pins and no block RAM or DSPs. The estimated setup
WNS was +3.282 ns for the specified 50 MHz clock. This is **pre-placement and
pre-routing**, not board timing closure: 43 input and 55 output ports have no
I/O delay constraints. No board pin assignments, implementation, bitstream,
post-route timing simulation or hardware test are included.

### Post-synthesis functional simulation

The following Windows PowerShell command re-synthesizes the core, exports a
functional netlist, rebuilds the UART C firmware with Keil ARM Compiler 5, runs
the UART RTL test in Questa, and then runs three post-synthesis tests in Vivado
XSim:

```powershell
Set-Location 'F:\ARM_EXP\Pipelined-ARM-Processor-Verilog'
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\sim\run_post_synth.ps1
```

The script defaults to `C:\Xilinx\2025.1\Vivado\bin` and
`C:\Keil_v5\ARM\ARMCC\bin`; override them with `-VivadoBin` and `-ArmBin`
if necessary. Python and the Questa command-line tools must also be on PATH.
Logs are in `sim\build\post_synth\`, and the generated netlist and checkpoint
are in `sim\build\synth\`.

- UART: the same C firmware runs on the synthesized core and the test decodes
  `OK\n` from the UART TX line, including busy polling.
- IRQ: a small ARM instruction program checks interruption during an SRAM
  write, the IRQ-banked SP and LR, restoration of the Z flag, return to main
  execution, and a held level interrupt retriggering. The test runs with
  forwarding both enabled and disabled.

Only the core is synthesized; the UART, SRAM model, instruction ROM, and IRQ
controller are RTL/testbench models. The tests use a 10 ns simulated clock and
the Xilinx functional primitive models, with reset held past global startup.
No SDF or routing delays are applied, so this does **not** establish 100 MHz
operation or timing closure. IRQ-disabled configuration and full ARM exception
behavior are not tested by this netlist.

### Historical Zynq-7000 results

The processor and FPGA debugging wrapper (`ARM_wrapper`, instantiating `ARM_inst`, Xilinx Virtual Input/Output `vio_0`, and pushbutton `deb_inst`) were synthesized and implemented in **Xilinx Vivado** targeting the **Xilinx Zynq-7000 SoC (`xc7z010`)**.

### Hardware Utilization Summary (`ARM_wrapper`)

| Resource Type | `ARM_inst` (Core) | `VIO (vio_0)` | `deb_inst` | Total (`ARM_wrapper`) | Available | Utilization (%) |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| **Slice LUTs** | 1,458 | 102 | 7 | **1,567** | 17,600 | **8.90%** |
| **Slice Registers (FF)** | 904 | 231 | 17 | **1,152** | 35,200 | **3.27%** |
| **Block RAM Tile (BRAM)** | 0.500 | 0 | 0 | **0.50** | 60 | **0.83%** |
| **I/O Pins** | - | - | - | **2** | 100 | **2.00%** |

<p align="center">
  <img src="docs/figures/vivado_utilization_summary.png" alt="Vivado Utilization Chart" width="80%"><br>
  <em>Figure 9: Post-implementation hardware utilization on Xilinx Zynq-7000 FPGA (8.90% LUT, 3.27% FF, 0.83% BRAM, 2.00% IO).</em>
</p>

### Synthesis & Hardware Verification Notes
- **Simulation Clocking**: Cycle-accurate ModelSim verification executes the 47-instruction test program with a 10 ns clock period (100 MHz testbench clock).
- **On-Board Bring-Up**: Physical board bring-up pairs `debouncer.v` pushbutton conditioning with Xilinx `VIO` probes on Zynq-7000.

<p align="center">
  <img src="docs/figures/vivado_synthesized_device.png" alt="Synthesized Device View" width="49%">
  <img src="docs/figures/vivado_schematic_netlist.png" alt="Vivado Netlist View" width="49%"><br>
  <em>Figure 10: (Left) Device floorplan mapping on Zynq-7000; (Right) Synthesized gate-level netlist schematic.</em>
</p>

---

## Repository Structure

```text
Pipelined-ARM-Processor-Verilog/
├── rtl/                         # Synthesizable Verilog HDL source files
│   ├── adder.v                  # 32-bit ripple/carry adder for PC & branch target
│   ├── alu.v                    # 32-bit ALU supporting ARM arithmetic, logic, and CMP
│   ├── arm_core.v               # Top-level ARM 5-stage pipelined processor core
│   ├── arm_wrapper.v            # Board-level wrapper for FPGA synthesis with debouncer
│   ├── condition_check.v        # Evaluator for 15 ARM condition codes against NZCV
│   ├── controller.v             # Main instruction opcode and mode decoder
│   ├── debouncer.v              # Digital pushbutton debouncer for board clock/reset
│   ├── ex_mem_reg.v             # EX/MEM stage pipeline register
│   ├── ex_stage.v               # Execution stage (ALU, Val2 generator, status register)
│   ├── forwarding_unit.v        # Dynamic operand forwarding bypass unit (MEM & WB to EX)
│   ├── hazard_unit.v            # RAW Load-Use hazard detection and pipeline freeze unit
│   ├── id_ex_reg.v              # ID/EX stage pipeline register with flush/bubble support
│   ├── id_stage.v               # Instruction Decode stage (RF, controller, condition check)
│   ├── if_id_reg.v              # IF/ID stage pipeline register with freeze/flush
│   ├── if_stage.v               # Instruction Fetch stage (PC register, PC+1 adder, branch mux)
│   ├── irq_controller.v         # Standalone ten-source Wishbone IRQ concentrator
│   ├── mem_stage.v              # Memory stage interface
│   ├── mem_wb_reg.v             # MEM/WB stage pipeline register
│   ├── mux2to1.v                # Parameterized 2-to-1 multiplexer
│   ├── mux2to1_4.v              # 4-bit 2-to-1 multiplexer for register addresses
│   ├── mux2to1_9.v              # 9-bit 2-to-1 multiplexer for control bubble injection
│   ├── mux3to1_32.v             # 32-bit 3-to-1 multiplexer for operand forwarding
│   ├── pc.v                     # 32-bit Program Counter register with freeze enable
│   ├── register_file.v          # 16x32-bit banked register file with negedge synchronous write
│   ├── sram_controller.v        # 3-state FSM multi-cycle SRAM memory controller
│   ├── sram_model.v             # Behavioral 2KB byte-addressable SRAM chip model
│   ├── status_register.v        # 4-bit architectural condition flag register (NZCV)
│   ├── uart_mmio.v              # Memory-mapped UART transmitter
│   ├── val2_generator.v         # Shifter operand & 32-bit rotated immediate generator
│   └── wb_stage.v               # Write-back multiplexer stage
├── tb/                          # Verification testbench suites
│   ├── instruction_memory.v     # Behavioral ROM preloaded with test machine code
│   ├── tb_arm.v                 # Top-level self-checking processor testbench with CPI counters
│   ├── tb_controller.v          # Standalone control unit verification testbench
│   ├── tb_arm_irq.v             # Core IRQ entry and return integration test
│   ├── tb_arm_irq_branch_stall.v# IRQ with a branch held by an SRAM stall
│   ├── tb_irq_controller.v      # Interrupt concentrator unit test
│   ├── tb_riscv_address_map.v   # Test of external RISC-V SoC address decoder
│   ├── tb_sram.v                # Standalone SRAM controller multi-cycle verification testbench
│   ├── tb_uart_c.v              # Self-checking C firmware and UART simulation
│   ├── tb_uart_mmio.v           # UART transmitter overrun test
│   └── program.hex              # Benchmark machine code program in Verilog memory format
├── sim/                         # Simulation automation scripts and waveforms
│   ├── firmware/                # UART C source and Keil scatter file
│   ├── program.coe              # Xilinx coefficient file for Block RAM initialization
│   ├── program.hex              # Machine code instructions for simulation
│   ├── run_modelsim.tcl         # Automated compilation and execution script for ModelSim/Questa
│   ├── run_uart.py              # Keil firmware build and UART simulation runner
│   ├── run_vivado.tcl           # Batch-mode simulation script for Vivado XSim
│   └── waveform.wcfg            # Vivado waveform signal display configuration
├── docs/                        # Architectural documentation and reports
│   ├── figures/                 # 34 high-resolution schematics, waveforms, and FPGA charts
│   ├── IEEE_Report.tex          # Academic paper in IEEEtran conference format
│   └── CA_Lab_Report_English.pdf# Archival laboratory technical report (English)
├── .gitignore                   # Vivado and ModelSim build artifact exclusions
├── LICENSE                      # MIT Open-Source License
└── README.md                    # Comprehensive English documentation
```

---

## Verification & Simulation Guide

### Prerequisites
- **ModelSim / QuestaSim** (v10.4+) OR **Xilinx Vivado** (2018.3 or newer).

### 1. Running ModelSim / QuestaSim
Open ModelSim, navigate to the `sim/` directory, and execute:
```tcl
cd sim
do run_modelsim.tcl
```
The script compiles the RTL and testbench, loads `sim/program.hex`, runs for
6,000 ns, and adds datapath signals to the waveform viewer.

The report is printed at 6,030 ns (after 30 ns of reset). Run an additional
`run 30 ns` after the script to see it. The reported instruction count is a
fixed testbench value, not a measured retirement count.

### C UART smoke test (Keil + Questa or WSL Verilator)

The example builds `sim/firmware/uart.c` in ARM state with Keil ARM Compiler 5,
links it using `sim/firmware/uart.sct`, converts the little-endian image into
the ROM's 32-bit binary-text format, and checks the serial output `OK\n`.
From Windows PowerShell, with Python and Questa on `PATH`:

```powershell
py -3.12 sim\run_uart.py --simulator questa
py -3.12 sim\run_uart.py --simulator verilator
```

The second command requires WSL with Verilator, GNU make, and a C++ compiler.
Both commands use `C:\Keil_v5\ARM\ARMCC\bin` by default; pass
`--arm-bin C:\path\to\ARMCC\bin` to use another ARM Compiler 5 installation.
Both commands run from **Windows**: even the Verilator option uses the Windows
Keil tools to build the firmware, then invokes Verilator in WSL. Generated
files go into `sim/build/uart/`, which is ignored by Git.

#### From C to the instruction ROM

The runner executes these steps:

1. **Compile:** `armcc --cpu 4T --arm -O2 -c` compiles `uart.c` to the ARM
   object file `uart.o`.
2. **Link:** `armlink` uses `uart.sct` to place the read-only code at byte
   address `0x00000000`, sets `uart_start` as the entry point, and produces
   `uart.axf` (an ELF image) and `uart.map`. The scatter file reserves up to
   `0x1000` bytes of instruction ROM; it does not define or initialize C data,
   BSS, or a stack for this example.
3. **Extract:** `fromelf --bin` extracts the linked image to `uart.bin`.
4. **Convert:** the runner reads each group of four bytes as a little-endian
   32-bit word and writes 32 binary digits per line to `uart_program.hex`. For
   example, the bytes `00 00 a0 e3` form ARM instruction `0xe3a00000` and
   become `11100011101000000000000000000000`. The runner rejects empty,
   unaligned, or larger-than-4096-byte images. Despite its `.hex` name, this
   file contains **binary text**, not hexadecimal, Intel HEX, or a raw binary.

To inspect or repeat the Keil steps manually from the project root:

```powershell
New-Item -ItemType Directory -Force sim\build\uart | Out-Null
$arm = 'C:\Keil_v5\ARM\ARMCC\bin'
$source = (Resolve-Path sim\firmware\uart.c).Path
$scatter = (Resolve-Path sim\firmware\uart.sct).Path
Push-Location sim\build\uart
& "$arm\armcc.exe" --cpu 4T --arm -O2 -c $source -o uart.o
& "$arm\armlink.exe" --scatter $scatter --entry uart_start --map --list uart.map uart.o -o uart.axf
& "$arm\fromelf.exe" --bin --output uart.bin uart.axf
& "$arm\fromelf.exe" --text -c uart.axf  # inspect the ARM disassembly
Pop-Location
```

These commands produce the ELF, map and binary; the `run_uart.py` command above
also converts the binary into `uart_program.hex` and runs the simulation.

#### ROM loading, boot, and serial output

1. The runner starts the simulator with `sim/build/uart/` as its working
   directory. At simulation time zero, `tb/instruction_memory.v` clears its
   1024-word array and calls `$readmemb(INIT_FILE, rom)` to preload
   `uart_program.hex`. This is a simulation-time ROM initialization (a
   backdoor preload), not a CPU bus transaction. It uses **`$readmemb`**, not
   `$readmemh`; the simulator does not load the ELF or binary directly.
2. `tb/tb_uart_c.v` holds reset until 31 ns. The PC resets to word index zero;
   the first ROM word is therefore the instruction linked at byte address
   zero. The internal fetch PC increments by one word per instruction; branch
   displacements in the ARM-compatible mode account for the ARM PC offset.
3. The processor executes the generated ARM instructions. `uart.c` polls the
   UART ready bit, writes `O`, `K`, and newline, then loops forever. The
   testbench detects each start bit, samples the serial TX line, checks the
   received bytes, and prints the **decoded UART output**, followed by a
   pass message. The program itself does not have a console or `printf`.

Expected output (Questa prefixes its transcript lines with `#`):

```text
UART TX: OK
PASS: ARM C firmware transmitted OK\n, including busy polling
```

If a byte is incorrect, the transmitter overruns, or the test times out, the
test fails. Questa output is also saved in `sim/build/uart/uart-transcript.log`.

The testbench instantiates `arm_core` with `ARM_COMPATIBLE=1`, a 2 KiB SRAM,
and `uart_mmio`. CPU data addresses are byte addresses in this mode. The UART
occupies `0x1fc` through `0x1ff`: a 32-bit read at `0x1fc` returns TX-ready
in bit 0; a 32-bit write sends its low byte. Firmware must poll ready before
each write. A write while busy is discarded and latches the `overrun` output.
The UART sends 8-N-1, with `CLKS_PER_BIT=868` by default (approximately
115200 baud at 100 MHz); the 100 MHz test clock uses 16 clocks per bit
(6.25 Mbaud) to keep simulation short.

This is a **restricted C smoke test**, not full ARM or general C support.
`ARM_COMPATIBLE=1` adds the positive immediate pre-indexed word LDR/STR form,
ARM-style branch displacement, and forwarding of pending status flags to the
existing subset; it does not add
Thumb, branch-and-link, PC-relative literals, or a C runtime. The program
uses no stack, initialized data, or function calls. The instruction ROM is
word-indexed internally; CPU data addresses use only the low 11 bits and wrap.
The UART is connected in the simulation testbench, not the existing FPGA
wrapper; board-level integration and pin constraints are still needed.
The default core mode remains the legacy mode.

### Experimental ARM IRQ path

The core has an **opt-in, limited IRQ implementation**:
instantiate `arm_core` with `ARM_COMPATIBLE=1` and `IRQ_SUPPORT=1`, connect
the active-high `irq` input, and optionally observe `irq_active`. With the
default `IRQ_SUPPORT=0`, existing behavior is preserved and `irq_active` is
low. The core synchronizes the input through two flip-flops; a source must
hold the interrupt high until serviced rather than send a short pulse.

On an interrupt, the core finishes older pipeline and SRAM operations, saves
the interrupted Z/C/N/V flags, banks IRQ R13 and R14, and fetches the IRQ
vector at byte address `0x18` (word index 6). IRQ R14 receives the byte
address of the next instruction plus four. The handler returns using the
ARM instruction `SUBS pc, lr, #4`; this restores the saved flags and resumes
the interrupted instruction stream. Further IRQ entry is blocked during the
handler. If the level is still high after return, it can trigger again.

This is **not a complete ARM exception architecture**: there is no CPSR or
SPSR register access, software-controlled CPSR interrupt mask, FIQ, full mode
switching, nested interrupts, or general exception support. IRQs are enabled
after reset when the parameter is enabled, so use the external interrupt
controller's mask to control them. The IRQ stack pointer is banked but must
be initialized by software; the handler must save and restore any shared
registers it modifies and clear the interrupt source. Only the exact
`SUBS pc, lr, #4` return form is implemented. The core's data bus and
instruction fetch still do not match the RISC-V SoC's Wishbone and
acknowledged instruction interfaces; this is not yet a drop-in SoC core.

`tb/tb_arm_irq.v` connects the IRQ controller directly to the core and tests
entry and return during SRAM activity, flag restoration, banked registers,
branch-loop resumption, and repeated level-triggered interrupts.
`tb/tb_arm_irq_branch_stall.v` tests an IRQ while an older store stalls a
branch in the execute stage.

### Standalone interrupt controller prototype

`rtl/irq_controller.v` is a **standalone, not yet integrated** ten-source
interrupt concentrator. It accepts synchronous active-high level inputs,
masks them individually, and asserts `irq` when any enabled source is high.
The lowest numbered pending source has priority. It has a 32-bit Wishbone
register interface with no stall and a registered response; `wb_addr` is the
byte offset within a 16-byte decoded window. The SoC must decode the window,
provide clock-domain synchronization if needed, and clear the interrupt at
its source. Mask bits reset to zero.

| Offset | Register | Meaning |
| --- | --- | --- |
| `0x0` | enable | Read/write: bits 9:0 enable individual inputs; honors byte select |
| `0x4` | pending | Read: enabled active inputs in bits 9:0 |
| `0x8` | priority | Read: bit 4 is valid; bits 3:0 contain the lowest pending index, or `0xf` if none |
| `0xc` | sources | Read: unmasked input levels in bits 9:0 |

Unaligned accesses assert `wb_err` rather than `wb_ack`. The existing RISC-V
SoC's data bus has no error input, so an integration must explicitly handle
that mismatch. Its external interrupt is tied low, while timer and software
interrupts are separate signals. A 10-input integration could assign them
to two inputs, leaving eight others; this mapping is not wired yet. Its
existing decoder also does not route an IRQ-controller window.

To run the standalone test with Questa from the project root:

```powershell
New-Item -ItemType Directory -Force sim\build\irq | Out-Null
Push-Location sim\build\irq
vmap -c
vlib work
vmap work work
vlog ..\..\..\rtl\irq_controller.v ..\..\..\tb\tb_irq_controller.v
vsim -c work.tb_irq_controller -do "run -all; quit -f"
$rtl = Get-ChildItem ..\..\..\rtl\*.v | ForEach-Object { $_.FullName }
vlog $rtl ..\..\..\tb\tb_arm_irq.v
vsim -c work.tb_arm_irq -do "run -all; quit -f"
vlog $rtl ..\..\..\tb\tb_arm_irq_branch_stall.v
vsim -c work.tb_arm_irq_branch_stall -do "run -all; quit -f"
vlog F:\ARM_EXP\RISC-V\test\rv32i_soc.v ..\..\..\tb\tb_riscv_address_map.v
vsim -c work.tb_riscv_address_map -do "run -all; quit -f"
Pop-Location
```

The second test requires the separate RISC-V project; adjust its path if
needed. It exercises its actual `memory_wrapper` decoder with stub responses,
not the ARM core or the IRQ controller connected to that decoder. It checks
the RAM, CLINT, UART, I2C and GPIO range boundaries, a DDR address, and a
candidate IRQ window at `0x80000140`–`0x8000014f`. All four candidate IRQ
register addresses currently select **no device and receive no ACK**.
The RISC-V decoder must be extended before that window can be used; its
current peripheral selection also considers only the top address bits and
low 12 bits, so address aliases must be accounted for during integration.

The controller is connected to the core only in the IRQ integration
testbench; the example FPGA wrapper and the RISC-V SoC are not wired to it.
Do not treat the standalone controller or decoder tests as proof of SoC
interrupt operation.

### 2. Running Xilinx Vivado Simulation (Batch Mode)
From a terminal or PowerShell in the `sim/` directory:
```bash
cd sim
vivado -mode batch -source run_vivado.tcl
```

### 3. Toggling Forwarding vs. Stalling Comparison
In `tb/tb_arm.v`, adjust line 62:
```verilog
forwarding_en = 1; // 1 = Dynamic Forwarding Enabled (200 cycles / 437 cycles)
                   // 0 = Stalling Only (292 cycles / 529 cycles)
```

---

## Architecture Overview

### Five-Stage Pipelined ARM Processor in Verilog HDL

This repository contains the design, cycle-accurate verification, and physical
implementation of a 32-bit, five-stage pipelined processor implementing an
ARMv4T-compatible instruction subset.

#### Technical Highlights

1. **Five-stage RISC pipeline**: Instruction fetch (`IF`), decode and register
   read (`ID`), execution (`EX`), memory access (`MEM`), and write-back (`WB`).
2. **Dynamic forwarding**: Forwards results from EX/MEM and MEM/WB to ALU
   inputs to resolve read-after-write data hazards.
3. **Hazard detection**: Detects load-use dependencies, freezes the pipeline
   for one cycle, and inserts a NOP bubble.
4. **Multi-cycle SRAM controller**: Uses a three-state FSM to split 32-bit
   accesses into four bytes on an 8-bit bus, with handshaking and pipeline
   freezing.
5. **Banked 16-by-32-bit register file**: Provides two asynchronous read ports
   and falling-edge writes.
6. **ARM condition evaluation**: Evaluates 15 condition codes using the
   `Z`, `C`, `N`, and `V` status flags.

#### Reported Simulation Benchmarks (47 Instructions)

- **Ideal single-cycle memory, without forwarding**: 292 cycles ($\text{CPI} = 6.213$)
- **Ideal single-cycle memory, with forwarding**: 200 cycles ($\text{CPI} = 4.255$); 31.51% cycle reduction
- **Multi-cycle SRAM, without forwarding**: 529 cycles ($\text{CPI} = 11.255$)
- **Multi-cycle SRAM, with forwarding**: 437 cycles ($\text{CPI} = 9.298$); 17.39% cycle reduction

#### Historical FPGA Results (Xilinx Zynq-7000, `ARM_wrapper`)

- **Slice LUTs**: 1,567 of 17,600 (8.90%): 1,458 for `ARM_inst`, 102 for `VIO`, and 7 for `deb_inst`.
- **Slice registers**: 1,152 of 35,200 (3.27%): 904 for `ARM_inst`, 231 for `VIO`, and 17 for `deb_inst`.
- **Block RAM**: 0.50 of 60 tiles (0.83%), attributed to `ARM_inst`.
- **I/O pins**: 2 of 100 (2.00%).

---

