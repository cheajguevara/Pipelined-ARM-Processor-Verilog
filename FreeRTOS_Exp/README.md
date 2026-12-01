# FreeRTOS on 5-Stage Pipelined ARMv4T Processor (ARM SoC Experiment)

[![Architecture](https://img.shields.io/badge/ISA-ARMv4T%20(ARM7TDMI%20%2F%20ARM968E--S%20Style)-blue.svg)](#arm-core-classification-armv4t-vs-cortex-m33--a7)
[![RTOS](https://img.shields.io/badge/RTOS-FreeRTOS%20Kernel-brightgreen.svg)](#freertos-arm7-style-port)
[![Simulator](https://img.shields.io/badge/Sim-WSL%20Verilator%20%7C%20QuestaSim-orange.svg)](#how-to-run-on-wsl-verilator)
[![Compiler](https://img.shields.io/badge/Compiler-Keil%20ARMCC%20v5%20(--cpu%204T)-red.svg)](#manual-step-by-step-build--wsl-verilator-cli)

An isolated experimental workspace (`FreeRTOS_Exp/`) extending the **5-Stage Pipelined ARMv4T Processor** with an ARM SoC wrapper (`arm_soc.v`), full C/RTOS instruction support, `SWI`/`IRQ` exception banking, a 64-bit CLINT-style tick timer, and an 8-N-1 MMIO UART so **FreeRTOS** boots and runs preemptive multi-tasking (`Hello World` from two tasks) in RTL simulation.

---

## Table of Contents
- [ARM Core Classification (ARMv4T vs. Cortex-M33 / Cortex-A7)](#arm-core-classification-armv4t-vs-cortex-m33--cortex-a7)
- [SoC Architecture & Memory Map](#soc-architecture--memory-map)
- [Summary of All File Changes & Why](#summary-of-all-file-changes--why)
  - [1. RTL Extensions (`rtl/`)](#1-rtl-extensions-rtl)
  - [2. FreeRTOS Port & Firmware (`firmware/`)](#2-freertos-port--firmware-firmware)
  - [3. Testbench & Simulation Scripts (`tb/`, `sim/`)](#3-testbench--simulation-scripts-tb-sim)
- [How to Run on WSL (Verilator)](#how-to-run-on-wsl-verilator)
  - [Option A: One-Command PowerShell + WSL Runner](#option-a-one-command-powershell--wsl-runner)
  - [Option B: Manual Step-by-Step Build & WSL Verilator CLI](#option-b-manual-step-by-step-build--wsl-verilator-cli)
  - [Expected Simulation Output](#expected-simulation-output)

---

## ARM Core Classification (ARMv4T vs. Cortex-M33 / Cortex-A7)

This processor implements the **ARMv4T** instruction set architecture (32-bit ARM state), which corresponds to the classic **ARM7TDMI / ARM9TDMI / ARM968E-S** embedded processor family (the pre-Cortex generation of ARM embedded/microcontroller cores):

| Feature | This Core (`arm_core`) | Cortex-M33 (Microcontroller) | Cortex-A7 (Application) |
| :--- | :--- | :--- | :--- |
| **Architecture** | **ARMv4T** (ARM7TDMI / ARM968E-S style) | ARMv8-M Mainline | ARMv7-A |
| **Privilege / Modes** | `USR/SYS`, `SVC` (`SWI`), `IRQ` with banked `SP`/`LR` and `SPSR` | Thread / Handler (`MSP`/`PSP`) | User, FIQ, IRQ, SVC, Hyp, etc. |
| **Instruction Set** | 32-bit ARM state (`--cpu 4T --arm`) | Thumb / Thumb-2 only | ARM + Thumb-2 + NEON |
| **Interrupt Controller** | Vector `0x08` (`SWI`), `0x18` (`IRQ`) + external CLINT timer | Integrated NVIC + SysTick | GIC (Generic Interrupt Controller) |
| **Context Switch** | Software stacking via `LDM`/`STM` (`portSAVE_CONTEXT` / `portRESTORE_CONTEXT`) | Hardware auto-stacking + `PendSV` | OS/Hypervisor MMU + GIC |

**Key takeaway:** It is a **classic ARM7/ARM9-class embedded microcontroller/real-time core (ARMv4T)** — **not** a Cortex-M33 (which uses NVIC/SysTick/Thumb-2) and **not** a Cortex-A7 (which is an MMU/cache-based application processor).

---

## SoC Architecture & Memory Map

`rtl/arm_soc.v` replaces the RISC-V core in the SoC pattern with `arm_core #(.ARM_COMPATIBLE(1), .IRQ_SUPPORT(1), .SOC_BUS(1))` and connects:

| Address Range | Size / Width | Peripheral | Purpose |
| :--- | :--- | :--- | :--- |
| `0x0000_0000` – `0x0000_FFFF` | 64 KiB (16K × 32-bit) | Unified Instruction/Data RAM | Holds `.text`, `.rodata` (literal pools & strings), `.data`, `.bss`, heap, and task stacks (`$readmemb` from `freertos_program.hex`) |
| `0x1000_0000` | 32-bit MMIO | 8-N-1 UART Transmitter | Read bit 0 = `!uart_busy` (TX ready); Write low byte = transmit character |
| `0x2000_0000` – `0x2000_000F` | 4 × 32-bit MMIO | 64-bit CLINT-style Timer | `0x0`: `mtime_lo`, `0x4`: `mtime_hi`, `0x8`: `mtimecmp_lo`, `0xC`: `mtimecmp_hi`; asserts `timer_irq` when `mtime >= mtimecmp` |

---

## Summary of All File Changes & Why

### 1. RTL Extensions (`rtl/`)

| File | What Changed | Why It Was Needed for FreeRTOS |
| :--- | :--- | :--- |
| `rtl/alu.v` | Added `RSB`, `RSC`, `BIC`, and `PASS_A` (`val1`) operations; fixed unsigned borrow/carry for `SUB`/`SBC`/`CMP` (`val1 >= val2`). | Keil `armcc` emits `RSB`, `BIC`, and `CMP` extensively in FreeRTOS list/heap code; `PASS_A` is used for post-indexed `LDR`/`STR` effective addresses. |
| `rtl/val2_generator.v` | Added register-shifted offset support for `mode 2'b01` (`mem_inst && imm`), and fixed `LSR #0` / `ASR #0` / `ROR #0` edge cases. | C arrays and struct indexing generate register-offset `LDR`/`STR` instructions. |
| `rtl/controller.v` | Decoded `BL`, `BX`, `MRS`, `MSR`, `SWI`, `LDM`/`STM`, `RSB`/`RSC`/`BIC`/`TEQ`/`CMN`, `LDRB`/`STRB`, negative offsets (`U=0`), and pre/post-indexed writeback (`P`, `W`). | Original core only decoded basic ALU ops, positive-offset word `LDR`/`STR`, and `B`; compiled C and FreeRTOS require function calls, stack frames, byte strings, and traps. |
| `rtl/register_file.v` | Added `SVC` banked `SP`/`LR` alongside `IRQ` banked `SP`/`LR`, `PC + 8` reads (`src == 15`), second write port (`wb2_*`), and `rf_force_user` for `LDM/STM {reglist}^` (keeping base `Rn` in current mode). | ARMv4T C literal pools read `PC+8`; `LDR`/`STR` writeback updates `Rn`; FreeRTOS `portSAVE_CONTEXT` / `portRESTORE_CONTEXT` access User/System `R0–R14` from `SVC`/`IRQ` modes. |
| `rtl/id_stage.v` | Exposed `PC+8` to register file, decoded `is_bl`, `is_bx`, `is_mrs`, `is_msr`, `is_msr_raw`, `is_swi`, `is_ldm_stm`, `mem_byte`, `mem_wb`, `mem_u_add`. | Propagates new control signals cleanly down the 5-stage pipeline without combinational loops. |
| `rtl/id_ex_reg.v`, `rtl/ex_stage.v`, `rtl/ex_mem_reg.v`, `rtl/mem_wb_reg.v` | Added pipeline registers and EX logic for `BL` (`LR = pc << 2`), `BX` (bypassing `val2_generator` shift), `MRS`, `LDR`/`STR` `Rn` writeback, and `mem_byte`. | Ensures `BL`, `BX`, `MRS`, and `LDRB`/`STRB` execute hazard-free with forwarding. |
| `rtl/arm_core.v` | Added `CPSR`/`SPSR_irq`/`SPSR_svc`, `SWI` (`0x08`) and `IRQ` (`0x18`) drain/entry, `LDM`/`STM` micro-FSM, `MSR` pipeline drain stall, `Rd == 15` (`PC`) redirects, `pc_redirect` priority over `system_freeze`, and `SOC_BUS=1` 32-bit bus interface. | Enables preemptive tick `IRQ`, `SWI` yield, critical-section `CPSR.I` masking, `PUSH`/`POP` prologues, and single-cycle SoC memory access while keeping `SOC_BUS=0` backward-compatible. |
| `rtl/arm_soc.v` *(New)* | Created SoC top-level with 64 KiB unified RAM, 64-bit CLINT-style timer, and 8-N-1 UART TX. | Replaces the RISC-V core in an SoC with sufficient RAM (64 KiB vs. 2 KiB) and a periodic timer interrupt for FreeRTOS. |

### 2. FreeRTOS Port & Firmware (`firmware/`)

| File | Description & Purpose |
| :--- | :--- |
| `firmware/freertos/*` | FreeRTOS kernel sources (`tasks.c`, `list.c`, `queue.c`, `timers.c`, `portable/MemMang/heap_4.c`, `include/*.h`) copied from the STM32F4 reference project. |
| `firmware/freertos/portable/ARMv4T/portmacro.h` | ARMv4T types, `portYIELD()`, `portENTER_CRITICAL()` / `portEXIT_CRITICAL()`, and interrupt enable/disable macros. |
| `firmware/freertos/portable/ARMv4T/port.c` | `pxPortInitialiseStack()` (initializes task stack with `SPSR = 0x1F` System mode), `xPortStartScheduler()`, `vPortTickHandler()` (updates `mtimecmp` and calls `xTaskIncrementTick()` + `vTaskSwitchContext()`). |
| `firmware/freertos/portable/ARMv4T/portASM.s` | Keil `armasm` (`PRESERVE8`) implementation of `portSAVE_CONTEXT`, `portRESTORE_CONTEXT`, `vPortStartFirstTask`, `vPortYield` (`SWI #0`), `vPortYieldProcessor`, `vPortIRQHandler`, and `CPSR` IRQ masking. |
| `firmware/startup.s` | Vector table (`0x00` Reset, `0x08` `SWI`, `0x18` `IRQ`), `IRQ`/`SVC` stack setup, and `.bss` (ZI) zero-initialization before `BL main`. |
| `firmware/FreeRTOSConfig.h` | Minimal preemptive kernel configuration (`configTOTAL_HEAP_SIZE = 16 * 1024`, `configMAX_PRIORITIES = 4`, `INCLUDE_vTaskDelay = 1`). |
| `firmware/freertos.sct` | Keil scatter file placing `RESET` + `RO` + `RW` + `ZI` contiguously in `0x0000_0000`–`0x0000_E000`. |
| `firmware/main.c` | Creates `Task1` and `Task2` printing `"Hello World from FreeRTOS ARM Task 1!"` / `"Task 2!"` via `uart_puts()` with `vTaskDelay(1)`, plus minimal `memset`/`memcpy` (avoiding semihosting). |

### 3. Testbench & Simulation Scripts (`tb/`, `sim/`)

| File | Description & Purpose |
| :--- | :--- |
| `tb/tb_arm_freertos.v` *(New)* | Instantiates `arm_soc`, decodes 8-N-1 `uart_tx` frames, prints UART output live, and passes after 5 lines (`Booting...` + 4 task lines). |
| `sim/run_freertos.ps1` *(New)* | One-shot PowerShell script to compile the FreeRTOS firmware with Keil ARMCC and run `tb_arm_freertos` in either **WSL Verilator** or **QuestaSim**. |

---

## How to Run on WSL (Verilator)

### Prerequisites
- **Windows:** Keil ARM Compiler 5 (`C:\Keil_v5\ARM\ARMCC\bin\armcc.exe`, `armasm.exe`, `armlink.exe`, `fromelf.exe`) and Python 3.
- **WSL (Ubuntu/Linux):** `verilator`, `make`, and `g++` installed (`sudo apt install verilator build-essential`).

### Option A: One-Command PowerShell + WSL Runner
From the repository root (`F:\ARM_EXP\Pipelined-ARM-Processor-Verilog`):
```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\FreeRTOS_Exp\sim\run_freertos.ps1 -Simulator verilator
```
*(Pass `-Simulator questa` to run the same build in QuestaSim instead of WSL Verilator.)*

### Option B: Manual Step-by-Step Build & WSL Verilator CLI
```powershell
$root  = 'F:\ARM_EXP\Pipelined-ARM-Processor-Verilog\FreeRTOS_Exp'
$arm   = 'C:\Keil_v5\ARM\ARMCC\bin'
$fw    = Join-Path $root 'firmware'
$rtos  = Join-Path $fw 'freertos'
$build = Join-Path $root 'sim\build\freertos'
New-Item -ItemType Directory -Force $build | Out-Null

# 1. Assemble & compile FreeRTOS + application (Keil ARMCC v5)
Push-Location $build
& "$arm\armasm.exe" --cpu 4T (Join-Path $fw 'startup.s') -o startup.o
& "$arm\armasm.exe" --cpu 4T (Join-Path $rtos 'portable\ARMv4T\portASM.s') -o portASM.o

$incs = @('-I', $fw, '-I', (Join-Path $rtos 'include'), '-I', (Join-Path $rtos 'portable\ARMv4T'))
foreach ($cf in @('main.c', 'freertos\tasks.c', 'freertos\list.c', 'freertos\queue.c', 'freertos\portable\MemMang\heap_4.c', 'freertos\portable\ARMv4T\port.c')) {
    $src = Join-Path $fw $cf
    $obj = ([IO.Path]::GetFileNameWithoutExtension($src)) + '.o'
    & "$arm\armcc.exe" --cpu 4T --arm -O1 -c @incs $src -o $obj
}

# 2. Link ELF and convert to 32-bit binary-text ROM/RAM image (freertos_program.hex)
& "$arm\armlink.exe" --scatter (Join-Path $fw 'freertos.sct') --entry Reset_Handler --map --list freertos.map startup.o portASM.o main.o tasks.o list.o queue.o heap_4.o port.o -o freertos.axf
& "$arm\fromelf.exe" --bin --output freertos.bin freertos.axf
python -c "from pathlib import Path; le='little'; img=Path('freertos.bin').read_bytes(); img=img+b'\x00'*((-len(img))%4); Path('freertos_program.hex').write_text('\n'.join(f'{int.from_bytes(img[i:i+4], le):032b}' for i in range(0, len(img), 4))+'\n')"
Pop-Location

# 3. Compile & run RTL simulation in WSL Verilator
$rtl  = Get-ChildItem (Join-Path $root 'rtl\*.v') | ForEach-Object { wsl --exec wslpath -u $_.FullName }
$tb   = wsl --exec wslpath -u (Join-Path $root 'tb\tb_arm_freertos.v')
$mdir = wsl --exec wslpath -u (Join-Path $build 'obj_dir')
wsl --cd $build --exec verilator --binary --timing -Wno-fatal --top-module tb_arm_freertos --Mdir $mdir @rtl $tb
wsl --cd $build --exec "$mdir/Vtb_arm_freertos"
```

### Expected Simulation Output
```text
[TB] Released reset. Waiting for FreeRTOS UART output...
Booting FreeRTOS on ARMv4T SoC...
Hello World from FreeRTOS ARM Task 2!
Hello World from FreeRTOS ARM Task 1!
Hello World from FreeRTOS ARM Task 2!
Hello World from FreeRTOS ARM Task 1!
[TB] PASS: FreeRTOS booted and printed 5 UART lines!
```
