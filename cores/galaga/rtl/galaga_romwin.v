// SPDX-License-Identifier: GPL-3.0-or-later
// The app's ROM window (the host's byte by byte DMA port) into the machine's download port.
// The app writes galaga.rom in pieces of up to 8 KB through the BASIC block of the ROM aperture (dma_rom = 1, dma_addr 0x4000-0x5FFF); the register BANK
// says where a piece goes: dn_addr = BANK * 256 + offset. The machine's port has no read-back, so the bytes that arrived are summed as a CRC32
// (zlib's), which starts anew with the byte for address 0; the app compares it with the file's.
// A byte is handed to clk18 with a toggle and acknowledged. With no answer in 4096 cpu_clk (a PLL that never locked) the host gets its answer all the
// same and `err` stays set until the next byte for address 0: the app reports it, nothing hangs.
`timescale 1ns / 1ps
module galaga_romwin (
    input  wire        cpu_clk,
    input  wire        dma_req_tgl,
    input  wire [15:0] dma_addr,
    input  wire        dma_we,
    input  wire        dma_rom,
    input  wire [7:0]  dma_wdata,
    output reg         dma_done_tgl = 1'b0,
    input  wire [7:0]  bank,
    output wire [31:0] crc,
    output reg         err = 1'b0,
    input  wire        clk18,
    output reg  [15:0] dn_addr = 16'd0,
    output reg  [7:0]  dn_data = 8'd0,
    output reg         dn_wr = 1'b0
);
    function [31:0] crc_byte(input [31:0] c, input [7:0] d);
        integer i;
        begin
            crc_byte = c ^ {24'd0, d};
            for (i = 0; i < 8; i = i + 1) crc_byte = crc_byte[0] ? (crc_byte >> 1) ^ 32'hEDB88320 : crc_byte >> 1;
        end
    endfunction

    (* ASYNC_REG = "TRUE" *) reg [2:0] rq = 3'b000;
    (* ASYNC_REG = "TRUE" *) reg [1:0] ak = 2'b00;
    reg [15:0] a = 16'd0;
    reg [7:0]  d = 8'd0;
    reg        go = 1'b0, ack18 = 1'b0;
    reg [1:0]  st = 2'd0;
    reg [11:0] t = 12'd0;
    reg [31:0] c = 32'hFFFFFFFF;
    assign crc = ~c;
    always @(posedge cpu_clk) begin
        rq <= {rq[1:0], dma_req_tgl};
        ak <= {ak[0], ack18};
        t <= t + 12'd1;
        case (st)
            2'd0: if (rq[2] != rq[1]) begin
                a <= {bank, 8'd0} + {3'd0, dma_addr[12:0]};
                d <= dma_wdata;
                st <= (dma_we && dma_rom && dma_addr[15:13] == 3'b010) ? 2'd1 : 2'd3;     // anything else: answered, no effect, reads 0
            end
            2'd1: begin go <= ~go; t <= 12'd0; st <= 2'd2; end          // a and d stand one clock before the toggle
            2'd2: if (ak[1] == go) begin
                c <= crc_byte(a == 16'd0 ? 32'hFFFFFFFF : c, d);
                if (a == 16'd0) err <= 1'b0;
                st <= 2'd3;
            end else if (&t) begin err <= 1'b1; st <= 2'd3; end
            2'd3: begin dma_done_tgl <= ~dma_done_tgl; st <= 2'd0; end
        endcase
    end

    (* ASYNC_REG = "TRUE" *) reg [2:0] g = 3'b000;
    always @(posedge clk18) begin
        g <= {g[1:0], go};
        dn_wr <= 1'b0;
        if (g[2] != g[1]) begin dn_addr <= a; dn_data <= d; dn_wr <= 1'b1; end
        if (dn_wr) ack18 <= g[2];
    end
endmodule
