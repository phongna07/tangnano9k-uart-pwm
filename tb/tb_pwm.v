// Self-checking testbench for pwm.v
//
// For every PWM period the testbench samples pwm_out once per clock and
// compares it with the ideal waveform: high for the first duty*STEP clocks,
// low for the rest. It reports the number of high clocks per period and
// prints PASS at the end only if every period matched exactly.
//
// Tests:
//   - duty 0 % right after reset
//   - duty 0 %, 50 %, 90 % (the cases in the proposal)
//   - duty changed in the middle of a period (low part and high part):
//     the current period must keep the old duty, the next one uses the new
//   - duty 10 -> 100 %
//   - sweep of all duty values 0..9
//
// A small STEP is used so the simulation is fast; the logic is the same
// for the real STEP_CYCLES = 2700.

`timescale 1ns / 1ps
`default_nettype none

module tb_pwm;

    localparam integer STEP   = 4;           // clocks per slot in simulation
    localparam integer PERIOD = 10 * STEP;   // clocks per PWM period

    reg        clk   = 1'b0;
    reg        rst_n = 1'b0;
    reg  [3:0] duty  = 4'd0;
    wire       pwm_out;

    integer errors  = 0;
    integer periods = 0;
    integer d;

    pwm #(.STEP_CYCLES(STEP)) dut (
        .clk     (clk),
        .rst_n   (rst_n),
        .duty    (duty),
        .pwm_out (pwm_out)
    );

    // 27 MHz clock (period ~37.037 ns)
    always #18.519 clk = ~clk;

    // Check one whole PWM period. Must be called on a falling edge that is
    // the first clock of a period; returns on the first clock of the next one.
    //   exp_duty  : duty value this period must show
    //   change_at : clock index inside the period where `duty` is changed
    //   next_duty : value written to `duty` at that clock
    task automatic check_period(input string  label,
                                input integer exp_duty,
                                input integer change_at,
                                input [3:0]   next_duty);
        integer i, highs, mismatches, exp_highs;
        begin
            exp_highs  = ((exp_duty >= 10) ? 10 : exp_duty) * STEP;
            highs      = 0;
            mismatches = 0;
            for (i = 0; i < PERIOD; i = i + 1) begin
                if (i == change_at)
                    duty = next_duty;
                if (pwm_out === 1'b1)
                    highs = highs + 1;
                if (pwm_out !== (i < exp_highs))
                    mismatches = mismatches + 1;
                @(negedge clk);
            end
            periods = periods + 1;
            if (highs == exp_highs && mismatches == 0) begin
                $display("  ok    %-36s high %2d/%0d clocks", label, highs, PERIOD);
            end else begin
                $display("  FAIL  %-36s high %2d/%0d clocks (expected %0d), %0d wrong samples",
                         label, highs, PERIOD, exp_highs, mismatches);
                errors = errors + 1;
            end
        end
    endtask

    initial begin
        $dumpfile("tb_pwm.vcd");
        $dumpvars(0, tb_pwm);

        $display("tb_pwm: STEP=%0d clocks, PERIOD=%0d clocks", STEP, PERIOD);

        // Hold reset for a few clocks, release on a falling edge.
        // The first clock after release is the first clock of a period.
        repeat (3) @(negedge clk);
        rst_n = 1'b1;

        // duty_q is 0 after reset; set duty=0 for the next period too
        check_period("after reset            -> 0%",  0, 0,          4'd0);
        check_period("duty 0                 -> 0%",  0, 0,          4'd5);
        check_period("duty 5                 -> 50%", 5, 0,          4'd9);
        check_period("duty 9                 -> 90%", 9, 0,          4'd2);

        // Change to a larger duty while the output is already low:
        // a design without double buffering would go high again here.
        check_period("duty 2, set 9 mid-period (low)",  2, PERIOD / 2, 4'd9);
        check_period("duty 9 applied next period",      9, 0,          4'd9);

        // Change to a smaller duty while the output is still high:
        // a design without double buffering would cut the pulse short.
        check_period("duty 9, set 2 mid-period (high)", 9, STEP,       4'd2);
        check_period("duty 2 applied next period",      2, 0,          4'd10);

        check_period("duty 10                -> 100%", 10, 0,          4'd0);
        check_period("duty 0 again           -> 0%",   0, 0,           4'd0);

        // Sweep every value the top module can send (0..9)
        for (d = 0; d <= 9; d = d + 1)
            check_period($sformatf("sweep duty %0d -> %0d%%", d, d * 10),
                         d, 0, (d == 9) ? 4'd0 : d[3:0] + 4'd1);

        if (errors == 0)
            $display("PASS: tb_pwm, %0d periods checked", periods);
        else
            $display("FAIL: tb_pwm, %0d of %0d periods wrong", errors, periods);
        $finish;
    end

    // Safety net in case the test hangs
    initial begin
        #1_000_000;
        $display("FAIL: tb_pwm timeout");
        $finish;
    end

endmodule

`default_nettype wire
