# Proposal: Điều khiển PWM qua UART trên Tang Nano 9K

Dec 9, 2026 · @Nguyen Anh Phong

## Tổng quan

Trong 4 ngày (10–13/12/2026), em xây dựng một hệ thống điều khiển độ sáng LED bằng PWM qua UART trên board Tang Nano 9K, viết hoàn toàn bằng Verilog, có testbench cho từng module. Project sẽ đi kèm đơn đăng ký tham gia Vin Microprocessor (hạn 16/12/2026).

**Mục tiêu:** chứng minh em đã nắm được quy trình thiết kế số cơ bản: viết RTL, mô phỏng và kiểm thử, tổng hợp và nạp lên FPGA, rồi kiểm tra trên phần cứng thật.

**Liên quan tới Vin Microprocessor:** chip Vin Microprocessor có UART và ngõ ra PWM cho động cơ. Project này là phiên bản thu nhỏ của hai khối đó, đồng thời cũng đi qua các bước RTL, kiểm thử và chạy prototype trên FPGA giống quy trình của dự án.

## Mô tả hệ thống

Người dùng gõ một phím từ `0` đến `9` trong terminal trên máy tính. FPGA nhận ký tự qua UART, đặt duty cycle tương ứng từ 0% đến 90% (phím `n` cho duty n × 10%), rồi gửi lại đúng ký tự đó để xác nhận. LED trên board sáng mờ hoặc sáng hơn theo phím vừa gõ; ký tự khác `0`–`9` bị bỏ qua.

&#91;embedded content: Sơ đồ khối · 4 module trên FPGA\]

Đường trên là luồng điều khiển; đường dưới là phản hồi về máy tính để người dùng biết board đã nhận đúng.

| Module | Đầu vào | Đầu ra | Việc làm |
| --- | --- | --- | --- |
| `uart_rx` | Chân RX, clock | Byte 8 bit + cờ `valid` | Phát hiện start bit, lấy mẫu giữa mỗi bit, ghép thành 1 byte |
| `uart_tx` | Byte + tín hiệu bắt đầu gửi | Chân TX + cờ `busy` | Gửi start bit, 8 bit dữ liệu, stop bit |
| `pwm` | Giá trị duty (0–9) | Tín hiệu PWM | So sánh bộ đếm với ngưỡng duty để bật hoặc tắt đầu ra |
| `top` | Các chân của board | LED, chân TX | Nối các module, giải mã ký tự `0`–`9` thành duty, đảo tín hiệu cho LED active-low |

## Phần cứng và công cụ

Không cần mua thêm linh kiện: mọi thứ đều có sẵn trên board và máy tính.

| Thành phần | Dùng để làm gì |
| --- | --- |
| Tang Nano 9K (Gowin GW1NR-9, khoảng 8.640 LUT) | FPGA chạy thiết kế |
| Thạch anh 27 MHz trên board | Xung clock cho toàn hệ thống |
| 6 LED trên board (active-low) | Hiển thị độ sáng PWM |
| 2 nút bấm trên board | Reset hệ thống |
| Cổng USB-C (chip BL702) | Nạp FPGA và làm cổng UART tới máy tính |
| Yosys + nextpnr + openFPGALoader (hoặc Gowin EDA) | Tổng hợp, place & route, nạp board |
| Icarus Verilog + GTKWave | Mô phỏng testbench và xem waveform |
| PuTTY hoặc `screen` | Terminal gửi lệnh qua UART |
| Git + GitHub | Quản lý mã nguồn, nơi nộp kết quả |

Thông số UART: 115200 baud, 8 bit dữ liệu, không parity, 1 stop bit (8N1).

## Kế hoạch kiểm thử

Mỗi module có một testbench tự kiểm tra, chạy bằng Icarus Verilog và tự in `PASS` hoặc `FAIL`, không cần nhìn waveform để biết kết quả.

