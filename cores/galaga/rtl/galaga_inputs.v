// SPDX-License-Identifier: GPL-3.0-or-later
// C64 keyboard, joysticks and USB pads into the machine's inputs (clk18, active high).
// keys[col*8 + row]: 1 = down. joy: b0 up, b1 down, b2 left, b3 right, b4 fire. pad (the app's pad service writes it): b0 fire, b1 left, b2 right,
// b3 start 1, b4 start 2, b5 coin.
//   SPACE fire, comma left, full stop right, 1 and 2 start, 5 or F7 coin.
// The machine runs as the upright cabinet: one set of controls, the players take turns. So every stick and pad plays for whoever's turn it is.
`timescale 1ns / 1ps
module galaga_inputs (
    input  wire        clk18,
    input  wire [63:0] keys,
    input  wire [4:0]  joy1,
    input  wire [4:0]  joy2,
    input  wire [15:0] pad1,
    input  wire [15:0] pad2,
    output wire        left,
    output wire        right,
    output wire        fire,
    output wire        start1,
    output wire        start2,
    output wire        coin
);
    wire [4:0] j = joy1 | joy2;
    wire [5:0] p = pad1[5:0] | pad2[5:0];
    wire [5:0] raw = {
        keys[16] | keys[3] | p[5],              // coin: 5, F7
        keys[59] | p[4],                        // start 2: 2
        keys[56] | p[3],                        // start 1: 1
        keys[60] | j[4] | p[0],                 // fire: SPACE
        keys[44] | j[3] | p[2],                 // right: .
        keys[47] | j[2] | p[1]};                // left: ,
    // one flop where the signals are made of several sources would glitch less, but each source is slow (a scan or a register): two flops do
    (* ASYNC_REG = "TRUE" *) reg [5:0] s1 = 6'd0, s2 = 6'd0;
    always @(posedge clk18) begin s1 <= raw; s2 <= s1; end
    assign {coin, start2, start1, fire, right, left} = s2;
endmodule
