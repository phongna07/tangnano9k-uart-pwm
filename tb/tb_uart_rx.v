// Self-checking testbench for uart_rx.v
//
// The testbench plays the PC: it drives the `rx` pin with 8N1 frames using
// real time delays (1 bit = 1e9 / baud ns), so the frames are not aligned
// to the FPGA clock and the baud is exactly 115200, while uart_rx counts
// 234 clocks per bit (27 MHz / 234 = 115384.6 baud, 0.16 % off). This is
// the same situation as on the real board.
//
// A monitor process checks, on every clock:
//   - `valid` is never high for 2 clocks in a row (1-clock pulse)
//   - on each `valid` pulse, `data` equals the next expected byte
//   - `data` never changes without a `valid` pulse
// PASS is printed only if there were no errors and the number of `valid`
// pulses equals the number of good frames sent.
//
// Tests:
//   - bytes 0x00, 0x55, 0xFF and random bytes (fixed seed), idle between
//   - '0'..'9' back to back (1 stop bit, no idle time)
//   - sender baud 3 % too fast and 3 % too slow, back to back
//   - a short low glitch on an idle line: no byte
//   - framing error (stop bit low) followed by a break (line held low):
//     no byte, and the next good frame is received normally

`timescale 1ns / 1ps
`default_nettype none

