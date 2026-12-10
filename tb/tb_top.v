// Self-checking testbench for top.v (whole system).
//
// PC side, as in the proposal: a `uart_tx` instance in the testbench drives
// the `uart_rx` pin of the design. It runs on its own 11.0592 MHz clock
// with 96 clocks per bit, i.e. exactly 115200 baud and not aligned to the
// 27 MHz FPGA clock, like a real USB-UART chip.
//
// The echo on the `uart_tx` pin of the design is decoded by a behavioral
// receiver (real time delays, 1 bit = 1e9 / 115200 ns, sampled in the
// middle of each bit), independent of uart_rx.v. Every echoed byte must
// match the next expected byte, and no unexpected byte may appear.
//
// Duty is measured on the LED pins: over exactly one PWM period
// (10 * STEP_CYCLES clocks) the number of clocks with the LEDs on
// (active-low -> 0) must be duty * STEP_CYCLES. All 6 LEDs must always be
// equal.
//
// To keep the simulation short the PWM runs with STEP_CYCLES = 270
// (10 kHz instead of 1 kHz); the UART timing is the real one.
//
// Tests:
//   - after reset: LEDs off (duty 0), no byte sent
//   - '0'..'9' one at a time: echo is the same character, duty = n
//   - characters that are not digits ('a', 'A', '/', ':', ' ', 0x00, 0xFF):
//     no echo, duty unchanged
//   - '3', 'x', '7', '1' back to back: echo "371", final duty 1
//   - reset button pressed while duty is 1: LEDs off again

`timescale 1ns / 1ps
`default_nettype none

