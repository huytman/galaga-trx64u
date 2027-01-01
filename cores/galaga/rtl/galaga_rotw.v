// SPDX-License-Identifier: GPL-3.0-or-later
// The frame writer of the Galaga core: the machine's raster (224 lines of 288 pixels, RRRGGGBB) as RGB565 frames of 288 x 288 in the DDR2 for the host's
// pixel layer. Four buffers, the ring, `latest` and `seq` as in the example's writer (example_pixw.v), whose e_ port protocol this file keeps.
//
// The arcade monitor stands upright: the machine's line s is a COLUMN of the picture.
//   rotated (flat = 0):  picture x = 223 - s, y = p  ->  224 x 288, buffer columns 32 to 255
//   flat    (flat = 1):  picture x = p, y = s        ->  288 x 224, buffer rows 32 to 255 (for a monitor that is turned by hand)
// Both fit the 288 x 288 buffer, so the setting changes at any time; the rest of the buffer is written black in every frame.
//
// Writes are whole 16-byte words (8 pixels of a row), so 8 machine lines are collected first in rotated mode. The line buffer is 8 byte lanes wide:
//   rotated  lane = s mod 8, word = p         one job per 8 lines: 288 words, one in each picture row
//   flat     lane = p mod 8, word = p / 8     one job per line: 36 words, one picture row
// A read gives 8 pixels at once in both. Two halves: one fills while the other is written out.
// fb_base, fb_stride: 16-byte aligned byte addresses. A row is 576 bytes, a buffer 165,888.
`timescale 1ns / 1ps
module galaga_rotw (
    input  wire         clk18,
    input  wire         rst18,
    input  wire         ce,                         // a pixel is on the inputs
    input  wire [7:0]   rgb,                        // RRRGGGBB
    input  wire         hblank,
    input  wire         vblank,
    input  wire         flat,                       // taken at the start of a frame
    output reg  [7:0]   latest = 8'd0,              // b7 valid, b1:0 the buffer of the newest complete frame
    output reg  [7:0]   seq = 8'd0,
    output reg  [15:0]  overruns = 16'd0,           // jobs that came before the last one was written out
    output reg  [31:0]  frames = 32'd0,             // machine frames seen, written or not
    input  wire [31:0]  fb_base,                    // from cpu_clk, quasi static
    input  wire [31:0]  fb_stride,
    input  wire         ui_clk,
    input  wire         ui_rst,
    output reg  [26:0]  e_addr = 27'd0,             // 16-bit units
    output wire [2:0]   e_cmd,
    output reg          e_en = 1'b0,
    input  wire         e_rdy,
    output reg  [127:0] e_wdf_data = 128'd0,
    output wire [15:0]  e_wdf_mask,
    output wire         e_wdf_wren
);
    localparam [8:0] PIX = 9'd288, LIN = 9'd224;

    // ------------------------------------------------------------------ clk18: collect
    reg        hb_d = 1'b1, vb_d = 1'b1, live = 1'b0, fl = 1'b0, half = 1'b0;
    reg [8:0]  p = 9'd0, s = 9'd0;
    reg [1:0]  wb = 2'd0, wb_next = 2'd0;
    // the job for the ui side; stands two clocks before its toggle
    reg        j_half = 1'b0, j_flat = 1'b0, j_last = 1'b0, j_new = 1'b0, j_tgl = 1'b0, wait_last = 1'b0;
    reg [7:0]  j_line = 8'd0;
    reg [1:0]  j_wb = 2'd0;
    reg        ack = 1'b0;
    (* ASYNC_REG = "TRUE" *) reg [1:0] ack_s = 2'b00;
    wire       idle = (ack_s[1] == j_tgl) & ~j_new;

    wire       cap  = ce & live & ~hblank & ~vblank & (p < PIX) & (s < LIN);
    wire       eol  = cap & (p == PIX - 9'd1);
    wire       job  = eol & (fl | (s[2:0] == 3'd7));
    wire [2:0] lane = fl ? p[2:0] : s[2:0];
    wire [9:0] wa   = {half, fl ? {3'd0, p[8:3]} : p};
    always @(posedge clk18) begin
        ack_s <= {ack_s[0], ack};
        j_new <= 1'b0;
        if (j_new) j_tgl <= ~j_tgl;
        if (ce) begin
            hb_d <= hblank; vb_d <= vblank;
            if (vb_d & ~vblank) begin                       // the first line of a frame
                live <= 1'b1; fl <= flat; s <= 9'd0; p <= 9'd0; half <= 1'b0;
                wb <= wb_next; wb_next <= wb_next + 2'd1; frames <= frames + 32'd1;
            end else if (~vb_d & vblank) live <= 1'b0;
            if (cap) p <= p + 9'd1;
            if (~hb_d & hblank & ~vblank) begin p <= 9'd0; if (p == PIX) s <= s + 9'd1; end
            if (job) begin
                if (!idle) begin
                    overruns <= overruns + 16'd1;           // the picture of this frame is not whole: it is never shown
                    live <= 1'b0;
                end else begin
                    j_half <= half; j_flat <= fl; j_line <= s[7:0]; j_wb <= wb; j_last <= (s == LIN - 9'd1); j_new <= 1'b1;
                    half <= ~half;
                    if (s == LIN - 9'd1) wait_last <= 1'b1;
                end
            end
        end
        if (wait_last & idle) begin
            wait_last <= 1'b0;
            latest <= {1'b1, 5'd0, j_wb};
            seq <= seq + 8'd1;
        end
        if (rst18) begin live <= 1'b0; wait_last <= 1'b0; end
    end

    // ------------------------------------------------------------------ the line buffer: 8 lanes of 1024 bytes
    // the capture runs one clock behind (cap_q), so the first pixel of a frame is written with the frame's own `fl`
    reg         cap_q = 1'b0;
    reg  [2:0]  lane_q = 3'd0;
    reg  [9:0]  wa_q = 10'd0;
    reg  [7:0]  rgb_q = 8'd0;
    always @(posedge clk18) begin cap_q <= cap; lane_q <= lane; wa_q <= wa; rgb_q <= rgb; end
    reg  [9:0]  ra = 10'd0;
    wire [63:0] rd;
    genvar g;
    generate for (g = 0; g < 8; g = g + 1) begin : lanes
        (* ram_style = "block" *) reg [7:0] m [0:1023];
        reg [7:0] q = 8'd0;
        always @(posedge clk18) if (cap_q && lane_q == g) m[wa_q] <= rgb_q;
        always @(posedge ui_clk) q <= m[ra];
        assign rd[g*8 +: 8] = q;
    end endgenerate

    // RRRGGGBB to RGB565, the bits repeated so that full scale stays full scale
    function [15:0] c565(input [7:0] c);
        c565 = {c[7:5], c[7:6], c[4:2], c[4:2], c[1:0], c[1:0], c[1]};
    endfunction
    // the lowest x is the lowest half word; rotated, the lowest x is the last line of the eight
    wire [127:0] w_rot, w_flat;
    generate for (g = 0; g < 8; g = g + 1) begin : px
        assign w_flat[g*16 +: 16] = c565(rd[g*8 +: 8]);
        assign w_rot [g*16 +: 16] = c565(rd[(7-g)*8 +: 8]);
    end endgenerate

    // ------------------------------------------------------------------ ui_clk: write out
    (* ASYNC_REG = "TRUE" *) reg [2:0] jt = 3'b000;
    reg [31:0] b_a = 32'd0, b_b = 32'd0, b_q = 32'h01C00000, s_a = 32'd0, s_b = 32'd0, s_q = 32'h00100000;
    reg [2:0]  us = 3'd0;
    reg        u_flat = 1'b0, u_last = 1'b0, u_half = 1'b0, margin = 1'b0;
    reg [7:0]  u_line = 8'd0;
    reg [1:0]  u_wb = 2'd0;
    reg [26:0] base = 27'd0, row_a = 27'd0;                 // row_a: the address of this row's first word to write
    reg [8:0]  row = 9'd0;                                  // rows done in this job or margin pass
    reg [5:0]  col = 6'd0;                                  // words done in this row
    localparam U_IDLE = 3'd0, U_BASE = 3'd1, U_ADDR = 3'd2, U_RD = 3'd3, U_GOT = 3'd4, U_PUT = 3'd5, U_NEXT = 3'd6;
    localparam [26:0] ROWU = 27'd288;                       // a row in 16-bit units
    // the words of a row that this pass writes: a rotated block one, a flat line 36; the margins: rotated 4 + 4 beside the picture, flat whole rows
    wire [5:0] cols = margin ? (u_flat ? 6'd36 : 6'd8) : (u_flat ? 6'd36 : 6'd1);
    wire [8:0] rows = margin ? (u_flat ? 9'd64 : 9'd288) : (u_flat ? 9'd1 : 9'd288);
    wire [5:0] colpos = (margin && !u_flat && col >= 6'd4) ? col + 6'd28 : col;       // rotated margins: words 0-3 and 32-35
    assign e_cmd = 3'b000;
    assign e_wdf_mask = 16'h0000;
    assign e_wdf_wren = e_en;
    always @(posedge ui_clk) begin
        jt <= {jt[1:0], j_tgl};
        b_a <= fb_base;   b_b <= b_a; if (b_a == b_b) b_q <= b_b;
        s_a <= fb_stride; s_b <= s_a; if (s_a == s_b) s_q <= s_b;
        if (ui_rst) begin us <= U_IDLE; e_en <= 1'b0; end
        else case (us)
            U_IDLE: if (jt[2] != ack) begin
                u_flat <= j_flat; u_last <= j_last; u_half <= j_half; u_line <= j_line; u_wb <= j_wb;
                margin <= 1'b0; us <= U_BASE;
            end
            U_BASE: begin
                base <= b_q[27:1] + (u_wb[0] ? s_q[27:1] : 27'd0) + (u_wb[1] ? {s_q[26:1], 1'b0} : 27'd0);
                us <= U_ADDR;
            end
            U_ADDR: begin
                // rotated: x = 32 + 223 - line, line = 8k + 7 at the job, so the word starts at x = 255 - line; flat: row 32 + line
                row_a <= margin ? base
                       : u_flat ? base + ({19'd0, u_line} + 27'd32) * ROWU
                       :          base + (27'd255 - {19'd0, u_line});
                row <= 9'd0; col <= 6'd0; ra <= {u_half, 9'd0};
                us <= U_RD;
            end
            U_RD: us <= U_GOT;                              // the line buffer's read clock
            U_GOT: begin
                e_wdf_data <= margin ? 128'd0 : u_flat ? w_flat : w_rot;
                e_addr <= row_a + {18'd0, colpos, 3'd0};
                e_en <= 1'b1;
                us <= U_PUT;
            end
            U_PUT: if (e_rdy) begin
                e_en <= 1'b0;
                ra <= ra + 10'd1;
                us <= U_NEXT;
            end
            U_NEXT: begin
                us <= U_RD;
                if (col != cols - 6'd1) col <= col + 6'd1;
                else begin
                    col <= 6'd0; row <= row + 9'd1;
                    row_a <= row_a + ROWU;
                    if (margin && u_flat && row == 9'd31) row_a <= row_a + 27'd225 * ROWU;      // from row 31 to row 256
                    if (row == rows - 9'd1) begin
                        if (u_last && !margin) begin margin <= 1'b1; us <= U_ADDR; end
                        else begin ack <= jt[2]; us <= U_IDLE; end
                    end
                end
            end
            default: us <= U_IDLE;
        endcase
    end
endmodule
