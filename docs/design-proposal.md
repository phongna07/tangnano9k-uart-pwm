# Design Proposal: PWM Control over UART on the Tang Nano 9K

## Overview

This project builds a system that controls LED brightness with PWM over UART on the Sipeed Tang Nano 9K board. It is written entirely in Verilog, with a self-checking testbench for each module.

**Goal:** show the full basic digital design flow: write RTL, simulate and verify it, synthesize and program the FPGA, then test on real hardware.

**Why UART + PWM:** many microcontrollers and SoCs have a UART for host communication and PWM outputs for driving motors or LEDs. This project is a scaled-down version of those two blocks and follows the same flow as a real chip project: RTL, verification, then an FPGA prototype.

## System description

The user presses a key from `0` to `9` in a terminal on the PC. The FPGA receives the character over UART, sets the matching duty cycle from 0 % to 90 % (key `n` → duty `n × 10 %`), and sends the same character back as confirmation. The LEDs on the board get dimmer or brighter with each key. Characters other than `0`–`9` are ignored.

![Block diagram](images/block_diagram.svg)

The top path is the control path. The bottom path is the echo back to the PC, which tells the user that the board received the right character.

| Module | Inputs | Outputs | Function |
| --- | --- | --- | --- |
| `uart_rx` | RX pin, clock | 8-bit byte + `valid` flag | Detects the start bit, samples the middle of each bit, assembles one byte |
| `uart_tx` | Byte + start signal | TX pin + `busy` flag | Sends the start bit, 8 data bits and the stop bit |
| `pwm` | Duty value (0–10) | PWM signal | Compares a counter against the duty threshold to switch the output on or off |
| `top` | Board pins | LEDs, TX pin | Connects the modules, decodes `0`–`9` into a duty value, inverts the output for the active-low LEDs |

## Hardware and tools

No extra parts are needed: everything is already on the board or the PC.

| Component | Purpose |
| --- | --- |
| Tang Nano 9K (Gowin GW1NR-9, about 8,640 LUTs) | FPGA that runs the design |
| 27 MHz crystal on the board | Clock for the whole system |
| 6 on-board LEDs (active-low) | Show the PWM brightness |
| 2 on-board push buttons | System reset |
| USB-C port (BL702 chip) | Programs the FPGA and acts as the UART bridge to the PC |
| Yosys + nextpnr + openFPGALoader (or Gowin EDA) | Synthesis, place & route, programming |
| Icarus Verilog + GTKWave | Testbench simulation and waveform viewing |
| PuTTY or `screen` | Terminal for sending commands over UART |
| Git + GitHub | Source control and publishing |

UART settings: 115200 baud, 8 data bits, no parity, 1 stop bit (8N1).

## Verification plan

Each module has a self-checking testbench. It runs in Icarus Verilog and prints `PASS` or `FAIL`, so nobody has to read a waveform to know the result.

| Testbench | What it checks | Pass criterion |
| --- | --- | --- |
| `tb_pwm` | Duty cycle 0 %, 50 %, 90 % and a change of duty mid-period | The number of high cycles in each PWM period matches the expected value |
| `tb_uart_tx` | Sends 0x00, 0x55, 0xFF and a random byte | The testbench reads back the correct start bit, 8 data bits (LSB first) and stop bit, each exactly 234 clock cycles long |
| `tb_uart_rx` | Drives the bit streams of the bytes above | The received byte is correct and `valid` is high for exactly 1 cycle |
| `tb_top` | Connects a testbench `uart_tx` to the design's `uart_rx` and sends `'0'` to `'9'` | The duty cycle follows each character and the design echoes the same character back |

With a 27 MHz clock and 115200 baud, one bit lasts 27,000,000 / 115,200 ≈ 234 clock cycles. The rounding error is about 0.16 %, well inside the UART tolerance.

After simulation passes, the design is tested on the board: press each key from `0` to `9`, watch the LED brightness and check the character echoed in the terminal.

## Deliverables and completion criteria

The project is complete when all three of these hold: all 4 testbenches print `PASS`, the LED brightness follows the keys on real hardware, and the repository has enough information for someone else to rebuild it.

The repository contains:

- `rtl/`: `pwm.v`, `uart_tx.v`, `uart_rx.v`, `top.v`
- `tb/`: the 4 testbenches, run together with `make sim`
- `constraints/`: pin assignments for the Tang Nano 9K
- `README.md`: block diagram, build and programming steps, testbench results, waveform images, LUT count and maximum frequency

## Risks and mitigations

| Risk | Mitigation |
| --- | --- |
| Installing the toolchain takes too long | Fall back to Gowin EDA Education Edition if the open-source flow does not work |
| UART receives wrong characters on the board | Synchronize the RX pin through 2 flip-flops, sample in the middle of each bit, double-check the baud rate and the pins in the constraint file |
| LEDs behave inverted (0 % duty is brightest) | The on-board LEDs are active-low: invert the PWM signal in `top` |

## Possible extension

An int8 MAC (multiply-accumulate) module: multiply two signed 8-bit numbers and add the product into a 32-bit accumulator, verified by testbench only (not programmed to the board). It is a very small version of the multiply-accumulate units used in edge-AI accelerators.
