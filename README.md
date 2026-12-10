# Điều khiển PWM qua UART trên Tang Nano 9K

Điều khiển độ sáng LED bằng PWM qua UART, viết hoàn toàn bằng Verilog, chạy trên board Sipeed Tang Nano 9K (Gowin GW1NR-9).

Gõ một phím `0`–`9` trong terminal: FPGA đặt duty cycle `n × 10%` cho LED và gửi trả lại đúng ký tự đó. Ký tự khác bị bỏ qua.

<!-- TODO: link video demo (~20 giây) -->
**Demo:** _(link video)_

## Sơ đồ khối

<!-- TODO: thay bằng sơ đồ thật -->
![Sơ đồ khối](docs/block_diagram.png)

| Module | Việc làm |
| --- | --- |
| `uart_rx` | Đồng bộ chân RX qua 2 flip-flop, lấy mẫu giữa mỗi bit, ghép thành 1 byte và bật cờ `valid` 1 chu kỳ |
| `uart_tx` | Gửi start bit, 8 bit dữ liệu (LSB trước), stop bit |
| `pwm` | So sánh bộ đếm với ngưỡng duty để bật/tắt đầu ra |
| `top` | Nối các module, giải mã `0`–`9` thành duty, đảo tín hiệu cho LED active-low |

UART: 115200 baud, 8N1. Clock 27 MHz → mỗi bit dài 234 chu kỳ (sai số ~0,16%).

## Cấu trúc repo

```
rtl/          mã RTL: pwm.v, uart_tx.v, uart_rx.v, top.v
tb/           testbench tự kiểm tra (in PASS/FAIL)
constraints/  gán chân cho Tang Nano 9K
docs/         sơ đồ khối, ảnh waveform
Makefile      mô phỏng, build, nạp board
```

## Yêu cầu

- [OSS CAD Suite](https://github.com/YosysHQ/oss-cad-suite-build) (Yosys, nextpnr-himbaechel, Apycula/gowin_pack, openFPGALoader, Icarus Verilog, GTKWave)
- `make` (trên Windows: `winget install ezwinports.make`, chạy trong Git Bash)
- Terminal serial: PuTTY hoặc `screen`

## Mô phỏng

```sh
make sim              # chạy cả 4 testbench
make sim-uart_rx      # chạy 1 testbench
make wave-uart_rx     # chạy và mở waveform trong GTKWave
```

| Testbench | Kiểm tra | Kết quả |
| --- | --- | --- |
| `tb_pwm` | Duty 0%, 50%, 90%, 100%, đổi duty giữa chừng, quét 0–9 | PASS, 20 chu kỳ PWM |
| `tb_uart_tx` | Byte 0x00, 0x55, 0xFF, 4 byte ngẫu nhiên; mỗi bit đúng 234 clock, LSB trước; `start` khi đang `busy` bị bỏ qua; gửi liên tiếp | PASS, 11 frame |
| `tb_uart_rx` | Byte trên ở đúng 115200 baud (không đồng bộ với clock), `'0'`–`'9'` liên tiếp, baud lệch ±3%, glitch, lỗi stop bit + break; `valid` đúng 1 chu kỳ | PASS, 24 byte |
| `tb_top` | `uart_tx` của testbench (clock riêng 11,0592 MHz, đúng 115200 baud) gửi `'0'`–`'9'`: echo đúng ký tự, đo duty trên chân LED; 7 ký tự không phải số bị bỏ qua; `"3x71"` liên tiếp → echo `"371"`; nút reset → LED tắt | PASS, 13 echo, 13 lần đo duty |

### Waveform

`uart_tx` gửi byte `0x55`: start bit, 8 bit dữ liệu LSB trước (`1,0,1,0,…`), stop bit; `busy` bật suốt frame, mỗi bit 234 clock (~8,67 µs).

![Waveform uart_tx](docs/waveforms/uart_tx.png)

`uart_rx` nhận `'0'`, `'1'`, `'2'` gửi liên tiếp: `rx_sync` là `rx` sau 2 flip-flop đồng bộ, `state` đi qua IDLE(0) → START(1) → DATA(2) → STOP(3), `valid` bật 1 chu kỳ ở giữa stop bit của mỗi byte.

![Waveform uart_rx](docs/waveforms/uart_rx.png)

`make wave-uart_tx` / `make wave-uart_rx` mở đúng các tín hiệu và khung thời gian này (cấu hình trong `docs/waveforms/*.gtkw`).

## Build và nạp board

```sh
make build    # -> build/top.fs
make report   # số LUT và tần số tối đa
make prog     # nạp vào SRAM (mất khi rút điện)
make flash    # nạp vào flash
```

Kết quả từ nextpnr-himbaechel (GW1NR-LV9QN88PC6/I5):

| Tài nguyên | Giá trị |
| --- | --- |
| LUT4 | 184 / 8640 (2%) |
| ALU (carry) | 72 / 6480 (1%) |
| DFF | 86 / 6480 (1%) |
| IOB | 10 / 71 |
| Tần số tối đa (sau route) | 132,86 MHz (yêu cầu 27 MHz, dư ~4,9 lần) |

## Chạy thử

1. Nạp bitstream, mở cổng COM của board ở 115200 8N1 (trên Windows là cổng "USB Serial Port (COMx)" trong Device Manager).
2. Gõ `0` → LED tắt; `5` → sáng 50%; `9` → sáng 90%. Terminal hiện lại đúng ký tự vừa gõ.
3. Nút S2 (chân 4) là reset.

## Giấy phép

MIT, xem [LICENSE](LICENSE).
