// Top level for Tang Nano 9K: LED brightness over UART.
//
//   PC --uart_rx--> [uart_rx] --byte--> decode '0'..'9' --duty--> [pwm] --> LEDs
//                                          |
//   PC <--uart_tx-- [uart_tx] <---echo-----+
//
// - A byte '0'..'9' (0x30..0x39) sets the PWM duty to n * 10 % and is sent
//   back to the PC as confirmation. Every other byte is ignored: no echo,
//   duty unchanged.
// - The echo goes through a 1-byte holding register: if a new digit arrives
//   while uart_tx is still busy with the previous echo (PC slightly faster
//   than our 115384 baud), it waits there instead of being lost. If yet
//   another digit arrives before it could be sent, only the newest one is
//   echoed (the duty always follows the newest digit anyway).
// - The reset button is asynchronous to `clk`, so it goes through 2
//   flip-flops before driving the synchronous resets of the sub-modules.
//   After power-up the design is held in reset for 2 clocks.
// - The 6 LEDs are active-low: they all show the inverted PWM output.
//   After reset the duty is 0, so the LEDs are off.

`timescale 1ns / 1ps
`default_nettype none

module top #(
    parameter integer CLKS_PER_BIT = 234,   // 27 MHz / 115200 baud
    parameter integer STEP_CYCLES  = 2700   // 1 kHz PWM at 27 MHz
) (
    input  wire       clk,       // 27 MHz crystal
    input  wire       rst_n,     // button S2, active-low, asynchronous
    input  wire       uart_rx,   // from PC
    output wire       uart_tx,   // to PC
    output wire [5:0] led        // active-low
);

    // ------------------------------------------------------------ reset sync
    reg rst_meta = 1'b0;
    reg rst_sync = 1'b0;
    always @(posedge clk) begin
        rst_meta <= rst_n;
        rst_sync <= rst_meta;
    end

    // ------------------------------------------------------------ UART RX
    wire [7:0] rx_data;
    wire       rx_valid;

    uart_rx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_rx (
        .clk   (clk),
        .rst_n (rst_sync),
        .rx    (uart_rx),
        .data  (rx_data),
        .valid (rx_valid)
    );

    // ------------------------------------------------------------ decode
    wire       is_digit = (rx_data >= 8'h30) && (rx_data <= 8'h39);
    wire [7:0] digit    = rx_data - 8'h30;   // only meaningful when is_digit

    reg [3:0] duty = 4'd0;

    // echo holding register
    reg [7:0] echo_data    = 8'h00;
    reg       echo_pending = 1'b0;
    wire      tx_busy;
    wire      tx_start = echo_pending && !tx_busy;

    always @(posedge clk) begin
        if (!rst_sync) begin
            duty         <= 4'd0;
            echo_data    <= 8'h00;
            echo_pending <= 1'b0;
        end else begin
            if (tx_start)
                echo_pending <= 1'b0;        // uart_tx latches echo_data now
            if (rx_valid && is_digit) begin  // last assignment wins
                duty         <= digit[3:0];
                echo_data    <= rx_data;
                echo_pending <= 1'b1;
            end
        end
    end

    // ------------------------------------------------------------ UART TX
    uart_tx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_tx (
        .clk   (clk),
        .rst_n (rst_sync),
        .data  (echo_data),
        .start (tx_start),
        .tx    (uart_tx),
        .busy  (tx_busy)
    );

    // ------------------------------------------------------------ PWM
    wire pwm_out;

    pwm #(.STEP_CYCLES(STEP_CYCLES)) u_pwm (
        .clk     (clk),
        .rst_n   (rst_sync),
        .duty    (duty),
        .pwm_out (pwm_out)
    );

    assign led = {6{~pwm_out}};              // active-low LEDs

endmodule

`default_nettype wire
