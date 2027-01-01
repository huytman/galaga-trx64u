// SPDX-License-Identifier: GPL-3.0-or-later
// The app's way to the high scores in the machine's RAM: the machine's port hs_* (Dar's RAMs, second port), one byte at a time.
// HSADDR is the address in the game's memory map (0x8000-0x87FF the characters, 0x8800-0x8BFF RAM 1); a write to HSDATA stores the byte there.
// After a write to any of them `busy` stands for 64 cpu_clk (11 clocks of clk18: address and data have crossed, the byte is stored and read back); then
// HSDATA reads the byte at HSADDR. The machine runs on meanwhile: port B of its RAMs belongs to nobody else.
`timescale 1ns / 1ps
module galaga_hs (
    input  wire        cpu_clk,
    input  wire        we_lo,           // HSADDR low, HSADDR high, HSDATA: one cpu_clk each
    input  wire        we_hi,
    input  wire        we_data,
    input  wire [7:0]  wdata,
    output reg  [15:0] addr = 16'd0,
    output reg  [7:0]  rdata = 8'd0,
    output wire        busy,
    input  wire        clk18,
    output reg  [15:0] hs_address = 16'h8000,
    output reg  [7:0]  hs_data_in = 8'd0,
    output reg         hs_write = 1'b0,
    input  wire [7:0]  hs_data_out
);
    reg [5:0] t = 6'd0;
    reg [7:0] d = 8'd0;
    reg       go = 1'b0;
    reg [7:0] r18 = 8'd0, r1 = 8'd0;
    assign busy = |t;
    always @(posedge cpu_clk) begin
        if (we_lo) addr[7:0] <= wdata;
        if (we_hi) addr[15:8] <= wdata;
        if (we_data) begin d <= wdata; go <= ~go; end
        if (we_lo | we_hi | we_data) t <= 6'd63; else if (busy) t <= t - 6'd1;
        r1 <= r18;
        if (t == 6'd1) rdata <= r1;                     // r18 has stood for several clocks by now
    end
    (* ASYNC_REG = "TRUE" *) reg [2:0] g = 3'b000;
    always @(posedge clk18) begin
        g <= {g[1:0], go};
        hs_write <= g[2] != g[1];
        hs_address <= addr;                             // stands since the app wrote it: a write to HSDATA comes after busy has fallen
        hs_data_in <= d;                                // two clocks older than the pulse
        r18 <= hs_data_out;
    end
endmodule