module tb_uart_rx;

    localparam integer CLKS    = 234;                // clocks per bit in uart_rx
    localparam real    BAUD    = 115200.0;
    localparam real    BIT_NS  = 1.0e9 / BAUD;       // 8680.6 ns
    localparam integer MAXQ    = 64;

    reg        clk   = 1'b0;
    reg        rst_n = 1'b0;
    reg        rx    = 1'b1;
    wire [7:0] data;
    wire       valid;

    reg [7:0] expq [0:MAXQ-1];
    integer   n_exp   = 0;     // good frames sent
    integer   n_valid = 0;     // valid pulses seen
    integer   errors  = 0;
    integer   seed    = 32'h2026_1211;
    integer   i;

    uart_rx #(.CLKS_PER_BIT(CLKS)) dut (
        .clk   (clk),
        .rst_n (rst_n),
        .rx    (rx),
        .data  (data),
        .valid (valid)
    );

    // 27 MHz clock (period ~37.037 ns)
    always #18.519 clk = ~clk;

    // ------------------------------------------------------------ PC side
    // Send one 8N1 frame with the given bit time. `stop` is the value of
    // the stop bit (1 = good frame, 0 = framing error). Good frames are
    // pushed to the expected queue.
    task automatic send_frame(input [7:0] b, input real bit_ns, input stop);
        integer k;
        begin
            if (stop) begin
                expq[n_exp % MAXQ] = b;
                n_exp = n_exp + 1;
            end
            rx = 1'b0;                       // start bit
            #(bit_ns);
            for (k = 0; k < 8; k = k + 1) begin
                rx = b[k];                   // LSB first
                #(bit_ns);
            end
            rx = stop;                       // stop bit
            #(bit_ns);
            rx = 1'b1;
        end
    endtask

    task automatic send(input [7:0] b);
        send_frame(b, BIT_NS, 1'b1);
    endtask

    task automatic idle(input real ns);
        begin
            rx = 1'b1;
            #(ns);
        end
    endtask

    // ------------------------------------------------------------ monitor
    reg [7:0] data_prev  = 8'h00;
    reg       valid_prev = 1'b0;

    always @(posedge clk) begin
        if (rst_n) begin
            if (valid === 1'b1 && valid_prev === 1'b1) begin
                $display("  FAIL  valid high for more than 1 clock at %0t", $time);
                errors = errors + 1;
            end
            if (valid === 1'b1) begin
                if (n_valid >= n_exp) begin
                    $display("  FAIL  unexpected byte 0x%02h at %0t", data, $time);
                    errors = errors + 1;
                end else if (data !== expq[n_valid % MAXQ]) begin
                    $display("  FAIL  byte %2d: got 0x%02h expected 0x%02h",
                             n_valid, data, expq[n_valid % MAXQ]);
                    errors = errors + 1;
                end else begin
                    $display("  ok    byte %2d: 0x%02h  valid for 1 clock", n_valid, data);
                end
                n_valid = n_valid + 1;
            end else if (data !== data_prev) begin
                $display("  FAIL  data changed to 0x%02h without valid at %0t", data, $time);
                errors = errors + 1;
            end
        end
        data_prev  = data;
        valid_prev = valid;
    end

    // Check that exactly `n` more valid pulses arrived since `n0`.
    task automatic expect_count(input string label, input integer n0, input integer n);
        begin
            if (n_valid - n0 == n) begin
                $display("  ok    %s: %0d byte(s) received", label, n);
            end else begin
                $display("  FAIL  %s: %0d byte(s) received, expected %0d",
                         label, n_valid - n0, n);
                errors = errors + 1;
            end
        end
    endtask

    // ------------------------------------------------------------ stimulus
    integer n0;

    initial begin
        $dumpfile("tb_uart_rx.vcd");
        $dumpvars(0, tb_uart_rx);

        $display("tb_uart_rx: CLKS_PER_BIT=%0d, sender bit time %.1f ns", CLKS, BIT_NS);

        repeat (5) @(negedge clk);
        rst_n = 1'b1;
        idle(3 * BIT_NS);

        // Bytes from the proposal, idle time between frames
        $display("-- single bytes at 115200 baud");
        n0 = n_valid;
        send(8'h00); idle(2 * BIT_NS);
        send(8'h55); idle(2 * BIT_NS);
        send(8'hFF); idle(2 * BIT_NS);
        for (i = 0; i < 4; i = i + 1) begin
            send($random(seed));
            idle(1.37 * BIT_NS);             // odd gap: not a whole bit
        end
        idle(2 * BIT_NS);
        expect_count("single bytes", n0, 7);

        // '0'..'9' back to back, as typed/pasted in the terminal
        $display("-- '0'..'9' back to back");
        n0 = n_valid;
        for (i = 0; i < 10; i = i + 1)
            send(8'h30 + i[7:0]);
        idle(2 * BIT_NS);
        expect_count("back to back", n0, 10);

        // Sender clock off by +-3 %
        $display("-- sender baud +3 %% and -3 %%");
        n0 = n_valid;
        send_frame(8'hA5, BIT_NS / 1.03, 1'b1);
        send_frame(8'h5A, BIT_NS / 1.03, 1'b1);
        send_frame(8'h81, BIT_NS / 1.03, 1'b1);
        idle(2 * BIT_NS);
        send_frame(8'hA5, BIT_NS * 1.03, 1'b1);
        send_frame(8'h5A, BIT_NS * 1.03, 1'b1);
        send_frame(8'h81, BIT_NS * 1.03, 1'b1);
        idle(2 * BIT_NS);
        expect_count("baud +-3 %", n0, 6);

        // Glitch shorter than half a bit: must not start a frame
        $display("-- glitch on idle line");
        n0 = n_valid;
        rx = 1'b0;
        #(0.3 * BIT_NS);
        rx = 1'b1;
        idle(12 * BIT_NS);
        expect_count("glitch", n0, 0);

        // Framing error, then the line stays low (break) for 3 bits.
        // Nothing must be received; the next good frame must be.
        $display("-- framing error + break, then a good byte");
        n0 = n_valid;
        send_frame(8'h42, BIT_NS, 1'b0);
        rx = 1'b0;
        #(3 * BIT_NS);
        idle(2 * BIT_NS);
        expect_count("framing error", n0, 0);
        n0 = n_valid;
        send(8'h37);
        idle(2 * BIT_NS);
        expect_count("after framing error", n0, 1);

        if (errors == 0 && n_valid == n_exp)
            $display("PASS: tb_uart_rx, %0d bytes received", n_valid);
        else
            $display("FAIL: tb_uart_rx, %0d errors, %0d good frames sent, %0d bytes received",
                     errors, n_exp, n_valid);
        $finish;
    end

    // Safety net in case the test hangs
    initial begin
        #10_000_000;
        $display("FAIL: tb_uart_rx timeout");
        $finish;
    end

endmodule

`default_nettype wire
