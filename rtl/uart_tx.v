// UART transmitter, 8N1 (1 start bit, 8 data bits LSB first, 1 stop bit).
//
// Each bit lasts CLKS_PER_BIT clocks:
//   CLKS_PER_BIT = f_clk / baud = 27_000_000 / 115_200 = 234.375 -> 234
//   (baud error ~0.16 %, well inside what UART tolerates)
//
// Handshake:
//   - When `busy` is low, a one-clock `start` pulse latches `data` and
//     starts a frame. `start` is ignored while `busy` is high, so the
//     byte being sent can never be corrupted.
//   - `busy` goes high on the clock after `start` and stays high for the
//     whole frame (10 * CLKS_PER_BIT clocks), until the end of the stop bit.
//   - If `start` is held high (or pulsed again right when `busy` falls)
//     frames are sent back to back, with a stop bit of CLKS_PER_BIT + 1
//     clocks (a longer stop bit is always allowed by UART).
//
// `tx` comes straight from a flip-flop (no glitches) and idles high.

`timescale 1ns / 1ps
`default_nettype none

module uart_tx #(
    parameter integer CLKS_PER_BIT = 234   // clocks per bit, must be >= 2
) (
    input  wire       clk,
    input  wire       rst_n,     // synchronous, active-low
    input  wire [7:0] data,      // byte to send, latched on `start`
    input  wire       start,     // 1-clock pulse, ignored while busy
    output reg        tx    = 1'b1,
    output reg        busy  = 1'b0
);

    localparam integer W = (CLKS_PER_BIT > 1) ? $clog2(CLKS_PER_BIT) : 1;

    reg [W-1:0] baud_cnt = {W{1'b0}};  // clock counter inside one bit
    reg [3:0]   bit_idx  = 4'd0;       // 0 = start, 1..8 = data, 9 = stop
    reg [8:0]   shreg    = 9'h1FF;     // bits still to send: {stop, d7..d0}

    always @(posedge clk) begin
        if (!rst_n) begin
            tx       <= 1'b1;
            busy     <= 1'b0;
            baud_cnt <= {W{1'b0}};
            bit_idx  <= 4'd0;
            shreg    <= 9'h1FF;
        end else if (!busy) begin
            if (start) begin
                shreg    <= {1'b1, data};   // stop bit goes out after d7
                tx       <= 1'b0;           // start bit
                busy     <= 1'b1;
                baud_cnt <= {W{1'b0}};
                bit_idx  <= 4'd0;
            end
        end else if (baud_cnt == CLKS_PER_BIT - 1) begin
            // end of the current bit
            baud_cnt <= {W{1'b0}};
            if (bit_idx == 4'd9) begin
                busy <= 1'b0;               // stop bit done, tx stays high
            end else begin
                tx      <= shreg[0];        // next bit, LSB first
                shreg   <= {1'b1, shreg[8:1]};
                bit_idx <= bit_idx + 4'd1;
            end
        end else begin
            baud_cnt <= baud_cnt + 1'b1;
        end
    end

endmodule

`default_nettype wire
