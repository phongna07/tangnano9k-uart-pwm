# PWM LED Control over UART on the Tang Nano 9K

[![simulation](https://github.com/phongna07/tangnano9k-uart-pwm/actions/workflows/sim.yml/badge.svg)](https://github.com/phongna07/tangnano9k-uart-pwm/actions/workflows/sim.yml)
![Verilog](https://img.shields.io/badge/HDL-Verilog-blue)
![FPGA](https://img.shields.io/badge/FPGA-Gowin%20GW1NR--9-orange)
![License](https://img.shields.io/badge/license-MIT-green)

Control LED brightness from a PC terminal. Written entirely in Verilog for the Sipeed **Tang Nano 9K** (Gowin GW1NR-9) and built with a fully open-source toolchain.

Press a key from `0` to `9` in a serial terminal: the FPGA sets the LED duty cycle to `n × 10 %` and echoes the character back. Every other character is ignored.

![PuTTY session: the board echoes every digit and ignores letters](docs/images/putty_session.png)

*Typed `0123456789abc5`: each digit is echoed, while `abc` is ignored and changes nothing.*

## Contents

- [Features](#features)
- [Block diagram](#block-diagram)
- [Repository layout](#repository-layout)
- [Setup](#setup)
- [Simulation](#simulation)
- [Build and program the board](#build-and-program-the-board)
- [Run it: PuTTY](#run-it-putty)
- [Results](#results)
- [Examples](#examples)
- [Troubleshooting](#troubleshooting)
- [License](#license)

## Features

- **UART receiver** with a 2-flip-flop synchronizer and mid-bit sampling; it rejects glitches and framing errors.
- **UART transmitter** (115200 baud, 8N1) for the echo, with a 1-byte holding register so back-to-back digits are not lost.
- **PWM generator** at 1 kHz with 11 levels (0 %–100 %), double-buffered so a duty change never cuts a pulse short.
- **Self-checking testbenches** for every module: they print `PASS` / `FAIL`, and `make sim` fails if any testbench fails.
- **CI**: GitHub Actions runs all testbenches on every push.
- Small footprint: **184 LUTs (2 %)**, closes timing at **132.9 MHz** (27 MHz required).

## Block diagram

![Block diagram](docs/images/block_diagram.svg)

| Module | File | Function |
| --- | --- | --- |
| `uart_rx` | [rtl/uart_rx.v](rtl/uart_rx.v) | Synchronizes the RX pin through 2 flip-flops, samples the middle of each bit, assembles a byte and pulses `valid` for 1 clock |
| `uart_tx` | [rtl/uart_tx.v](rtl/uart_tx.v) | Sends a start bit, 8 data bits (LSB first) and a stop bit |
| `pwm` | [rtl/pwm.v](rtl/pwm.v) | Compares a counter against the duty threshold to switch the output on or off |
| `top` | [rtl/top.v](rtl/top.v) | Connects the modules, decodes `'0'`–`'9'` into a duty value, synchronizes the reset button, inverts the output for the active-low LEDs |

**UART:** 115200 baud, 8N1. With the 27 MHz clock, each bit is 234 clock cycles long (rounding error ≈ 0.16 %).

**Pinout** (see [constraints/tangnano9k.cst](constraints/tangnano9k.cst)):

| Signal | Pin | Note |
| --- | --- | --- |
| `clk` | 52 | 27 MHz crystal |
| `rst_n` | 4 | Button S2, active-low |
| `uart_rx` | 18 | Data from the PC (through the on-board BL702) |
| `uart_tx` | 17 | Data to the PC |
| `led[5:0]` | 10, 11, 13, 14, 15, 16 | On-board LEDs, active-low |

## Repository layout

```
.
├── rtl/                    Synthesizable RTL
│   ├── top.v               Top level: UART → decode → PWM → LEDs, plus echo
│   ├── uart_rx.v
│   ├── uart_tx.v
│   └── pwm.v
├── tb/                     Self-checking testbenches (print PASS / FAIL)
│   ├── tb_top.v
│   ├── tb_uart_rx.v
│   ├── tb_uart_tx.v
│   └── tb_pwm.v
├── constraints/
│   └── tangnano9k.cst      Pin assignments for the Tang Nano 9K
├── examples/               Stand-alone bring-up designs
│   ├── blinky/             6 LEDs count in binary
│   └── breathing/          LEDs fade in and out using rtl/pwm.v
├── docs/
│   ├── design-proposal.md  Design goals, verification plan, risks
│   ├── images/             Block diagram, waveforms, screenshots
│   └── waveforms/          GTKWave view files (*.gtkw) used by `make wave-*`
├── .github/workflows/      CI: runs `make sim` on every push
└── Makefile                Simulation, build, programming
```

## Setup

You need: a **Tang Nano 9K** with a USB-C data cable, and a PC running Windows 10/11 or Linux.

### Windows

1. **Git for Windows** (provides Git Bash, used to run `make`):

   ```powershell
   winget install Git.Git
   ```

2. **GNU Make**:

   ```powershell
   winget install ezwinports.make
   ```

3. **OSS CAD Suite**: Yosys, nextpnr-himbaechel, Apycula (`gowin_pack`), openFPGALoader, Icarus Verilog and GTKWave in one package.
   - Download the latest `oss-cad-suite-windows-x64-*.exe` from the [releases page](https://github.com/YosysHQ/oss-cad-suite-build/releases/latest).
   - Run it and extract to `C:\` so the tools end up in `C:\oss-cad-suite\bin`.
   - In **Git Bash**, add the tools to your `PATH` (once):

     ```sh
     echo 'export PATH="/c/oss-cad-suite/bin:/c/oss-cad-suite/lib:$PATH"' >> ~/.bashrc
     source ~/.bashrc
     ```

4. **PuTTY** (serial terminal):

   ```powershell
   winget install PuTTY.PuTTY
   ```

5. **Check the install.** Open a new Git Bash window and run:

   ```sh
   iverilog -V | head -n 1
   yosys -V
   nextpnr-himbaechel --version
   openFPGALoader --version
   make --version | head -n 1
   ```

6. **Plug in the board** and check that it is detected:

   ```sh
   openFPGALoader --detect -b tangnano9k
   ```

   The output should list `model GW1N(R)-9C`. If it does not, see [Troubleshooting](#troubleshooting).

7. **Find the COM port.** Open **Device Manager → Ports (COM & LPT)**. The board appears as **USB Serial Port (COMx)**. Or in PowerShell:

   ```powershell
   Get-CimInstance Win32_PnPEntity | Where-Object Name -match '\(COM\d+\)' | Select-Object Name
   ```

### Linux

```sh
# OSS CAD Suite (pick the latest linux-x64 release)
wget https://github.com/YosysHQ/oss-cad-suite-build/releases/download/<date>/oss-cad-suite-linux-x64-<date>.tgz
tar xzf oss-cad-suite-linux-x64-*.tgz -C ~
echo 'source ~/oss-cad-suite/environment' >> ~/.bashrc && source ~/.bashrc

sudo apt install make screen      # or putty
```

Add your user to the `dialout` group (`sudo usermod -aG dialout $USER`, then log out and back in) so you can open the serial port. The board appears as `/dev/ttyUSB1` (`/dev/ttyUSB0` is the JTAG interface).

### Clone

```sh
git clone https://github.com/phongna07/tangnano9k-uart-pwm.git
cd tangnano9k-uart-pwm
```

All `make` commands below are run from the repository root, in **Git Bash** on Windows.

## Simulation

Simulation needs only Icarus Verilog, not the board.

```sh
make sim              # run all 4 testbenches; fails if any of them fails
make sim-uart_rx      # run a single testbench (tb/tb_uart_rx.v)
make wave-top         # run tb_top and open its waveform in GTKWave
```

Expected output of `make sim`:

```
PASS: tb_pwm, 20 periods checked
PASS: tb_top, 13 echoes, 13 duty checks
PASS: tb_uart_rx, 24 bytes received
PASS: tb_uart_tx, 11 frames checked
All testbenches passed: pwm top uart_rx uart_tx
```

| Testbench | What it checks | Result |
| --- | --- | --- |
| `tb_pwm` | Duty 0 %, 50 %, 90 %, 100 %, a change of duty mid-period, sweep 0–9 | PASS, 20 PWM periods |
| `tb_uart_tx` | Bytes 0x00, 0x55, 0xFF and 4 random bytes; every bit exactly 234 clocks, LSB first; `start` while `busy` is ignored; back-to-back frames | PASS, 11 frames |
| `tb_uart_rx` | The bytes above at true 115200 baud (not locked to the clock), `'0'`–`'9'` back to back, ±3 % baud error, glitches, a stop-bit error and a break; `valid` high for exactly 1 clock | PASS, 24 bytes |
| `tb_top` | A testbench `uart_tx` on its own 11.0592 MHz clock (exact 115200 baud) sends `'0'`–`'9'`: checks the echo and measures the duty on the LED pins; 7 non-digits are ignored; `"3x71"` back to back echoes `"371"`; the reset button turns the LEDs off | PASS, 13 echoes, 13 duty measurements |

### Waveforms

`make wave-top`, `make wave-uart_tx` and `make wave-uart_rx` open GTKWave with the signals and zoom shown below (saved in [docs/waveforms/](docs/waveforms/)).

**Full system (`tb_top`).** The PC sends `'3'` and then `'4'`. `uart_rx` raises `rx_valid`, `duty` steps from 3 to 4, the PWM high time grows from 30 % to 40 % (the active-low LED pin is its inverse), and the digit is echoed back on `line_fpga_to_pc`.

![Waveform of tb_top](docs/images/waveform_top.png)

**`uart_tx` sending `0x55`.** Start bit, 8 data bits LSB first (`1,0,1,0,…`), stop bit. `busy` stays high for the whole frame; each bit lasts 234 clocks (≈ 8.67 µs).

![Waveform of uart_tx](docs/images/waveform_uart_tx.png)

**`uart_rx` receiving `'0'`, `'1'`, `'2'` back to back.** `rx_sync` is `rx` after the 2-flip-flop synchronizer. `state` goes IDLE (0) → START (1) → DATA (2) → STOP (3), and `valid` pulses for 1 clock in the middle of each stop bit.

![Waveform of uart_rx](docs/images/waveform_uart_rx.png)

## Build and program the board

```sh
make build    # synthesize, place & route, pack     -> build/top.fs
make report   # LUT usage and max frequency of the last build
make prog     # load into SRAM (fast; lost on power-off)
make flash    # write to on-board flash (kept after power-off)
```

`make prog` should end with:

```
Load SRAM: [==================================================] 100.00%
Done
CRC check: Success
```

## Run it: PuTTY

1. Program the board (`make prog` or `make flash`).
2. Open **PuTTY**. On the **Session** page set:
   - **Connection type:** `Serial`
   - **Serial line:** your board's COM port, for example `COM10` (see [Setup step 7](#windows))
   - **Speed:** `115200`

   The defaults under **Connection → Serial** are already 8 data bits, 1 stop bit, no parity, no flow control. Optionally, type a name under **Saved Sessions** and click **Save**.

   ![PuTTY configuration](docs/images/putty_config.png)

3. Click **Open**. A black terminal window opens.
4. Type digits:

   | Key | LED brightness |
   | --- | --- |
   | `0` | off |
   | `1` … `9` | 10 % … 90 % |
   | anything else | ignored (no echo, brightness unchanged) |

   Each digit appears in the terminal because the FPGA sends it back. PuTTY does not echo locally, so a character you see came from the board.

5. Press button **S2** to reset: all LEDs turn off.

You can also open the session from the command line:

```powershell
putty -serial COM10 -sercfg 115200,8,n,1,N
```

On Linux:

```sh
screen /dev/ttyUSB1 115200      # quit with Ctrl-A, then K
```

## Results

Synthesis and place & route with Yosys + nextpnr-himbaechel for the GW1NR-LV9QN88PC6/I5:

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

The breathing example has its own testbench:

```sh
mkdir -p build
iverilog -g2012 -Wall -s tb_breathing -o build/tb_breathing.vvp \
  examples/breathing/tb_breathing.v examples/breathing/breathing.v rtl/pwm.v
(cd build && vvp -n tb_breathing.vvp)     # PASS: tb_breathing, 61 levels checked
```

## Troubleshooting

| Problem | Fix |
| --- | --- |
| `make: command not found` | Run `make` from **Git Bash**, not PowerShell or cmd, and check that `ezwinports.make` is installed. |
| `iverilog`, `yosys`, … not found | The OSS CAD Suite `bin` and `lib` folders are not on your `PATH`. Repeat Setup step 3 and open a new Git Bash window. |
| `openFPGALoader` cannot find the board | Try another USB-C cable (some are charge-only) and another port. On Windows, if it still fails, use [Zadig](https://zadig.akeo.ie/) to install the **WinUSB** driver on **Interface 0** of the board only. Leave **Interface 1** alone: it is the COM port. |
| No COM port in Device Manager | Interface 1 lost its serial driver. In Device Manager, uninstall that device and replug the board. |
| PuTTY: "Unable to open connection to COMx" | Another program (a terminal, a script, Gowin Programmer) already has the port open. Close it and try again. |
| Characters typed but nothing echoes | Check the speed is `115200` and that the board is programmed (`make prog`). Only `0`–`9` are echoed. |
| Garbled characters | Wrong speed, or flow control is not `None` (Connection → Serial). |
| LEDs bright at `0` and dark at `9` | The on-board LEDs are active-low. This design already inverts the output; check you programmed this project's `build/top.fs`. |
| Design lost after unplugging | `make prog` only loads SRAM. Use `make flash` to keep it. |

## License

MIT. See [LICENSE](LICENSE).
