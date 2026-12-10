// UART receiver, 8N1 (1 start bit, 8 data bits LSB first, 1 stop bit).
//
// Each bit lasts CLKS_PER_BIT clocks (27 MHz / 115200 baud -> 234).
//
// How it works:
//   1. `rx` comes from another clock domain (the PC), so it first goes
//      through 2 flip-flops to avoid metastability.
//   2. IDLE: wait for the line to go low (falling edge of the start bit).
//   3. START: wait half a bit and look again. Still low -> real start bit,
//      and we are now in the middle of it. High -> it was a glitch, go back.
//   4. DATA: every CLKS_PER_BIT clocks we are in the middle of the next
//      bit; shift it in (LSB first). 8 times.
//   5. STOP: one more bit time to the middle of the stop bit.
//        high -> good frame: `data` <= byte, `valid` high for 1 clock.
//        low  -> framing error: byte dropped, wait for the line to go high
//                again (so a held-low line / break is not read as 0x00s).
//      Going back to IDLE in the middle of the stop bit leaves half a bit
//      of margin to catch the next start bit, so back-to-back bytes and a
//      sender whose baud is a bit off both work.
//
// `data` keeps the last good byte until the next one arrives.

`timescale 1ns / 1ps
`default_nettype none

module uart_rx #(
    parameter integer CLKS_PER_BIT = 234   // clocks per bit, must be >= 4
) (
    input  wire       clk,
    input  wire       rst_n,     // synchronous, active-low
    input  wire       rx,        // serial input, idles high
    output reg  [7:0] data  = 8'h00,
    output reg        valid = 1'b0   // 1-clock pulse when `data` is new
);

    localparam integer W    = $clog2(CLKS_PER_BIT);
    localparam integer HALF = CLKS_PER_BIT / 2;

    localparam [2:0] S_IDLE  = 3'd0,
                     S_START = 3'd1,
                     S_DATA  = 3'd2,
                     S_STOP  = 3'd3,
                     S_WAIT  = 3'd4;   // framing error: wait for line high

    // 2-FF synchronizer, starts high (= idle line) so power-up is clean
    reg rx_meta = 1'b1;
    reg rx_sync = 1'b1;
    always @(posedge clk) begin
        rx_meta <= rx;
        rx_sync <= rx_meta;
    end

    reg [2:0]   state   = S_IDLE;
    reg [W-1:0] cnt     = {W{1'b0}};   // clock counter inside one bit
    reg [2:0]   bit_idx = 3'd0;        // data bit being received (0..7)
    reg [7:0]   shreg   = 8'h00;

    always @(posedge clk) begin
        valid <= 1'b0;                 // default: pulse lasts 1 clock
        if (!rst_n) begin
            state   <= S_IDLE;
            cnt     <= {W{1'b0}};
            bit_idx <= 3'd0;
            shreg   <= 8'h00;
            data    <= 8'h00;
        end else begin
            case (state)
                S_IDLE: begin
                    cnt <= {W{1'b0}};
                    if (!rx_sync)
                        state <= S_START;
                end

                S_START: begin
                    if (cnt == HALF - 1) begin
                        cnt <= {W{1'b0}};
                        if (!rx_sync) begin      // still low: real start bit
                            bit_idx <= 3'd0;
                            state   <= S_DATA;
                        end else begin           // glitch
                            state   <= S_IDLE;
                        end
                    end else begin
                        cnt <= cnt + 1'b1;
                    end
                end

                S_DATA: begin
                    if (cnt == CLKS_PER_BIT - 1) begin
                        cnt   <= {W{1'b0}};
                        shreg <= {rx_sync, shreg[7:1]};   // LSB first
                        if (bit_idx == 3'd7)
                            state <= S_STOP;
                        else
                            bit_idx <= bit_idx + 3'd1;
                    end else begin
                        cnt <= cnt + 1'b1;
                    end
                end

                S_STOP: begin
                    if (cnt == CLKS_PER_BIT - 1) begin
                        cnt <= {W{1'b0}};
                        if (rx_sync) begin       // good stop bit
                            data  <= shreg;
                            valid <= 1'b1;
                            state <= S_IDLE;
                        end else begin           // framing error
                            state <= S_WAIT;
                        end
                    end else begin
                        cnt <= cnt + 1'b1;
                    end
                end

                S_WAIT: begin
                    if (rx_sync)
                        state <= S_IDLE;
                end

                default: state <= S_IDLE;
            endcase
        end
    end

endmodule

`default_nettype wire