| Testbench | Kiểm tra gì | Đạt khi |
| --- | --- | --- |
| `tb_pwm` | Duty cycle 0%, 50%, 90% và đổi duty giữa chừng | Số chu kỳ ở mức cao khớp giá trị lý thuyết trong mỗi chu kỳ PWM |
| `tb_uart_tx` | Gửi các byte 0x00, 0x55, 0xFF và một byte ngẫu nhiên | Testbench đọc lại đúng start bit, 8 bit dữ liệu (LSB trước) và stop bit, mỗi bit dài 234 chu kỳ clock |
| `tb_uart_rx` | Đưa vào chuỗi bit của các byte trên | Byte nhận được đúng và cờ `valid` bật đúng 1 chu kỳ |
| `tb_top` | Nối `uart_tx` của testbench vào `uart_rx` của thiết kế, gửi ký tự `'0'` đến `'9'` | Duty cycle đổi đúng theo ký tự và thiết kế gửi trả lại đúng ký tự đó |

Vì clock 27 MHz và baud 115200, mỗi bit dài 27.000.000 / 115.200 ≈ 234 chu kỳ (sai số khoảng 0,16%, nằm trong giới hạn cho phép của UART).

Sau khi mô phỏng đạt, em kiểm tra trên board: gõ từng phím `0` đến `9`, quan sát độ sáng LED và ký tự được gửi trả lại trên terminal.

## Kế hoạch 4 ngày

Mỗi ngày khoảng 3–5 tiếng. Ngày 4 để dư cho sửa lỗi và viết tài liệu, nên form có thể nộp sớm hơn hạn 16/12 ba ngày.

**Ngày 1 (10/12): Toolchain và PWM**

- [ ] Cài toolchain, nạp thử chương trình blinky lên board
- [ ] Viết module `pwm` và testbench `tb_pwm`
- [ ] Cho LED sáng dần lên, tắt dần (breathing LED) trên board

**Ngày 2 (11/12): UART**

- [ ] Viết `uart_tx` và `tb_uart_tx`
- [ ] Viết `uart_rx` và `tb_uart_rx`
- [ ] Xem waveform trên GTKWave, chụp ảnh lại cho README

**Ngày 3 (12/12): Ghép hệ thống**

- [ ] Viết module `top` nối ba module lại và testbench `tb_top`
- [ ] Nạp lên board, gõ phím `0`–`9` để kiểm tra
- [ ] Ghi lại số LUT và tần số tối đa từ báo cáo của nextpnr

**Ngày 4 (13/12): Tài liệu và nộp**

- [ ] Viết README: sơ đồ khối, cách build, kết quả testbench, ảnh waveform
- [ ] Quay video demo khoảng 20 giây
- [ ] Đẩy lên GitHub và điền interest form kèm link

## Sản phẩm và tiêu chí hoàn thành

Project hoàn thành khi có đủ ba thứ: cả 4 testbench in `PASS`, LED đổi độ sáng đúng theo phím gõ trên board thật, và repo GitHub đủ để người khác build lại.

Repo GitHub gồm:

- `rtl/`: `pwm.v`, `uart_tx.v`, `uart_rx.v`, `top.v`
- `tb/`: 4 testbench và script chạy tất cả
- `constraints/`: file gán chân cho Tang Nano 9K
- `README.md`: sơ đồ khối, cách build và nạp, kết quả testbench, ảnh waveform, số LUT và tần số tối đa, link video demo

### Rủi ro và cách xử lý

| Rủi ro | Cách xử lý |
| --- | --- |
| Cài toolchain mất nhiều thời gian | Dùng Gowin EDA bản Education nếu bộ mã nguồn mở không chạy trong 2 tiếng |
| UART nhận sai ký tự trên board | Đồng bộ chân RX qua 2 flip-flop, lấy mẫu ở giữa bit, kiểm tra lại baud và chân trong file constraint |
| LED sáng ngược (duty 0% lại sáng nhất) | LED trên board là active-low: đảo tín hiệu PWM ở `top` |
| Không kịp ngày 3 | Ngày 4 là ngày dự phòng; README có thể viết ngắn gọn hơn |

### Phần mở rộng (không bắt buộc)

Nếu còn thời gian, em viết thêm module MAC int8: nhân hai số 8 bit có dấu rồi cộng dồn vào thanh ghi 32 bit, chỉ kiểm tra bằng testbench (không nạp lên board). Module này là phiên bản rất nhỏ của khối edge-AI trong chip Vin Microprocessor, mất khoảng 2 tiếng.
