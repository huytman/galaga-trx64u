// The core's own blocks without the machine: tb_units.cpp plays the machine's raster, the app's DMA window and the DDR2.
`timescale 1ns / 1ps
module tb_units (
    input clk18, cpu_clk, ui_clk, mclk, rst18, ui_rst, ce, hblank, vblank, flat, e_rdy, input [7:0] rgb,
    output [7:0] latest, seq, output [15:0] over, output [26:0] e_addr, output e_en, output [127:0] e_data, output [15:0] e_mask,
    input dma_tgl, dma_we, dma_rom, input [15:0] dma_addr, input [7:0] dma_wdata, bank, output dma_done, rom_err, output [31:0] crc,
    output [15:0] dn_addr, output [7:0] dn_data, output dn_wr, input clk18_rom, input [15:0] snd, input mute, output signed [23:0] audio);
    galaga_rotw rotw (.clk18(clk18), .rst18(rst18), .ce(ce), .rgb(rgb), .hblank(hblank), .vblank(vblank), .flat(flat), .latest(latest), .seq(seq),
        .overruns(over), .frames(), .fb_base(32'h01C00000), .fb_stride(32'h00100000), .ui_clk(ui_clk), .ui_rst(ui_rst), .e_addr(e_addr), .e_cmd(),
        .e_en(e_en), .e_rdy(e_rdy), .e_wdf_data(e_data), .e_wdf_mask(e_mask), .e_wdf_wren());
    galaga_romwin romwin (.cpu_clk(cpu_clk), .dma_req_tgl(dma_tgl), .dma_addr(dma_addr), .dma_we(dma_we), .dma_rom(dma_rom), .dma_wdata(dma_wdata),
        .dma_done_tgl(dma_done), .bank(bank), .crc(crc), .err(rom_err), .clk18(clk18_rom), .dn_addr(dn_addr), .dn_data(dn_data), .dn_wr(dn_wr));
    galaga_audio audio0 (.clk18(clk18), .rst18(rst18), .a_in(snd), .mute(mute), .mclk(mclk), .audio(audio));
endmodule
