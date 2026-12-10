<div align="center">

# PWM LED Control over UART on the Tang Nano 9K

**Type a digit in a serial terminal, and the FPGA sets the LED brightness and echoes it back.**<br>
Written in Verilog for the Sipeed Tang Nano 9K (Gowin GW1NR-9) and built with a fully open-source toolchain.

[![simulation](https://github.com/phongna07/tangnano9k-uart-pwm/actions/workflows/sim.yml/badge.svg)](https://github.com/phongna07/tangnano9k-uart-pwm/actions/workflows/sim.yml)
![Verilog](https://img.shields.io/badge/HDL-Verilog-blue)
![FPGA](https://img.shields.io/badge/FPGA-Gowin%20GW1NR--9-orange)
![Toolchain](https://img.shields.io/badge/toolchain-Yosys%20%2B%20nextpnr-lightgrey)
[![License: MIT](https://img.shields.io/badge/license-MIT-green)](LICENSE)

https://github.com/user-attachments/assets/b1db71a8-1047-48b9-8acb-8b38176fa493

<sub>Typing <code>0</code>–<code>9</code> in PuTTY changes the brightness of the 6 on-board LEDs.</sub>

</div>

## Features

- **UART receiver** with a 2-flip-flop synchronizer and mid-bit sampling; it rejects glitches and framing errors.
- **UART transmitter** (115200 baud, 8N1) for the echo, with a 1-byte holding register so back-to-back digits are not lost.
- **PWM generator** at 1 kHz with 11 levels (0 %–100 %), double-buffered so a duty change never cuts a pulse short.
- **Self-checking testbenches** for every module: they print `PASS` / `FAIL`, and CI runs them on every push.
- **Small footprint:** 184 LUTs (2 % of the device), closes timing at 132.9 MHz (27 MHz required).

| Key | LEDs | Terminal |
| --- | --- | --- |
| `0` | off | echoes `0` |
| `1` … `9` | 10 % … 90 % brightness | echoes the digit |
| anything else | unchanged | nothing |

## Quick start

> [!NOTE]
> Requires the [OSS CAD Suite](https://github.com/YosysHQ/oss-cad-suite-build/releases/latest), `make` and a serial terminal. On Windows, run the commands below in **Git Bash**. Step-by-step instructions are in [Setup](#setup).

```sh
git clone https://github.com/phongna07/tangnano9k-uart-pwm.git
cd tangnano9k-uart-pwm

make sim      # run all testbenches (no board needed)
make build    # synthesize + place & route -> build/top.fs
make prog     # load into the board's SRAM (use `make flash` to keep it after power-off)
```

Then open the board's serial port at **115200 baud, 8N1** (see [Run it with PuTTY](#run-it-with-putty)) and type digits.

## How it works

<p align="center">
  <img src="docs/images/block_diagram.svg" alt="Block diagram: PC → BL702 USB-UART → uart_rx → decode → pwm → LEDs, with uart_tx echoing back to the PC">
</p>

| Module | Function |
| --- | --- |
| [`uart_rx`](rtl/uart_rx.v) | Synchronizes the RX pin through 2 flip-flops, samples the middle of each bit, assembles a byte and pulses `valid` for 1 clock |
| [`uart_tx`](rtl/uart_tx.v) | Sends a start bit, 8 data bits (LSB first) and a stop bit |
| [`pwm`](rtl/pwm.v) | Compares a counter against the duty threshold to switch the output on or off |
| [`top`](rtl/top.v) | Connects the modules, decodes `'0'`–`'9'` into a duty value, synchronizes the reset button, inverts the output for the active-low LEDs |

With the 27 MHz clock, one UART bit at 115200 baud is 234 clock cycles (rounding error ≈ 0.16 %).

<details>
<summary><b>Pinout</b> (<a href="constraints/tangnano9k.cst">constraints/tangnano9k.cst</a>)</summary>

| Signal | Pin | Note |
| --- | --- | --- |
| `clk` | 52 | 27 MHz crystal |
| `rst_n` | 4 | Button S2, active-low |
| `uart_rx` | 18 | Data from the PC (through the on-board BL702 USB-UART) |
| `uart_tx` | 17 | Data to the PC |
| `led[5:0]` | 10, 11, 13, 14, 15, 16 | On-board LEDs, active-low |

</details>

## Repository layout

```
├── rtl/                 Synthesizable RTL: top.v, uart_rx.v, uart_tx.v, pwm.v
├── tb/                  Self-checking testbenches (print PASS / FAIL)
├── constraints/         Pin assignments for the Tang Nano 9K
├── examples/            Bring-up designs: blinky/, breathing/
├── docs/
│   ├── design-proposal.md   Design goals, verification plan, risks
│   ├── images/              Diagram, waveforms, screenshots
│   ├── media/               Demo video
│   └── waveforms/           GTKWave view files used by `make wave-*`
├── .github/workflows/   CI: runs `make sim` on every push
└── Makefile             Simulation, build and programming
```

## Setup

You need a **Tang Nano 9K**, a USB-C **data** cable, and a PC running Windows 10/11 or Linux.

<details open>
<summary><b>Windows</b></summary>

1. Install **Git for Windows** (provides Git Bash), **GNU Make** and **PuTTY**:

   ```powershell
   winget install Git.Git
   winget install ezwinports.make
   winget install PuTTY.PuTTY
   ```

2. Install the **OSS CAD Suite** (Yosys, nextpnr-himbaechel, Apycula, openFPGALoader, Icarus Verilog, GTKWave):
   - Download the latest `oss-cad-suite-windows-x64-*.exe` from the [releases page](https://github.com/YosysHQ/oss-cad-suite-build/releases/latest).
   - Run it and extract to `C:\`, so the tools end up in `C:\oss-cad-suite\bin`.
   - In **Git Bash**, add the tools to your `PATH` (once):

     ```sh
     echo 'export PATH="/c/oss-cad-suite/bin:/c/oss-cad-suite/lib:$PATH"' >> ~/.bashrc
     source ~/.bashrc
     ```

3. Open a new Git Bash window and check the tools:

   ```sh
   iverilog -V | head -n 1 && yosys -V && nextpnr-himbaechel --version && make --version | head -n 1
   ```

4. Plug in the board and check that it is detected. The output should include `model GW1N(R)-9C`:

   ```sh
   openFPGALoader --detect -b tangnano9k
   ```

5. Find the board's COM port in **Device Manager → Ports (COM & LPT) → USB Serial Port (COMx)**, or in PowerShell:

   ```powershell
   Get-CimInstance Win32_PnPEntity | Where-Object Name -match '\(COM\d+\)' | Select-Object Name
   ```

</details>

<details>
<summary><b>Linux</b></summary>

```sh
# OSS CAD Suite: pick the latest linux-x64 release from
# https://github.com/YosysHQ/oss-cad-suite-build/releases/latest
tar xzf oss-cad-suite-linux-x64-*.tgz -C ~
echo 'source ~/oss-cad-suite/environment' >> ~/.bashrc && source ~/.bashrc

sudo apt install make screen
sudo usermod -aG dialout $USER      # serial port access; log out and back in
```

The board's UART appears as `/dev/ttyUSB1` (`/dev/ttyUSB0` is the JTAG interface).

</details>

## Simulation

Simulation needs only Icarus Verilog, not the board.

```sh
make sim              # run all 4 testbenches; fails if any of them fails
make sim-uart_rx      # run a single testbench (tb/tb_uart_rx.v)
make wave-top         # run tb_top and open its waveform in GTKWave
```

```
PASS: tb_pwm, 20 periods checked
PASS: tb_top, 13 echoes, 13 duty checks
PASS: tb_uart_rx, 24 bytes received
PASS: tb_uart_tx, 11 frames checked
All testbenches passed: pwm top uart_rx uart_tx
```

<details>
<summary><b>What each testbench checks</b></summary>

| Testbench | Checks | Result |
| --- | --- | --- |
| `tb_pwm` | Duty 0 %, 50 %, 90 %, 100 %, a change of duty mid-period, sweep 0–9 | 20 PWM periods |
| `tb_uart_tx` | Bytes 0x00, 0x55, 0xFF and 4 random bytes; every bit exactly 234 clocks, LSB first; `start` while `busy` is ignored; back-to-back frames | 11 frames |
| `tb_uart_rx` | The bytes above at true 115200 baud (not locked to the clock), `'0'`–`'9'` back to back, ±3 % baud error, glitches, a stop-bit error and a break; `valid` high for exactly 1 clock | 24 bytes |
| `tb_top` | A testbench `uart_tx` on its own 11.0592 MHz clock sends `'0'`–`'9'`: checks the echo and measures the duty on the LED pins; 7 non-digits are ignored; `"3x71"` back to back echoes `"371"`; the reset button turns the LEDs off | 13 echoes, 13 duty measurements |

</details>

### Waveforms

**Full system (`tb_top`):** the PC sends `'3'` then `'4'`. `rx_valid` pulses, `duty` steps from 3 to 4, the PWM high time grows from 30 % to 40 % (the active-low LED pin is its inverse), and each digit is echoed on `line_fpga_to_pc`.

![Waveform of tb_top](docs/images/waveform_top.png)

<details>
<summary><b>uart_tx</b>: sending <code>0x55</code></summary>

Start bit, 8 data bits LSB first (`1,0,1,0,…`), stop bit. `busy` stays high for the whole frame; each bit lasts 234 clocks (≈ 8.67 µs).

![Waveform of uart_tx](docs/images/waveform_uart_tx.png)

</details>

<details>
<summary><b>uart_rx</b>: receiving <code>'0'</code>, <code>'1'</code>, <code>'2'</code> back to back</summary>

`rx_sync` is `rx` after the 2-flip-flop synchronizer. `state` goes IDLE (0) → START (1) → DATA (2) → STOP (3), and `valid` pulses for 1 clock in the middle of each stop bit.

![Waveform of uart_rx](docs/images/waveform_uart_rx.png)

</details>

`make wave-top`, `make wave-uart_tx` and `make wave-uart_rx` open GTKWave with exactly these views (saved in [docs/waveforms/](docs/waveforms/)).

## Build and program

```sh
make build    # synthesize, place & route, pack -> build/top.fs
make report   # LUT usage and max frequency of the last build
make prog     # load into SRAM (fast; lost on power-off)
make flash    # write to on-board flash (kept after power-off)
```

A successful `make prog` ends with `CRC check: Success`.

## Run it with PuTTY

1. Program the board (`make prog` or `make flash`).
2. Open **PuTTY** and, on the **Session** page, set **Connection type** to `Serial`, **Serial line** to your COM port (for example `COM10`), and **Speed** to `115200`. The defaults under *Connection → Serial* are already 8 data bits, 1 stop bit, no parity, no flow control.

   <img src="docs/images/putty_config.png" width="420" alt="PuTTY configuration: Serial, COM10, 115200">

3. Click **Open** and type digits. Each digit is echoed by the FPGA (PuTTY does not echo locally) and the LEDs change brightness. Other characters are ignored.

   <img src="docs/images/putty_session.png" width="420" alt="PuTTY session: typed 0123456789abc5, only the digits are echoed">

4. Press button **S2** to reset: all LEDs turn off.

> [!TIP]
> Skip the dialog with `putty -serial COM10 -sercfg 115200,8,n,1,N`. On Linux use `screen /dev/ttyUSB1 115200` (quit with <kbd>Ctrl</kbd>+<kbd>A</kbd>, then <kbd>K</kbd>).

## Results

Yosys + nextpnr-himbaechel, GW1NR-LV9QN88PC6/I5:

| Resource | Used |
| --- | --- |
| LUT4 | 184 / 8640 (2 %) |
| ALU (carry) | 72 / 6480 (1 %) |
| DFF | 86 / 6480 (1 %) |
| IOB | 10 / 71 |
| Max frequency (after routing) | 132.86 MHz (27 MHz required, ≈ 4.9× margin) |

Tested on hardware: digits `0`–`9` set the brightness and are echoed, and non-digits are ignored.

## Examples

Small designs used to bring up the board and the toolchain:

```sh
make example-blinky      # 6 LEDs count up in binary
make example-breathing   # all LEDs fade in and out (uses rtl/pwm.v)
```

<details>
<summary>Run the breathing testbench</summary>

```sh
mkdir -p build
iverilog -g2012 -Wall -s tb_breathing -o build/tb_breathing.vvp \
  examples/breathing/tb_breathing.v examples/breathing/breathing.v rtl/pwm.v
(cd build && vvp -n tb_breathing.vvp)     # PASS: tb_breathing, 61 levels checked
```

</details>

## Troubleshooting

<details>
<summary>Show common problems and fixes</summary>

| Problem | Fix |
| --- | --- |
| `make: command not found` | Run `make` from **Git Bash**, not PowerShell or cmd, and check that `ezwinports.make` is installed. |
| `iverilog`, `yosys`, … not found | The OSS CAD Suite `bin` and `lib` folders are not on your `PATH`. Repeat Setup step 2 and open a new Git Bash window. |
| `openFPGALoader` cannot find the board | Try another USB-C cable (some are charge-only) and another port. On Windows, if it still fails, use [Zadig](https://zadig.akeo.ie/) to install the **WinUSB** driver on **Interface 0** only. Leave **Interface 1** alone: it is the COM port. |
| No COM port in Device Manager | Interface 1 lost its serial driver. Uninstall that device in Device Manager and replug the board. |
| PuTTY: "Unable to open connection to COMx" | Another program already has the port open. Close it and try again. |
| Nothing is echoed | Check the speed is `115200` and that the board is programmed. Only `0`–`9` are echoed. |
| Garbled characters | Wrong speed, or flow control is not `None` (*Connection → Serial*). |
| Design lost after unplugging | `make prog` only loads SRAM. Use `make flash` to keep it. |

</details>

## Documentation

- [Design proposal](docs/design-proposal.md): goals, module specs, verification plan, risks.

## License

Released under the [MIT License](LICENSE).
