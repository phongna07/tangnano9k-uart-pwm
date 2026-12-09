// PWM generator with 10 duty steps (0%, 10%, ..., 90%, 100%).
//
// One PWM period is split into 10 slots, each slot lasts STEP_CYCLES clocks:
//   period = 10 * STEP_CYCLES clocks
//   f_pwm  = f_clk / (10 * STEP_CYCLES)     (27 MHz / 27000 = 1 kHz by default)
//
// The output is high during the first `duty` slots of each period:
//   duty = 0      -> always low   (0%)
//   duty = n      -> n * 10 %     (n = 1..9)
//   duty >= 10    -> always high  (100%)
//
// `duty` is sampled only at the start of each period (double buffering), so
// changing it in the middle of a period never produces a cut-short or
// stretched pulse: the current period finishes with the old value and the
// new value takes effect from the next period.
//
// After reset the stored duty is 0, so the first period is always low.
// The output is active-high; invert it outside for the active-low LEDs.

`timescale 1ns / 1ps
`default_nettype none

module pwm #(
    parameter integer STEP_CYCLES = 2700   // clocks per slot, must be >= 2
) (
    input  wire       clk,
    input  wire       rst_n,     // synchronous, active-low
    input  wire [3:0] duty,      // 0..9 -> 0..90 %, >= 10 -> 100 %
    output wire       pwm_out
);

    localparam integer SLOTS = 10;
    localparam integer W     = (STEP_CYCLES > 1) ? $clog2(STEP_CYCLES) : 1;

    reg [W-1:0] step   = {W{1'b0}};  // clock counter inside one slot
    reg [3:0]   slot   = 4'd0;       // which slot of the period (0..9)
    reg [3:0]   duty_q = 4'd0;       // duty latched at the start of the period

    always @(posedge clk) begin
        if (!rst_n) begin
            step   <= {W{1'b0}};
            slot   <= 4'd0;
            duty_q <= 4'd0;
        end else if (step == STEP_CYCLES - 1) begin
            step <= {W{1'b0}};
            if (slot == SLOTS - 1) begin
                slot   <= 4'd0;
                duty_q <= duty;          // new period -> take the new duty
            end else begin
                slot   <= slot + 4'd1;
            end
        end else begin
            step <= step + 1'b1;
        end
    end

    // High while the current slot is below the duty threshold.
    assign pwm_out = (slot < duty_q);

endmodule

`default_nettype wire
