// Breathing LED for Tang Nano 9K, built on rtl/pwm.v.
//
// The duty sent to `pwm` ramps up and down in a triangle:
//   0, 1, 2, ..., 9, 10, 9, ..., 2, 1, 0, 1, ...   (0 % .. 100 %)
// Each level is held for TICK_CYCLES clocks, so one full breath
// (dark -> bright -> dark) lasts 20 * TICK_CYCLES clocks:
//   27 MHz, TICK_CYCLES = 3_375_000 -> 125 ms per level, 2.5 s per breath.
//
// pwm runs at 1 kHz (STEP_CYCLES = 2700), far above what the eye can see,
// so the LED looks dimmer or brighter instead of blinking.
// pwm has only 11 levels, so the ramp moves in small visible steps.
//
// All 6 LEDs breathe together. LEDs are active-low, so pwm_out is inverted.
// Hold button S2 (rst_n) to restart from dark.

`timescale 1ns / 1ps
`default_nettype none

module breathing #(
    parameter integer TICK_CYCLES = 3_375_000,  // clocks per duty level
    parameter integer STEP_CYCLES = 2700        // passed to pwm (1 kHz PWM)
) (
    input  wire       clk,
    input  wire       rst_n,
    output wire [5:0] led
);

    localparam integer MAX_LEVEL = 10;          // pwm: duty >= 10 -> 100 %
    localparam integer TW = $clog2(TICK_CYCLES);

    reg [TW-1:0] tick  = {TW{1'b0}};
    reg [3:0]    level = 4'd0;
    reg          up    = 1'b1;                  // 1: getting brighter

    always @(posedge clk) begin
        if (!rst_n) begin
            tick  <= {TW{1'b0}};
            level <= 4'd0;
            up    <= 1'b1;
        end else if (tick == TICK_CYCLES - 1) begin
            tick <= {TW{1'b0}};
            if (up) begin
                if (level == MAX_LEVEL - 1) up <= 1'b0;   // next is the top
                level <= level + 4'd1;
            end else begin
                if (level == 4'd1) up <= 1'b1;            // next is the bottom
                level <= level - 4'd1;
            end
        end else begin
            tick <= tick + 1'b1;
        end
    end

    wire pwm_out;

    pwm #(.STEP_CYCLES(STEP_CYCLES)) u_pwm (
        .clk     (clk),
        .rst_n   (rst_n),
        .duty    (level),
        .pwm_out (pwm_out)
    );

    assign led = {6{~pwm_out}};                 // active-low LEDs

endmodule

`default_nettype wire
