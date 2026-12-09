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

<!-- TODO: dán kết quả thật -->
| Testbench | Kiểm tra | Kết quả |
| --- | --- | --- |
| `tb_pwm` | Duty 0%, 50%, 90%, đổi duty giữa chừng | |
| `tb_uart_tx` | Byte 0x00, 0x55, 0xFF, byte ngẫu nhiên | |
| `tb_uart_rx` | Chuỗi bit của các byte trên, cờ `valid` đúng 1 chu kỳ | |
| `tb_top` | Gửi `'0'`–`'9'`, kiểm tra duty và ký tự gửi trả | |

<!-- TODO: ảnh waveform -->
![Waveform uart_rx](docs/waveforms/uart_rx.png)

## Build và nạp board

```sh
make build    # -> build/top.fs
make report   # số LUT và tần số tối đa
make prog     # nạp vào SRAM (mất khi rút điện)
make flash    # nạp vào flash
```

<!-- TODO: điền từ `make report` -->
| Tài nguyên | Giá trị |
| --- | --- |
| LUT4 | _/ 8640 |
| Tần số tối đa | _ MHz (yêu cầu 27 MHz) |

## Chạy thử

1. Nạp bitstream, mở cổng COM của board (cổng thứ hai của BL702) ở 115200 8N1.
2. Gõ `0` → LED tắt; `5` → sáng 50%; `9` → sáng 90%. Terminal hiện lại đúng ký tự vừa gõ.
3. Nút S2 (chân 4) là reset.

## Giấy phép

MIT, xem [LICENSE](LICENSE).