module tb_top;

    localparam integer CLKS_PER_BIT = 234;           // FPGA side (27 MHz)
    localparam integer STEP_CYCLES  = 270;           // short PWM period for sim
    localparam integer PERIOD       = 10 * STEP_CYCLES;
    localparam integer PC_CLKS      = 96;            // 11.0592 MHz / 115200
    localparam real    BIT_NS       = 1.0e9 / 115200.0;
    localparam integer MAXQ         = 64;

    // ------------------------------------------------------------ clocks
    reg clk    = 1'b0;                               // 27 MHz
    reg pc_clk = 1'b0;                               // 11.0592 MHz
    always #18.519 clk    = ~clk;
    always #45.211 pc_clk = ~pc_clk;

    // ------------------------------------------------------------ DUT
    reg        rst_n = 1'b0;
    wire       line_pc_to_fpga;
    wire       line_fpga_to_pc;
    wire [5:0] led;

    top #(
        .CLKS_PER_BIT (CLKS_PER_BIT),
        .STEP_CYCLES  (STEP_CYCLES)
    ) dut (
        .clk     (clk),
        .rst_n   (rst_n),
        .uart_rx (line_pc_to_fpga),
        .uart_tx (line_fpga_to_pc),
        .led     (led)
    );

    // ------------------------------------------------------------ PC sender
    reg  [7:0] pc_data  = 8'h00;
    reg        pc_start = 1'b0;
    wire       pc_busy;

    uart_tx #(.CLKS_PER_BIT(PC_CLKS)) pc_tx (
        .clk   (pc_clk),
        .rst_n (1'b1),
        .data  (pc_data),
        .start (pc_start),
        .tx    (line_pc_to_fpga),
        .busy  (pc_busy)
    );

    // Send one byte and return at the end of its stop bit. Calling it again
    // right away sends the next frame back to back.
    task automatic pc_send(input [7:0] b);
        begin
            @(negedge pc_clk);
            pc_data  = b;
            pc_start = 1'b1;
            @(negedge pc_clk);
            pc_start = 1'b0;
            while (pc_busy) @(negedge pc_clk);
        end
    endtask

    // ------------------------------------------------------------ echo check
    reg [7:0] expq [0:MAXQ-1];
    integer   n_exp  = 0;      // bytes the design should echo
    integer   n_echo = 0;      // bytes echoed
    integer   errors = 0;

    task automatic expect_echo(input [7:0] b);
        begin
            expq[n_exp % MAXQ] = b;
            n_exp = n_exp + 1;
        end
    endtask

    // Behavioral 8N1 receiver on the FPGA's TX pin, PC timing.
    reg [7:0] echo_byte;
    integer   k;
    initial begin
        forever begin
            @(negedge line_fpga_to_pc);
            #(BIT_NS / 2);
            if (line_fpga_to_pc !== 1'b0) begin
                $display("  FAIL  glitch on uart_tx at %0t", $time);
                errors = errors + 1;
            end else begin
                for (k = 0; k < 8; k = k + 1) begin
                    #(BIT_NS);
                    echo_byte[k] = line_fpga_to_pc;  // LSB first
                end
                #(BIT_NS);
                if (line_fpga_to_pc !== 1'b1) begin
                    $display("  FAIL  bad stop bit on uart_tx at %0t", $time);
                    errors = errors + 1;
                end else if (n_echo >= n_exp) begin
                    $display("  FAIL  unexpected echo 0x%02h at %0t", echo_byte, $time);
                    errors = errors + 1;
                end else if (echo_byte !== expq[n_echo % MAXQ]) begin
                    $display("  FAIL  echo %0d: got 0x%02h expected 0x%02h",
                             n_echo, echo_byte, expq[n_echo % MAXQ]);
                    errors = errors + 1;
                end
                n_echo = n_echo + 1;
            end
        end
    end

    // Wait until every expected echo has arrived (or give up).
    task automatic wait_echoes(input string label);
        integer t;
        begin
            t = 0;
            while (n_echo < n_exp && t < 40) begin
                #(BIT_NS);
                t = t + 1;
            end
            if (n_echo != n_exp) begin
                $display("  FAIL  %s: %0d echo(es), expected %0d", label, n_echo, n_exp);
                errors = errors + 1;
            end
        end
    endtask

    // ------------------------------------------------------------ LED check
    // All 6 LEDs must always be equal.
    always @(posedge clk) begin
        if (rst_n && led !== 6'b000000 && led !== 6'b111111) begin
            $display("  FAIL  LEDs differ: %b at %0t", led, $time);
            errors = errors + 1;
        end
    end

    // Wait 2 PWM periods (new duty is taken at the start of a period), then
    // count the clocks with LEDs on during exactly one period.
    task automatic check_duty(input string label, input integer n);
        integer c, on;
        begin
            repeat (2 * PERIOD) @(posedge clk);
            on = 0;
            for (c = 0; c < PERIOD; c = c + 1) begin
                @(posedge clk);
                if (led === 6'b000000) on = on + 1;
            end
            if (on == n * STEP_CYCLES && dut.duty == n) begin
                $display("  ok    %-12s duty %0d -> LEDs on %4d / %0d clocks (%0d %%)",
                         label, n, on, PERIOD, n * 10);
            end else begin
                $display("  FAIL  %-12s expected duty %0d (%0d clocks on), got %0d clocks, dut.duty=%0d",
                         label, n, n * STEP_CYCLES, on, dut.duty);
                errors = errors + 1;
            end
        end
    endtask

    // ------------------------------------------------------------ stimulus
    integer i, n0;
    reg [7:0] junk [0:6];

    initial begin
        $dumpfile("tb_top.vcd");
        $dumpvars(0, tb_top);

        $display("tb_top: CLKS_PER_BIT=%0d, STEP_CYCLES=%0d, PC at 115200 baud",
                 CLKS_PER_BIT, STEP_CYCLES);

        repeat (5) @(negedge clk);
        rst_n = 1'b1;

        $display("-- after reset");
        check_duty("reset", 0);

        $display("-- '0'..'9' one at a time");
        for (i = 0; i < 10; i = i + 1) begin
            expect_echo(8'h30 + i[7:0]);
            pc_send(8'h30 + i[7:0]);
            wait_echoes("digit");
            check_duty({"'", 8'h30 + i[7:0], "'"}, i);
        end
        $display("  ok    %0d echoes, each the same character", n_echo);

        $display("-- characters that are not digits");
        junk[0] = "a"; junk[1] = "A"; junk[2] = "/"; junk[3] = ":";
        junk[4] = " "; junk[5] = 8'h00; junk[6] = 8'hFF;
        n0 = n_echo;
        for (i = 0; i < 7; i = i + 1)
            pc_send(junk[i]);
        #(15 * BIT_NS);
        if (n_echo != n0) begin
            $display("  FAIL  non-digits were echoed");
            errors = errors + 1;
        end else begin
            $display("  ok    7 non-digits ignored, no echo");
        end
        check_duty("non-digits", 9);

        $display("-- '3' 'x' '7' '1' back to back");
        expect_echo("3"); expect_echo("7"); expect_echo("1");
        pc_send("3"); pc_send("x"); pc_send("7"); pc_send("1");
        wait_echoes("back to back");
        $display("  ok    echo \"371\"");
        check_duty("burst", 1);

        $display("-- reset button");
        @(negedge clk) rst_n = 1'b0;
        repeat (20) @(negedge clk);
        rst_n = 1'b1;
        check_duty("reset", 0);

        #(5 * BIT_NS);
        if (errors == 0 && n_echo == n_exp)
            $display("PASS: tb_top, %0d echoes, 13 duty checks", n_echo);
        else
            $display("FAIL: tb_top, %0d errors, %0d echoes expected, %0d received",
                     errors, n_exp, n_echo);
        $finish;
    end

    // Safety net in case the test hangs
    initial begin
        #50_000_000;
        $display("FAIL: tb_top timeout");
        $finish;
    end

endmodule

`default_nettype wire
