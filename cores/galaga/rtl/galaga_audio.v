// SPDX-License-Identifier: GPL-3.0-or-later
// The machine's sound (16 bit unsigned with a large constant part, clk18) into signed 24 bit samples in mclk.
// Averaged over 375 clocks (48 kHz), the constant part taken off with a slow average (a 7 Hz high pass), x 128 with a clamp, handed over with a toggle.
`timescale 1ns / 1ps
module galaga_audio (
    input  wire               clk18,
    input  wire               rst18,
    input  wire [15:0]        a_in,
    input  wire               mute,
    input  wire               mclk,
    output wire signed [23:0] audio
);
    reg [24:0] acc = 25'd0;
    reg [8:0]  n = 9'd0;
    reg        tick = 1'b0;
    reg [24:0] sum = 25'd0;
    reg signed [36:0] lp = 37'sd0;                              // the slow average of sum, 10 bits of fraction
    wire signed [25:0] diff = $signed({1'b0, sum}) - $signed(lp[35:10]);
    reg signed [25:0] ac = 26'sd0;                              // sum is a_in * 375, so ac / 3 is about a_in * 125
    reg        t1 = 1'b0, tgl = 1'b0, primed = 1'b0;
    reg signed [23:0] smp = 24'sd0;
    reg signed [25:0] q = 26'sd0;
    always @(posedge clk18) begin
        tick <= 1'b0; t1 <= tick;
        if (n == 9'd374) begin
            n <= 9'd0; acc <= 25'd0; sum <= acc + a_in; tick <= 1'b1;
        end else begin
            n <= n + 9'd1; acc <= acc + a_in;
        end
        if (tick) begin
            if (!primed) begin lp <= {2'b00, sum, 10'd0}; ac <= 26'sd0; primed <= 1'b1; end      // start on the level: no thump
            else begin lp <= lp + {{11{diff[25]}}, diff}; ac <= diff; end
        end
        if (t1) q <= mute ? 26'sd0 : (ac >>> 2) + (ac >>> 4);    // x 0.3125
        if (n == 9'd8) smp <= (q > 26'sd8388607) ? 24'sh7FFFFF : (q < -26'sd8388608) ? 24'sh800000 : q[23:0];
        if (n == 9'd10) tgl <= ~tgl;                             // smp stands two clocks before the toggle
        if (rst18) primed <= 1'b0;
    end
    (* ASYNC_REG = "TRUE" *) reg [2:0] s = 3'b000;
    reg signed [23:0] o = 24'sd0;
    always @(posedge mclk) begin
        s <= {s[1:0], tgl};
        if (s[2] != s[1]) o <= smp;
    end
    assign audio = o;
endmodule
