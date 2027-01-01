// SPDX-License-Identifier: GPL-3.0-or-later
// The machine's own clock: 18.000 MHz from the host's cpu_clk (100 MHz, never changes): VCO 900 MHz, / 50.
// Dar's machine uses both edges of it (36 M events a second), more than sys_clk (31.5 to 32.8 MHz) could give as clock enables.
// The rules of core-guide.md "A clock of the core's own": RST from cpu_rst, the domain in reset until LOCKED (two flops), nobody waits on it for ever
// (galaga_romwin.v has the time limit).
`timescale 1ns / 1ps
module galaga_clk18 (
    input  wire cpu_clk,
    input  wire cpu_rst,
    output wire clk18,
    output wire locked,             // asynchronous
    output wire rst18               // clk18: high until the PLL has locked
);
    wire fb, clk_pll;
    PLLE2_BASE #(
        .CLKIN1_PERIOD(10.0), .DIVCLK_DIVIDE(1), .CLKFBOUT_MULT(9), .CLKOUT0_DIVIDE(50)
    ) pll (
        .CLKIN1(cpu_clk), .CLKFBIN(fb), .CLKFBOUT(fb), .RST(cpu_rst), .PWRDWN(1'b0), .LOCKED(locked),
        .CLKOUT0(clk_pll), .CLKOUT1(), .CLKOUT2(), .CLKOUT3(), .CLKOUT4(), .CLKOUT5()
    );
    BUFG bg (.I(clk_pll), .O(clk18));
    (* ASYNC_REG = "TRUE" *) reg [2:0] r = 3'b111;
    always @(posedge clk18 or negedge locked)
        if (!locked) r <= 3'b111; else r <= {r[1:0], 1'b0};
    assign rst18 = r[2];
endmodule
