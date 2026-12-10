// Self-checking testbench for examples/breathing/breathing.v
//
// Uses a tiny TICK_CYCLES so a breath takes only a few hundred clocks, then
// checks that:
//   - the duty level follows 0,1,...,10,9,...,1,0,1,... for 3 full breaths
//     and each level is held exactly TICK_CYCLES clocks
//   - all 6 LEDs equal ~pwm_out (active-low) on every clock
//
// Run from the repo root:
//   iverilog -g2012 -Wall -s tb_breathing -o build/tb_breathing.vvp \
//     examples/breathing/tb_breathing.v examples/breathing/breathing.v rtl/pwm.v
//   vvp -n build/tb_breathing.vvp

`timescale 1ns / 1ps
`default_nettype none

module tb_breathing;

    localparam integer TICK = 5;    // clocks per level in simulation
    localparam integer STEP = 2;    // pwm slot length in simulation
    localparam integer N    = 3 * 20 + 1;   // levels to check (3 breaths + 1)

    reg        clk   = 1'b0;
    reg        rst_n = 1'b0;
    wire [5:0] led;

    integer errors = 0;
    integer i, k, expected;

    breathing #(.TICK_CYCLES(TICK), .STEP_CYCLES(STEP)) dut (
        .clk   (clk),
        .rst_n (rst_n),
        .led   (led)
    );

    always #18.519 clk = ~clk;

    // LEDs must always be the inverted PWM output, all 6 the same
    always @(negedge clk)
        if (rst_n && led !== {6{~dut.pwm_out}}) begin
            $display("  FAIL  t=%0t led=%b pwm_out=%b", $time, led, dut.pwm_out);
            errors = errors + 1;
        end

    initial begin
        $dumpfile("tb_breathing.vcd");
        $dumpvars(0, tb_breathing);

        repeat (3) @(negedge clk);
        rst_n = 1'b1;

        for (i = 0; i < N; i = i + 1) begin
            // triangle wave with period 20: 0..10 then 9..1
            expected = (i % 20 <= 10) ? (i % 20) : 20 - (i % 20);
            for (k = 0; k < TICK; k = k + 1) begin
                if (dut.level !== expected[3:0]) begin
                    $display("  FAIL  level #%0d clock %0d: got %0d, expected %0d",
                             i, k, dut.level, expected);
                    errors = errors + 1;
                end
                @(negedge clk);
            end
        end

        if (errors == 0)
            $display("PASS: tb_breathing, %0d levels checked", N);
        else
            $display("FAIL: tb_breathing, %0d errors", errors);
        $finish;
    end

endmodule

`default_nettype wire
