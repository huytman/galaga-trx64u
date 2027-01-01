// Simulation stand-ins for the two Xilinx cells of galaga_clk18.v. The bench drives the PLL's output itself (`clk`), at 18 MHz.
`timescale 1ns / 1ps
module PLLE2_BASE #(parameter CLKIN1_PERIOD = 0.0, DIVCLK_DIVIDE = 1, CLKFBOUT_MULT = 1, CLKOUT0_DIVIDE = 1) (
    input CLKIN1, CLKFBIN, RST, PWRDWN, output CLKFBOUT, LOCKED, CLKOUT0, CLKOUT1, CLKOUT2, CLKOUT3, CLKOUT4, CLKOUT5);
    reg clk /*verilator public_flat_rw*/ = 1'b0;
    reg dead /*verilator public_flat_rw*/ = 1'b0;          // a PLL that never locks
    reg [7:0] n = 8'd0;
    always @(posedge CLKIN1) if (RST) n <= 8'd0; else if (n != 8'd200) n <= n + 8'd1;
    assign LOCKED = (n == 8'd200) & ~dead & ~RST;
    assign CLKOUT0 = clk & LOCKED;
    assign CLKFBOUT = CLKIN1;
    assign {CLKOUT1, CLKOUT2, CLKOUT3, CLKOUT4, CLKOUT5} = 5'd0;
    initial if (CLKFBOUT_MULT * 100 != 18 * CLKOUT0_DIVIDE * DIVCLK_DIVIDE) begin $display("PLL is not 18 MHz"); $finish; end
endmodule
module BUFG (input I, output O); assign O = I; endmodule
