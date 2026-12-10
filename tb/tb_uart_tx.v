// Self-checking testbench for uart_tx.v
//
// A driver process sends bytes through the start/busy handshake, and an
// independent checker process watches only the `tx` pin, like a receiver
// on the PC side would. For every frame the checker samples `tx` on every
// clock and compares it with the ideal 8N1 waveform:
//   start bit (0) for exactly CLKS clocks,
//   8 data bits, LSB first, each exactly CLKS clocks,
//   stop bit (1) for at least CLKS clocks,
// and checks that `busy` is high for the whole frame and low right after.
// It decodes the byte from the middle of each bit and compares it with the
// byte the driver sent. PASS is printed only if every frame matched and
// the number of frames equals the number of bytes sent.
//
// Tests:
//   - tx idle high after reset, `start` during reset is ignored
//   - bytes 0x00, 0x55, 0xFF and random bytes (fixed seed)
//   - `start` pulsed while busy is ignored (the frame is not corrupted
//     and no extra frame is sent)
//   - back-to-back frames: next `start` on the first clock busy is low
//
// The real CLKS_PER_BIT = 234 is used (27 MHz, 115200 baud).

`timescale 1ns / 1ps
`default_nettype none

module tb_uart_tx;

    localparam integer CLKS  = 234;          // clocks per bit
    localparam integer FRAME = 10 * CLKS;    // clocks per frame
    localparam integer MAXQ  = 64;

    reg        clk   = 1'b0;
    reg        rst_n = 1'b0;
    reg  [7:0] data  = 8'h00;
    reg        start = 1'b0;
    wire       tx;
    wire       busy;

    // bytes the driver has handed to uart_tx, in order (simple FIFO)
    reg [7:0] expq [0:MAXQ-1];
    integer   n_sent    = 0;
    integer   n_checked = 0;
    integer   errors    = 0;
    integer   seed      = 32'h2026_1211;
    integer   i;

    uart_tx #(.CLKS_PER_BIT(CLKS)) dut (
        .clk   (clk),
        .rst_n (rst_n),
        .data  (data),
        .start (start),
        .tx    (tx),
        .busy  (busy)
    );

    // 27 MHz clock (period ~37.037 ns)
    always #18.519 clk = ~clk;

    // ------------------------------------------------------------ driver
    // Wait until uart_tx is free, then pulse `start` for one clock.
    // Inputs change on the falling edge so they are stable at posedge.
    task automatic send(input [7:0] b);
        begin
            while (busy !== 1'b0) @(negedge clk);
            data  = b;
            start = 1'b1;
            expq[n_sent % MAXQ] = b;
            n_sent = n_sent + 1;
            @(negedge clk);
            start = 1'b0;
        end
    endtask

    // Wait for the current frame to finish (busy back to 0).
    task automatic wait_idle;
        begin
            @(negedge clk);
            while (busy !== 1'b0) @(negedge clk);
        end
    endtask

    // ------------------------------------------------------------ checker
    // Runs forever. On the first clock where tx is low it checks one whole
    // frame, sampling at every falling edge.
    initial begin : frame_check
        integer bit_n, k, bad, busy_bad;
        reg [7:0] exp_b, got_b;
        reg       exp_bit;
        forever begin
            @(negedge clk);
            if (rst_n === 1'b1 && tx === 1'b0) begin
                bad      = 0;
                busy_bad = 0;
                got_b    = 8'h00;
                if (n_checked < n_sent) begin
                    exp_b = expq[n_checked % MAXQ];
                end else begin
                    exp_b = 8'hxx;
                    $display("  FAIL  frame started but no byte was sent");
                    errors = errors + 1;
                end
                // 10 bits: start, d0..d7, stop. This negedge is clock 0.
                for (bit_n = 0; bit_n < 10; bit_n = bit_n + 1) begin
                    exp_bit = (bit_n == 0) ? 1'b0 :
                              (bit_n == 9) ? 1'b1 : exp_b[bit_n - 1];
                    for (k = 0; k < CLKS; k = k + 1) begin
                        if (tx !== exp_bit) bad = bad + 1;
                        if (busy !== 1'b1)  busy_bad = busy_bad + 1;
                        if (k == CLKS / 2 && bit_n >= 1 && bit_n <= 8)
                            got_b[bit_n - 1] = tx;   // decode at mid-bit
                        if (!(bit_n == 9 && k == CLKS - 1))
                            @(negedge clk);
                    end
                end
                // one clock after the stop bit: tx still high, busy low
                @(negedge clk);
                if (tx !== 1'b1)   bad = bad + 1;
                if (busy !== 1'b0) busy_bad = busy_bad + 1;

                if (bad == 0 && busy_bad == 0 && got_b === exp_b) begin
                    $display("  ok    frame %2d: 0x%02h  start + 8 data (LSB first) + stop, %0d clocks/bit",
                             n_checked, got_b, CLKS);
                end else begin
                    $display("  FAIL  frame %2d: got 0x%02h expected 0x%02h, %0d wrong tx samples, %0d wrong busy samples",
                             n_checked, got_b, exp_b, bad, busy_bad);
                    errors = errors + 1;
                end
                n_checked = n_checked + 1;
            end
        end
    end

    // ------------------------------------------------------------ stimulus
    initial begin
        $dumpfile("tb_uart_tx.vcd");
        $dumpvars(0, tb_uart_tx);

        $display("tb_uart_tx: CLKS_PER_BIT=%0d, frame=%0d clocks", CLKS, FRAME);

        // `start` during reset must be ignored
        @(negedge clk);
        data  = 8'hA5;
        start = 1'b1;
        repeat (3) @(negedge clk);
        start = 1'b0;
        rst_n = 1'b1;
        repeat (20) @(negedge clk);
        if (tx !== 1'b1 || busy !== 1'b0) begin
            $display("  FAIL  after reset: tx=%b busy=%b (expected 1, 0)", tx, busy);
            errors = errors + 1;
        end else begin
            $display("  ok    after reset: tx idle high, not busy");
        end

        // Bytes from the proposal, with idle time between frames
        send(8'h00); wait_idle; repeat (50) @(negedge clk);
        send(8'h55); wait_idle; repeat (50) @(negedge clk);
        send(8'hFF); wait_idle; repeat (50) @(negedge clk);
        for (i = 0; i < 4; i = i + 1) begin
            send($random(seed));
            wait_idle;
            repeat (50) @(negedge clk);
        end

        // `start` while busy: must be ignored, frame stays 0x3C
        send(8'h3C);
        repeat (3 * CLKS) @(negedge clk);
        data  = 8'hC3;
        start = 1'b1;
        @(negedge clk);
        start = 1'b0;
        wait_idle;
        repeat (50) @(negedge clk);

        // Back to back: next start on the first clock busy is low
        send(8'h30);   // '0'
        send(8'h35);   // '5'
        send(8'h39);   // '9'
        wait_idle;
        repeat (3 * CLKS) @(negedge clk);   // make sure no extra frame

        if (errors == 0 && n_checked == n_sent)
            $display("PASS: tb_uart_tx, %0d frames checked", n_checked);
        else
            $display("FAIL: tb_uart_tx, %0d errors, %0d bytes sent, %0d frames seen",
                     errors, n_sent, n_checked);
        $finish;
    end

    // Safety net in case the test hangs
    initial begin
        #5_000_000;
        $display("FAIL: tb_uart_tx timeout");
        $finish;
    end

endmodule

`default_nettype wire
