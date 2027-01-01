// SPDX-License-Identifier: GPL-3.0-or-later
// Made from the example core's file (cores/example/layer2_example.v). Owned by this core, yours to change; it is not part of the host contract.
//
// The Galaga core: Dar's Galaga machine (rtl/src, from MiSTer Arcade-Galaga; rtl/NOTICE) behind the host's layer-2 socket.
//   galaga_clk18.v   the machine's 18 MHz clock, a PLL behind cpu_clk        galaga_romwin.v  galaga.rom from the app into the machine
//   galaga_inputs.v  keyboard, joysticks, USB pads                           galaga_audio.v   the sound into mclk
//   galaga_rotw.v    the picture, turned upright, as an RGB565 frame buffer in the DDR2, which the host shows on HDMI and the A/V port
//   galaga_regs.v    the registers the app uses                             galaga_jrd.v     the same registers over JTAG, read only
// The host's contract here: the port list (contract/layer2_ports.txt), the register window cw_* at 0x101A0000, the e_* DDR2 port, the halt rule below, and
// the `[video]` rules of the frame buffer (core-example's docs/upstream/core-guide.md).
// The 288 x 288 frame stands in four places that change together: galaga_rotw.v, the parameters of galaga_regs below, app/desc.toml [video], app/lib/galaga.cc.
// What the core does not use sits at the idle value of the host's decoupler: no drive, no IEC, no cartridge port.
`timescale 1ns / 1ps
module layer2_galaga (
    input  wire IEC_ATN_I,
    input  wire IEC_CLOCK_I,
    input  wire IEC_DATA_I,
    input  wire SLOT_DMAn,
    input  wire SLOT_EXROMn,
    input  wire SLOT_GAMEn,
    input  wire SLOT_IRQn,
    input  wire SLOT_NMIn,
    input  wire SLOT_RST_I,
    input  wire adc_bclk,
    input  wire adc_lrck,
    input  wire adc_sdo,
    input  wire ap_gnt,
    input  wire app_cart_force_tgl,
    input  wire app_cart_kill_tgl,
    input  wire app_pause,
    input  wire app_stop,
    input  wire audio_sample_en,
    input  wire c2n_motor_i,
    input  wire c2n_read_i,
    input  wire c2n_sense_i,
    input  wire c2n_write_i,
    input  wire c64_freeze,
    input  wire c64_gclk,
    input  wire c64_halt_req,
    input  wire c64_restore,
    input  wire c_rd_valid,
    input  wire c_rdy,
    input  wire c_wdf_rdy,
    input  wire core_reset_req,
    input  wire cpu_clk,
    input  wire cpu_rst,
    input  wire cw_re,
    input  wire cw_we,
    input  wire dbg_re,
    input  wire dbg_trx_sel,
    input  wire dbg_we,
    input  wire ddr_calib,
    input  wire dma_bus,
    input  wire dma_req_tgl,
    input  wire dma_rom,
    input  wire dma_we,
    input  wire drv_c64_rst_n,
    input  wire drv_c64_stop,
    input  wire drv_done_tgl,
    input  wire drv_io_rd,
    input  wire drv_io_wr,
    input  wire drv_t16,
    input  wire drv_t1k,
    input  wire drv_t4,
    input  wire e_rd_valid,
    input  wire e_rdy,
    input  wire gcr_io_rd,
    input  wire gcr_io_wr,
    input  wire iec_port_off,
    input  wire iec_rst_n_cpu,
    input  wire mclk,
    input  wire mclk_rst,
    input  wire port_req,
    input  wire port_rom,
    input  wire port_we,
    input  wire pp_grant,
    input  wire pp_ready,
    input  wire px_ev_flip,
    input  wire px_ev_vsync,
    input  wire reu_cmd_ready,
    input  wire reu_rdata_valid,
    input  wire sid2x_clk,
    input  wire sidcv_we,
    input  wire smp_en,
    input  wire smp_f_done_tgl,
    input  wire snp_rack,
    input  wire snp_req,
    input  wire snp_rwn,
    input  wire stop_tgl,
    input  wire sys_clk,
    input  wire sys_rst,
    input  wire turbo_upd,
    input  wire ui_clk,
    input  wire ui_rst,
    input  wire [11:0] sidcv_addr,
    input  wire [127:0] c_rd_data,
    input  wire [127:0] drv_done_rdata,
    input  wire [15:0] dma_addr,
    input  wire [15:0] port_addr,
    input  wire [15:0] reu_rdata,
    input  wire [15:0] sid_base,
    input  wire [15:0] sid_mask,
    input  wire [16:0] cw_addr,
    input  wire [1:0] drv_halt_s,
    input  wire [1:0] mc_halt_s,
    input  wire [1:0] sid_res,
    input  wire [1:0] sid_waves,
    input  wire [1:0] vmode_sys,
    input  wire [23:0] dbg_addr,
    input  wire [23:0] drv_io_addr,
    input  wire [23:0] gcr_io_addr,
    input  wire [25:0] snp_addr,
    input  wire [2:0] sid_split,
    input  wire [31:0] dbg_wdata,
    input  wire [31:0] host_caps,
    input  wire [31:0] sid_gains,
    input  wire [31:0] sid_gains2,
    input  wire [31:0] smp_f_data,
    input  wire [31:0] snp_rdata,
    input  wire [31:0] snp_wdata,
    input  wire [31:0] usr_access,
    input  wire [3:0] paddle_cmp_i,
    input  wire [3:0] reu_s2,
    input  wire [3:0] sid_digi,
    input  wire [3:0] snp_be,
    input  wire [4:0] c64_joy1,
    input  wire [4:0] c64_joy2,
    input  wire [4:0] machine_ctl,
    input  wire [4:0] sid_lv_addr,
    input  wire [5:0] app_s2,
    input  wire [63:0] c64_keys,
    input  wire [63:0] ddr_cal,
    input  wire [7:0] SLOT_DATA,
    input  wire [7:0] bus_m_s2,
    input  wire [7:0] cart_type_s2,
    input  wire [7:0] cw_wdata,
    input  wire [7:0] dma_wdata,
    input  wire [7:0] drv_io_wdata,
    input  wire [7:0] gcr_io_wdata,
    input  wire [7:0] port_wdata,
    input  wire [7:0] px_rdata,
    input  wire [7:0] sidcv_wdata,
    input  wire [7:0] snp_dack_tag,
    input  wire [7:0] snp_rack_tag,
    input  wire [7:0] snp_tag,
    input  wire [7:0] turbo_en,
    input  wire [7:0] turbo_prefer,
    input  wire [9:0] cram_addr,
    output wire IEC_ATN_O,
    output wire IEC_CLOCK_O,
    output wire IEC_DATA_O,
    output wire SLOT_ADDRDIR,
    output wire SLOT_ADDROEn,
    output wire SLOT_BA,
    output wire SLOT_DATADIR,
    output wire SLOT_DATAOEn,
    output wire SLOT_DOTCLK,
    output wire SLOT_IO1n,
    output wire SLOT_IO2n,
    output wire SLOT_PHI2,
    output wire SLOT_ROMHn,
    output wire SLOT_ROMLn,
    output wire ap_req,
    output wire c2n_motor_en,
    output wire c2n_motor_o,
    output wire c2n_read_en,
    output wire c2n_read_o,
    output wire c2n_sense_o,
    output wire c2n_write_en,
    output wire c2n_write_o,
    output wire c64_atn_o,
    output wire c64_ce,
    output wire c64_clk_o,
    output wire c64_data_o,
    output wire c64_halted,
    output wire c_en,
    output wire c_wdf_wren,
    output wire cart_active,
    output wire cw_ack,
    output wire cw_irq,
    output wire d7ff_ev,
    output wire dbg_ev,
    output wire dbg_own,
    output wire dbg_stop,
    output wire dma_done_tgl,
    output wire drv_clk_o,
    output wire drv_data_o,
    output wire drv_io_ack,
    output wire drv_io_nc,
    output wire drv_tgl,
    output wire drv_we,
    output wire e_en,
    output wire e_wdf_wren,
    output wire gate_frz,
    output wire gcr_io_ack,
    output wire gcr_io_nc,
    output wire paddle_adj_en,
    output wire paddle_adj_o,
    output wire paddle_dis_en,
    output wire paddle_dis_o,
    output wire pp_eof,
    output wire pp_req,
    output wire pp_valid,
    output wire px_re,
    output wire px_we,
    output wire reu_cmd_valid,
    output wire reu_cmd_we,
    output wire sid_sock1_n,
    output wire sid_sock2_n,
    output wire sid_sock_addr,
    output wire slot_ahi_t,
    output wire slot_d_t,
    output wire slot_rst_o,
    output wire slot_rw,
    output wire smp_f_tgl,
    output wire trx_j_rvalid,
    output wire win_cram_use,
    output wire win_port_rom,
    output wire win_port_use,
    output wire win_port_we,
    output wire [127:0] c_wdf_data,
    output wire [127:0] e_wdf_data,
    output wire [15:0] ap_addr,
    output wire [15:0] c_wdf_mask,
    output wire [15:0] e_wdf_mask,
    output wire [15:0] reu_wdata,
    output wire [15:0] slot_a,
    output wire [15:0] tx_view,
    output wire [15:0] win_port_addr,
    output wire [1:0] reu_wdata_we,
    output wire [23:0] reu_cmd_addr,
    output wire [255:0] drive_dbg,
    output wire [25:0] drv_addr,
    output wire [26:0] c_addr,
    output wire [26:0] e_addr,
    output wire [26:0] smp_f_addr,
    output wire [2:0] c_cmd,
    output wire [2:0] drive_leds_n,
    output wire [2:0] e_cmd,
    output wire [31:0] drv_wdata,
    output wire [31:0] trx_j_rdata,
    output wire [3:0] cram_rdata,
    output wire [3:0] drv_be,
    output wire [3:0] pix_color,
    output wire [4:0] c64_leds,
    output wire [7:0] ap_wdata,
    output wire [7:0] cw_rdata,
    output wire [7:0] d7ff_data,
    output wire [7:0] dma_rdata_q,
    output wire [7:0] drv_io_rdata,
    output wire [7:0] gcr_io_rdata,
    output wire [7:0] pp_data,
    output wire [7:0] ram_rdata,
    output wire [7:0] sid_lv_data,
    output wire [7:0] slot_d_o,
    output wire [7:0] win_port_wdata,
    output wire [8:0] pix_y,
    output wire [9:0] pix_x,
    output wire [9:0] win_cram_addr,
    output wire signed [23:0] audio_l,
    output wire signed [23:0] audio_r
);

    // ---------------------------------------------------------------- the machine
    // CTRL (0x0A0): b0 reset hold (the app's init hook sets it, its release hook clears it), b1 halt.
    // The halt line is the host's rule: c64_halt_req carries the app's stop (host/top.v: c64_halt_req = machine_ctl[3] | (app_stop & app_pause)),
    // so never OR app_pause (a permission, 1 on the board the whole time) or app_stop into it: the machine would be held from power-on.
    // Held, the three Z80s, the stars and the sound generator stand; the raster runs on, so the frame buffer keeps the frozen picture.
    wire [7:0]  ctrl, vmode, cfg, bank, dswa, dswb;
    wire [15:0] pad1, pad2;
    wire        halt = c64_halt_req | mc_halt_s[1] | machine_ctl[1] | ctrl[1];
    reg         halted_q = 1'b0, hold_q = 1'b1;
    always @(posedge cpu_clk) begin halted_q <= halt; hold_q <= ctrl[0] | core_reset_req | cpu_rst; end
    assign c64_halted = halted_q;
    assign c64_leds = 5'd0;

    wire        clk18, rst18, lock18;
    galaga_clk18 u_clk18 (.cpu_clk(cpu_clk), .cpu_rst(cpu_rst), .clk18(clk18), .locked(lock18), .rst18(rst18));
    (* ASYNC_REG = "TRUE" *) reg [1:0] lock_s = 2'b00;
    always @(posedge cpu_clk) lock_s <= {lock_s[0], lock18};

    // the quasi static settings and the two control lines into clk18
    (* ASYNC_REG = "TRUE" *) reg [1:0] halt_s = 2'b00, hold_s = 2'b11, flat_s = 2'b00, test_s = 2'b00;
    (* ASYNC_REG = "TRUE" *) reg [15:0] dsw_1 = 16'h6808, dsw_2 = 16'h6808;
    reg         mrst = 1'b1;
    always @(posedge clk18) begin
        halt_s <= {halt_s[0], halted_q}; hold_s <= {hold_s[0], hold_q}; flat_s <= {flat_s[0], cfg[0]}; test_s <= {test_s[0], cfg[1]};
        dsw_1 <= {dswb, dswa}; dsw_2 <= dsw_1;
        mrst <= rst18 | hold_s[1];
    end

    wire [15:0] dn_addr;
    wire [7:0]  dn_data;
    wire        dn_wr, rom_err;
    wire [31:0] rom_crc;
    galaga_romwin romwin (
        .cpu_clk(cpu_clk), .dma_req_tgl(dma_req_tgl), .dma_addr(dma_addr), .dma_we(dma_we), .dma_rom(dma_rom), .dma_wdata(dma_wdata),
        .dma_done_tgl(dma_done_tgl), .bank(bank), .crc(rom_crc), .err(rom_err),
        .clk18(clk18), .dn_addr(dn_addr), .dn_data(dn_data), .dn_wr(dn_wr)
    );
    assign dma_rdata_q = 8'd0;

    wire i_left, i_right, i_fire, i_start1, i_start2, i_coin;
    galaga_inputs inputs (
        .clk18(clk18), .keys(c64_keys), .joy1(c64_joy1), .joy2(c64_joy2), .pad1(pad1), .pad2(pad2),
        .left(i_left), .right(i_right), .fire(i_fire), .start1(i_start1), .start2(i_start2), .coin(i_coin)
    );

    // the high scores: the app reads and writes the table in the machine's RAM (lib/galaga.cc keeps it in a file)
    wire        hs_we_lo, hs_we_hi, hs_we_data, hs_busy, hs_write;
    wire [15:0] hs_addr, hs_address;
    wire [7:0]  hs_rdata, hs_din, hs_dout;
    galaga_hs hs (
        .cpu_clk(cpu_clk), .we_lo(hs_we_lo), .we_hi(hs_we_hi), .we_data(hs_we_data), .wdata(cw_wdata), .addr(hs_addr), .rdata(hs_rdata), .busy(hs_busy),
        .clk18(clk18), .hs_address(hs_address), .hs_data_in(hs_din), .hs_write(hs_write), .hs_data_out(hs_dout)
    );

    wire [2:0]  vr, vg;
    wire [1:0]  vb;
    wire        vce, hblank, vblank;
    wire [15:0] snd;
    galaga machine (
        .clock_18(clk18), .reset(mrst), .video_r(vr), .video_g(vg), .video_b(vb), .video_csync(), .video_ce(vce), .video_hs(), .video_vs(),
        .blank_h(hblank), .blank_v(vblank), .audio(snd), .service(1'b0), .self_test(test_s[1]),
        .coin1(i_coin), .start1(i_start1), .up1(1'b0), .down1(1'b0), .left1(i_left), .right1(i_right), .fire1(i_fire),
        .coin2(1'b0), .start2(i_start2), .up2(1'b0), .down2(1'b0), .left2(i_left), .right2(i_right), .fire2(i_fire),
        .dip_switch_a(~dsw_2[7:0]), .dip_switch_b(~dsw_2[15:8]),
        .dn_addr(dn_addr), .dn_data(dn_data), .dn_wr(dn_wr), .flip_screen(1'b0), .h_offset(4'd0), .v_offset(4'd0), .pause(halt_s[1]),
        .hs_address(hs_address), .hs_data_out(hs_dout), .hs_data_in(hs_din), .hs_write(hs_write)
    );

    wire signed [23:0] audio;
    galaga_audio sound (.clk18(clk18), .rst18(mrst), .a_in(snd), .mute(halt_s[1] | mrst), .mclk(mclk), .audio(audio));
    assign audio_l = audio;
    assign audio_r = audio;

    wire [31:0] frames;
    wire [7:0]  status = {4'd0, rom_err, lock_s[1], halted_q, hold_q | ~lock_s[1]};

    // ---------------------------------------------------------------- the window the app reads (0x101A0000, app/gateware.toml)
    wire [31:0] fb_base, fb_stride;
    wire [7:0]  fb_latest, fb_seq;
    wire [15:0] fb_over;
    // the register block's read port is shared with the JTAG read of the window (rtl/galaga_jrd.v): it reads in clocks the app leaves free,
    // and the ack of its reads is not the app's
    wire        j_re, j_ack, regs_ack;
    wire [16:0] j_addr;
    galaga_regs #(.ID(32'h414C4147), .GEOM_LINES(16'd288), .PIX_W(16'd288)) regs (     // ID "GALA", byte 0 first
        .clk(cpu_clk), .we(cw_we), .re(cw_re | j_re), .addr(j_re ? j_addr : cw_addr), .wdata(cw_wdata), .rdata(cw_rdata), .ack(regs_ack), .irq(cw_irq),
        .build(usr_access), .ddr_cal(ddr_cal), .px_we(px_we), .px_re(px_re), .px_rdata(px_rdata),
        .ev_vsync(px_ev_vsync), .ev_flip(px_ev_flip), .ctrl(ctrl), .vmode(vmode), .cfg(cfg), .bank(bank), .dswa(dswa), .dswb(dswb),
        .hs_we_lo(hs_we_lo), .hs_we_hi(hs_we_hi), .hs_we_data(hs_we_data), .hs_addr(hs_addr), .hs_rdata(hs_rdata), .hs_busy(hs_busy),
        .pad1(pad1), .pad2(pad2), .romcrc(rom_crc), .status(status), .info(frames),
        .fb_latest(fb_latest), .fb_seq(fb_seq), .fb_over(fb_over), .fb_base(fb_base), .fb_stride(fb_stride)
    );
    assign cw_ack = regs_ack & ~j_ack;
    // trxdbg's `trx <off>` (MultiCore tools/trxdbg.sh): the window over JTAG, read only; out with the host's debug master (features without "jtag")
    galaga_jrd jrd (
        .sys_clk(sys_clk), .dbg_addr(dbg_addr), .dbg_re(dbg_re), .dbg_we(dbg_we), .dbg_wdata(dbg_wdata), .dbg_trx_sel(dbg_trx_sel),
        .j_rdata(trx_j_rdata), .j_rvalid(trx_j_rvalid),
        .cpu_clk(cpu_clk), .cw_re(cw_re), .cw_we(cw_we), .j_re(j_re), .j_addr(j_addr), .rdata(cw_rdata), .j_ack(j_ack)
    );

    // the drive and GCR windows: nothing behind them, they answer at once with 0 (a stray access is no bus timeout)
    reg drv_ack_r = 1'b0, gcr_ack_r = 1'b0;
    always @(posedge cpu_clk) begin
        drv_ack_r <= drv_io_rd | drv_io_wr;
        gcr_ack_r <= gcr_io_rd | gcr_io_wr;
    end
    assign drv_io_ack = drv_ack_r;
    assign gcr_io_ack = gcr_ack_r;
    assign drv_io_rdata = 8'd0;
    assign gcr_io_rdata = 8'd0;
    assign drv_io_nc = 1'b0;
    assign gcr_io_nc = 1'b0;

    // ---------------------------------------------------------------- the picture: four RGB565 buffers in the DDR2 through the port e_*
    galaga_rotw rotw (
        .clk18(clk18), .rst18(rst18), .ce(vce), .rgb({vr, vg, vb}), .hblank(hblank), .vblank(vblank), .flat(flat_s[1]),
        .latest(fb_latest), .seq(fb_seq), .overruns(fb_over), .frames(frames), .fb_base(fb_base), .fb_stride(fb_stride),
        .ui_clk(ui_clk), .ui_rst(ui_rst), .e_addr(e_addr), .e_cmd(e_cmd), .e_en(e_en), .e_rdy(e_rdy),
        .e_wdf_data(e_wdf_data), .e_wdf_mask(e_wdf_mask), .e_wdf_wren(e_wdf_wren)
    );

    // ---------------------------------------------------------------- the raster signal on pix_color / pix_x / pix_y (host wiring, not the machine's)
    // Colour 0, never stops. It is not the machine's raster and not tied to the picture. The picture reaches HDMI only through
    // the frame buffer (galaga_rotw.v -> DDR2 -> the host's pixel layer), at the HDMI rate of Picture, whatever rate the machine runs at; nothing on HDMI
    // locks to this raster (the VIC path that does is the C64 cores': top.v passes c64_type 0). What reads it: the A/V port with its standard on Auto
    // counts the lines per frame of pix_y (av_rgb.v, s60): 288 or more = 50 Hz, fewer = 60 Hz (the menu on the A/V port too); and the pixel layer's still.
    // It follows VMODE b0 (the app's "Video system", app/lib/galaga.cc), not vmode_sys: the app sets the System Mode with picture_set_system alone and
    // writes no C64_VIDEOFORMAT (that moves sys_clk, the HDMI synthesizer's reference: HDMI at 62 Hz or 52 Hz; core-example #8), so vmode_sys stays PAL
    // and sys_clk at PAL's 31.53 MHz. 60 Hz: 501 x 263 dots of 4 sys_clk = 2004 x 263 = 59.82 Hz, the line av_rgb.v makes for (s60, vmode 0) (HT4 2004);
    // 50 Hz: 504 x 312 = 2016 x 312 = 50.12 Hz. VMODE is cpu_clk's: two flops into sys_clk. dx is 10 bits, so a longer line (520 dots) is not cut.
    (* ASYNC_REG = "TRUE" *) reg [1:0] r60_s = 2'b00;
    always @(posedge sys_clk) r60_s <= {r60_s[0], vmode[0]};
    wire       r60 = r60_s[1];
    reg [1:0] dph = 2'd0;
    reg [9:0] dx = 10'd0;
    reg [8:0] dy = 9'd0;
    always @(posedge sys_clk) begin
        dph <= dph + 2'd1;
        if (dph == 2'd3) begin
            if (dx >= (r60 ? 10'd500 : 10'd503)) begin
                dx <= 10'd0;
                dy <= (dy >= (r60 ? 9'd262 : 9'd311)) ? 9'd0 : dy + 9'd1;
            end else dx <= dx + 10'd1;
        end
    end
    assign pix_color = 4'd0;
    assign pix_x = dx;
    assign pix_y = dy;

    // ---------------------------------------------------------------- a load on every clock port (MultiCore's DDT cores do the same)
    galaga_clk_load ld_gclk (.clk(c64_gclk));
    galaga_clk_load ld_sid2 (.clk(sid2x_clk));
    galaga_clk_load ld_adc  (.clk(adc_bclk));

    assign c64_ce = 1'b1;               // the enable of the host's c64_gclk gate: 0 would stop that clock
    assign gate_frz = 1'b1;             // the app's C64_STOP may pause the core (top.v: app_pause = gate_frz & !machine_ctl[4])

    // ---------------------------------------------------------------- idle values (the host decoupler's, MultiCore host/top.v)
    assign IEC_ATN_O = 1'b0;
    assign IEC_CLOCK_O = 1'b0;
    assign IEC_DATA_O = 1'b0;
    assign c64_atn_o = 1'b1;
    assign c64_clk_o = 1'b1;
    assign c64_data_o = 1'b1;
    assign drv_clk_o = 1'b1;
    assign drv_data_o = 1'b1;
    assign SLOT_ADDRDIR = 1'b1;
    assign SLOT_ADDROEn = 1'b1;
    assign SLOT_BA = 1'b1;
    assign SLOT_DATADIR = 1'b1;
    assign SLOT_DATAOEn = 1'b1;
    assign SLOT_DOTCLK = 1'b0;
    assign SLOT_IO1n = 1'b1;
    assign SLOT_IO2n = 1'b1;
    assign SLOT_PHI2 = 1'b0;
    assign SLOT_ROMHn = 1'b1;
    assign SLOT_ROMLn = 1'b1;
    assign slot_a = {16{1'b1}};
    assign slot_ahi_t = 1'b1;
    assign slot_d_o = {8{1'b1}};
    assign slot_d_t = 1'b1;
    assign slot_rst_o = 1'b0;
    assign slot_rw = 1'b1;
    assign ap_addr = 16'd0;
    assign ap_req = 1'b0;
    assign ap_wdata = 8'd0;
    assign c_addr = 27'd0;
    assign c_cmd = 3'd0;
    assign c_en = 1'b0;
    assign c_wdf_data = 128'd0;
    assign c_wdf_mask = 16'd0;
    assign c_wdf_wren = 1'b0;
    assign cart_active = 1'b0;
    assign cram_rdata = 4'd0;
    assign d7ff_data = 8'd0;
    assign d7ff_ev = 1'b0;
    assign dbg_ev = 1'b0;
    assign dbg_own = 1'b0;
    assign dbg_stop = 1'b0;
    assign drive_dbg = 256'd0;
    assign drive_leds_n = 3'b111;
    assign drv_addr = 26'd0;
    assign drv_be = 4'd0;
    assign drv_tgl = 1'b0;
    assign drv_we = 1'b0;
    assign drv_wdata = 32'd0;
    assign paddle_adj_en = 1'b0;
    assign paddle_adj_o = 1'b0;
    assign paddle_dis_en = 1'b0;
    assign paddle_dis_o = 1'b0;
    assign pp_data = 8'd0;
    assign pp_eof = 1'b0;
    assign pp_req = 1'b0;
    assign pp_valid = 1'b0;
    assign ram_rdata = 8'd0;
    assign reu_cmd_addr = 24'd0;
    assign reu_cmd_valid = 1'b0;
    assign reu_cmd_we = 1'b0;
    assign reu_wdata = 16'd0;
    assign reu_wdata_we = 2'd0;
    assign sid_lv_data = 8'd0;
    assign sid_sock1_n = 1'b1;
    assign sid_sock2_n = 1'b1;
    assign sid_sock_addr = 1'b0;
    assign smp_f_addr = 27'd0;
    assign smp_f_tgl = 1'b0;
    assign c2n_motor_en = 1'b0;
    assign c2n_motor_o = 1'b0;
    assign c2n_read_en = 1'b0;
    assign c2n_read_o = 1'b0;
    assign c2n_sense_o = 1'b0;
    assign c2n_write_en = 1'b0;
    assign c2n_write_o = 1'b0;
    assign tx_view = 16'd0;
    assign win_cram_addr = 10'd0;
    assign win_cram_use = 1'b0;
    assign win_port_addr = 16'd0;
    assign win_port_rom = 1'b0;
    assign win_port_use = 1'b0;
    assign win_port_wdata = 8'd0;
    assign win_port_we = 1'b0;

endmodule
