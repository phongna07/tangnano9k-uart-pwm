// Blinky for Tang Nano 9K: 6 LEDs count up in binary.
// Clock 27 MHz. The LSB LED (led[0]) toggles every 2^23 cycles ~ 0.31 s.
// LEDs are active-low, so the counter is inverted at the output.
// Hold button S2 (rst_n) to reset the counter (all LEDs off).

module blinky (
    input  wire       clk,
    input  wire       rst_n,
    output wire [5:0] led
);

    reg [28:0] cnt = 29'd0;

    always @(posedge clk) begin
        if (!rst_n)
            cnt <= 29'd0;
        else
            cnt <= cnt + 29'd1;
    end

    assign led = ~cnt[28:23];

endmodule
