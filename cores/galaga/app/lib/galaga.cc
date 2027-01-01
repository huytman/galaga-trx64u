// SPDX-License-Identifier: GPL-3.0-or-later
// Made from the example core's file (cores/example/app/lib/example.cc). Owned by this core, yours to change; it is not part of the host contract.
// What this file fixes: a picture of W x H = 288 x 288 RGB565 pixels, rows of W x 2 bytes packed (the host's stride, the same numbers as app/desc.toml [video] w and h
// and galaga_rotw.v), and the ROM image's 43008 bytes.
//
// The code of the Galaga core (the library `galaga` of app/sdk.toml, the hooks desc.toml names): the core hooks, four operations and one state.
//   init, release    hold the machine and let it go (CTRL b0): the base's Reset and Restart Core hold and release with these two calls
//   start            the "Video system" in force once more at the start (the hooks below say why)
//   galaga.put_rom   the ROM image galaga.rom into the machine, 8 KB at a time, checked by the CRC32 the gateware makes of the bytes that arrived
//   galaga.save     the picture on the screen as a BMP file shot_NNN.bmp in the core's folder (cores/galaga/ beside the .cor, on the USB stick
//                    or the SD card it was started from): file access through the base (svc fs), the frame buffer through the DDR2 window (svc io)
//   galaga.set_system  the setting "Video system": the System Mode of the host's outputs and the 60 Hz raster (VMODE b0)
//   galaga.scores   the poll that keeps the high scores in galaga.hi in the core's folder saves/ (see "the high scores" below); media_flush and media_pending
//                    write what is new before a reset, a power-off and the way back to the host menu
//   galaga.frames   the frame counter of the gateware (INFO, 0x0A8): it rises while the picture runs and stands while the menu has it frozen
// All are reachable over the network as every operation of the app is (the base's REST service: GET /v1/state, POST /v1/ops).
// The registers are named by the driver table the SDK generates from gateware.toml (DRV_<block>_<property>_ADDR), relative to the core window.
#include <stddef.h>
#include <stdint.h>
#include "libapi.h"
#include "libfmt.h"
#include "core_hooks.h"
#include "drvtab.h"
#include "bmp.h"

namespace {

const LibApi *g_api;

enum { W = 288, H = 288, ROW = W * 2, DDR_WINDOW = 0x01000000 };
uint8_t g_file[BMP565_HEADER + ROW * H];
char g_frames[16];

uint32_t reg(uint32_t addr) { return addr - DRV_ident_ADDR; }

uint32_t rd32(uint32_t addr)
{
    uint32_t v = 0;
    for (int i = 3; i >= 0; i--) {
        v = (v << 8) | g_api->io->rd(reg(addr) + (uint32_t)i);
    }
    return v;
}

int fail(OpOut &o, const char *why)
{
    int p = 0;
    str_add(o.msg, o.msglen, &p, why);
    return OPE_FAILED;
}

// The machine's download port cannot be read back; galaga_romwin.v sums what arrived instead (CRC32, new with the byte for address 0).
enum { ROM_BYTES = 43008, ROM_CHUNK = 0x2000 };

uint32_t crc32(const uint8_t *p, uint32_t n)
{
    uint32_t c = 0xFFFFFFFFu;
    while (n--) {
        c ^= *p++;
        for (int k = 0; k < 8; k++) {
            c = c & 1u ? (c >> 1) ^ 0xEDB88320u : c >> 1;
        }
    }
    return ~c;
}

int put_rom(CoreCtx *, const OpArgs &a, OpOut &o)
{
    if (!g_api->io) {
        return fail(o, "No register window");
    }
    if (a.len(0) != ROM_BYTES) {
        return fail(o, "galaga.rom must be 43008 bytes; make it with make_galaga_rom.py");
    }
    if (!(g_api->io->rd(reg(DRV_machine_status_ADDR)) & 0x04)) {
        return fail(o, "The core's 18 MHz clock does not run");
    }
    const uint8_t *rom = a.p(0);
    for (uint32_t at = 0; at < ROM_BYTES; at += ROM_CHUNK) {
        const uint32_t left = ROM_BYTES - at;
        g_api->io->wr(reg(DRV_machine_bank_ADDR), (uint8_t)(at >> 8));
        g_api->io->rom_write(0, rom + at, left < ROM_CHUNK ? left : ROM_CHUNK);
    }
    g_api->io->wr(reg(DRV_machine_bank_ADDR), 0);
    if ((g_api->io->rd(reg(DRV_machine_status_ADDR)) & 0x08) || rd32(DRV_machine_romcrc_ADDR) != crc32(rom, ROM_BYTES)) {
        return fail(o, "The core did not take the ROM image");
    }
    return OPE_OK;
}

int save(CoreCtx *, const OpArgs &, OpOut &o)
{
    if (!g_api->io || !g_api->ctx || !g_api->fs) {
        return fail(o, "No register window or file service");
    }
    const uint8_t latest = g_api->io->rd(reg(DRV_video_fb_latest_ADDR));
    if (!(latest & 0x80)) {
        return fail(o, "No complete frame yet");
    }
    const uint32_t base = rd32(DRV_video_fb_base_ADDR), stride = rd32(DRV_video_fb_stride_ADDR);
    if (base < DDR_WINDOW) {
        return fail(o, "The frame buffer lies below the DDR2 window");
    }
    const uint32_t off = base - DDR_WINDOW + (latest & 3u) * stride;
    const uint32_t size = bmp565_header(g_file, W, H);
    for (int y = 0; y < H; y++) {
        g_api->io->ddr_read(off + (uint32_t)y * ROW, g_file + BMP565_HEADER + (H - 1 - y) * ROW, ROW);
    }
    char dir[200], path[240];
    if (!g_api->ctx->core_folder(nullptr, dir, sizeof dir)) {
        return fail(o, "Not started from a .cor: no core folder");
    }
    for (uint32_t n = 0; n < 1000; n++) {
        int p = 0;
        str_add(path, sizeof path, &p, dir);
        str_add(path, sizeof path, &p, "/shot_");
        str_num(path, sizeof path, &p, n, 3);
        str_add(path, sizeof path, &p, ".bmp");
        uint64_t sz;
        bool isdir;
        if (g_api->fs->stat(path, &sz, &isdir)) {
            continue;
        }
        if (!g_api->fs->save(path, g_file, size)) {
            return fail(o, "The medium refused the file");
        }
        int q = 0;
        str_add(o.msg, o.msglen, &q, "Saved ");
        str_add(o.msg, o.msglen, &q, path);
        return OPE_OK;
    }
    return fail(o, "shot_000.bmp to shot_999.bmp exist already");
}

// The System Mode of the host's outputs and the raster that goes with it (core-example #8, verified on the board with a Vectrex and an Intellivision
// core): board->video_set_system (the base's picture_set_system: the 50 or 60 Hz HDMI row, the System Mode the menu shows) and nothing else of the
// host. No io->video_format (C64_VIDEOFORMAT): that moves sys_clk, the reference of the HDMI synthesizer, and HDMI runs at 62 Hz (NTSC) or 52 Hz
// (PAL-60). Then VMODE b0, which the raster on pix_y follows (layer2_galaga.v): the A/V port runs 60 Hz below 288 lines. VMODE is a register of its
// own: a reg_bind register is written whole from its settings at every commit, and a bit of another meaning in it would be cleared.
enum { SYS_PAL = 0, SYS_NTSC = 1, SYS_PAL60 = 2 };

void set_system(int sys)
{
    g_api->board->video_set_system(sys);
    g_api->io->wr(reg(DRV_machine_vmode_ADDR), sys == SYS_NTSC || sys == SYS_PAL60 ? 1 : 0);
}

int set_system_op(CoreCtx *, const OpArgs &a, OpOut &o)
{
    if (!g_api->io || !g_api->board) {
        return fail(o, "No register window or board service");
    }
    const int v = a.i(0);
    set_system(v < SYS_PAL || v > SYS_PAL60 ? SYS_PAL : v);
    return OPE_OK;
}

// ---- the high scores
// The game keeps its five best in RAM: at 0x8A20 five scores of six digits (lowest digit first, 0x24 a blank), then five names of three characters; and the
// best score once more as characters on the screen at 0x83ED, which the game compares with. galaga.hi is those 45 + 6 bytes, the format of the MiSTer core's
// .nvm file. The game writes its factory table once its RAM test is over; that table, seen in RAM, says "now", and the saved one goes in. It appears
// again when the game starts over, and is never saved over better scores. The table is saved when it has stood still for four polls, so not at every
// letter while a name is being entered.
enum { HS_TABLE = 45, HS_TOP = 6, HS_BYTES = HS_TABLE + HS_TOP, HS_STEADY = 4 };
const uint8_t hs_factory_score[HS_TOP] = { 0, 0, 0, 0, 2, 0x24 };
const uint8_t hs_factory[HS_TABLE] = { 0, 0, 0, 0, 2, 0x24, 0, 0, 0, 0, 2, 0x24, 0, 0, 0, 0, 2, 0x24, 0, 0, 0, 0, 2, 0x24, 0, 0, 0, 0, 2, 0x24,
                                       0x17, 0x2A, 0x17, 0x0A, 0x2A, 0x0A, 0x16, 0x2A, 0x16, 0x0C, 0x2A, 0x0C, 0x18, 0x2A, 0x18 };
uint8_t hs_best[HS_TABLE], hs_last[HS_TABLE];
bool hs_have, hs_read;                       // hs_best holds something; the file was looked for
int hs_steady, hs_wait;

bool hs_ready()
{
    for (int n = 0; n < 1000; n++) {
        if (!(g_api->io->rd(reg(DRV_machine_hsbusy_ADDR)) & 1)) {
            return true;
        }
    }
    return false;
}

bool hs_at(int i)
{
    const uint32_t a = i < HS_TABLE ? 0x8A20u + (uint32_t)i : 0x83EDu + (uint32_t)(i - HS_TABLE);
    g_api->io->wr(reg(DRV_machine_hsaddr_ADDR), (uint8_t)a);
    g_api->io->wr(reg(DRV_machine_hsaddr_ADDR) + 1, (uint8_t)(a >> 8));
    return hs_ready();
}

bool hs_peek(uint8_t *p)
{
    for (int i = 0; i < HS_BYTES; i++) {
        if (!hs_at(i)) {
            return false;
        }
        p[i] = g_api->io->rd(reg(DRV_machine_hsdata_ADDR));
    }
    return true;
}

void hs_poke(const uint8_t *p)
{
    for (int i = 0; i < HS_BYTES; i++) {
        if (!hs_at(i)) {
            return;
        }
        g_api->io->wr(reg(DRV_machine_hsdata_ADDR), p[i]);
        if (!hs_ready()) {
            return;
        }
    }
}

// Five scores of the game's own making: digits with blanks above them, falling from the first to the fifth, none below the factory's 20000. The patterns
// of the RAM test and an empty RAM are none.
bool hs_valid(const uint8_t *t)
{
    uint32_t before = 0xFFFFFFFFu;
    for (int s = 0; s < 5; s++) {
        uint32_t v = 0;
        bool digits = false;
        for (int i = HS_TOP - 1; i >= 0; i--) {
            const uint8_t d = t[s * HS_TOP + i];
            if (d > 9 && (d != 0x24 || digits)) {
                return false;
            }
            digits = digits || d <= 9;
            v = v * 10 + (d <= 9 ? d : 0);
        }
        if (v < 20000 || v > before) {
            return false;
        }
        before = v;
    }
    for (int i = 5 * HS_TOP; i < HS_TABLE; i++) {
        if (t[i] > 0x2F) {
            return false;
        }
    }
    return true;
}

bool hs_same(const uint8_t *a, const uint8_t *b, int n)
{
    while (n--) {
        if (*a++ != *b++) {
            return false;
        }
    }
    return true;
}

void hs_copy(uint8_t *to, const uint8_t *from, int n)
{
    while (n--) {
        *to++ = *from++;
    }
}

bool hs_path(char *path, int n, const char *name, const char *sub = "saves")
{
    char dir[200];
    if (!g_api->ctx || !g_api->fs || !g_api->ctx->core_folder(sub, dir, sizeof dir)) {
        return false;
    }
    int p = 0;
    str_add(path, n, &p, dir);
    str_add(path, n, &p, name);
    return true;
}

// The file, once. Version 0.2.0 kept it in the core's folder itself: such a file moves to saves/ when there is none yet. One that is not a table of this game is put aside as galaga.hi.bad instead of being overwritten.
void hs_load()
{
    char path[240], bad[240], old[240];
    uint8_t f[HS_BYTES + 1];
    uint64_t size;
    bool dir;
    if (hs_read || !hs_path(path, sizeof path, "/galaga.hi")) {
        return;
    }
    hs_read = true;
    if (!g_api->fs->stat(path, &size, &dir) && hs_path(old, sizeof old, "/galaga.hi", nullptr) && g_api->fs->stat(old, &size, &dir) && !dir) {
        g_api->fs->rename(old, path);
    }
    if (!g_api->fs->stat(path, &size, &dir) || dir) {
        return;
    }
    if (g_api->fs->load(path, f, sizeof f) == HS_BYTES && hs_valid(f)) {
        hs_copy(hs_best, f, HS_TABLE);
        hs_have = true;
    } else if (hs_path(bad, sizeof bad, "/galaga.hi.bad")) {
        g_api->fs->remove(bad);
        g_api->fs->rename(path, bad);
    }
}

// The table in RAM when it is one worth a file: whole, not the factory's, not the saved one. t gets all 51 bytes.
bool hs_new(uint8_t *t)
{
    return g_api && g_api->io && !(g_api->io->rd(reg(DRV_machine_status_ADDR)) & 0x01) && hs_peek(t) && hs_valid(t)
        && !hs_same(t, hs_factory, HS_TABLE) && !(hs_have && hs_same(t, hs_best, HS_TABLE));
}

bool hs_save(const uint8_t *t)
{
    char path[240];
    uint8_t f[HS_BYTES];
    if (!hs_path(path, sizeof path, "/galaga.hi")) {
        return false;
    }
    hs_copy(f, t, HS_TABLE);
    hs_copy(f + HS_TABLE, t, HS_TOP);        // the best score as the screen shows it: the first of the table
    if (!g_api->fs->save(path, f, HS_BYTES)) {
        return false;
    }
    hs_copy(hs_best, t, HS_TABLE);
    hs_have = true;
    return true;
}

// The poll, twice a second while the machine runs. A medium that refuses is asked again after ten seconds.
int scores(CoreCtx *, const OpArgs &, OpOut &)
{
    uint8_t t[HS_BYTES];
    if (!g_api->io || (g_api->io->rd(reg(DRV_machine_status_ADDR)) & 0x01) || !hs_peek(t) || !hs_valid(t)) {
        hs_steady = 0;
        return OPE_OK;
    }
    hs_load();
    if (hs_same(t, hs_factory, HS_TABLE)) {
        if (hs_have && hs_same(t + HS_TABLE, hs_factory_score, HS_TOP)) {
            uint8_t f[HS_BYTES];
            hs_copy(f, hs_best, HS_TABLE);
            hs_copy(f + HS_TABLE, hs_best, HS_TOP);
            hs_poke(f);
        }
        hs_steady = 0;
        return OPE_OK;
    }
    if (!hs_same(t, hs_last, HS_TABLE)) {
        hs_copy(hs_last, t, HS_TABLE);
        hs_steady = 0;
        hs_wait = 0;
        return OPE_OK;
    }
    if (hs_steady < HS_STEADY) {
        hs_steady++;
    }
    if (hs_wait) {
        hs_wait--;
    } else if (hs_steady >= HS_STEADY && !(hs_have && hs_same(t, hs_best, HS_TABLE)) && !hs_save(t)) {
        hs_wait = 20;
    }
    return OPE_OK;
}

bool hook_media_pending()
{
    uint8_t t[HS_BYTES];
    return hs_new(t);
}

int hook_media_flush(char *msg, int msglen)
{
    uint8_t t[HS_BYTES];
    if (hs_new(t) && !hs_save(t)) {
        int p = 0;
        str_add(msg, msglen, &p, "The high scores could not be saved");
        return 1;
    }
    return 0;
}

const char *frames(CoreCtx *)
{
    int p = 0;
    str_num(g_frames, sizeof g_frames, &p, g_api && g_api->io ? rd32(DRV_machine_frames_ADDR) : 0, 1);
    return g_frames;
}

const ArgSpec system_arg[] = { ARG_INT("value", SYS_PAL, SYS_PAL60) };
const ArgSpec rom_arg[] = { ARG_BLOB("data") };
const LibOpDecl ops[] = { { "galaga.put_rom", rom_arg, 1, put_rom }, { "galaga.save", nullptr, 0, save }, { "galaga.set_system", system_arg, 1, set_system_op },
                            { "galaga.scores", nullptr, 0, scores } };
const LibStateDecl states[] = { { "galaga.frames", frames } };

// ---- the core hooks (core_hooks.h; their meaning is MultiCore's coreapp/src/desc.h, CoreDesc::init and release)
// init holds the machine, release lets it go. The base's Reset (the task "Reset", machine.cold_reset) is init, the reset-time settings, reset_ms of
// desc.toml, release. Restart Core (machine.restart) is the cold_start hook when a core has one (this one has none), then init, the ROMs, every
// setting, reset_ms, release (MultiCore coreapp/src/boot.cc, boot_restart and reload). A start is init, every setting, release, then start. With
// hooks that do nothing neither entry resets the machine (audit A34). The hold is CTRL b0, which holds the machine's processors in
// reset (layer2_galaga.v; the picture's raster runs on); the other bits of CTRL stay as they are.
// The host has a reset of its own beside it (core_reset_req, which layer2_galaga.v obeys): it is ACTIVE from power-up until the app writes C64_MODE, so
// release has to let go of it too (mode_reset), else the machine never starts: a picture full of the character 0.
int ctrl_hold(bool on, char *msg, int msglen)
{
    if (!g_api->io) {
        int p = 0;
        str_add(msg, msglen, &p, "No register window");
        return 1;
    }
    const uint32_t r = reg(DRV_machine_ctrl_ADDR);
    const uint8_t v = g_api->io->rd(r);
    g_api->io->wr(r, on ? (uint8_t)(v | 1u) : (uint8_t)(v & ~1u));
    g_api->io->mode_reset(on);
    return 0;
}
int hook_init(char *msg, int msglen) { return ctrl_hold(true, msg, msglen); }
int hook_release(char *msg, int msglen) { return ctrl_hold(false, msg, msglen); }

// start runs once, after the groups of the api exist and after the base applied every setting at the start (MultiCore coreapp/src/boot.cc
// boot_apply_settings, run.cc hooks_start), so galaga.set_system has run by then and this call finds both already in force. It is the place
// for what a core sets once at its start: a core whose machine has one system and no such setting makes its video_set_system call and sets its
// raster bit here.
int hook_start(char *, int)
{
    const int ix = g_api->settings ? g_api->settings->find("Video system") : -1;
    if (ix >= 0) {
        g_api->settings->apply(ix);           // the operation galaga.set_system with the value in force
    }
    return 0;
}

// The table reaches the member start (`size` and the size of the export end before menu_closed): the base calls init, release, media_flush, media_pending
// and start and no member after them.
const CoreHooks hooks = { offsetof(CoreHooks, menu_closed), hook_init, hook_release, 0, 0, hook_media_flush, hook_media_pending, hook_start };
const LibExportDecl exports[] = { { "corehooks", 1, &hooks, (uint32_t)offsetof(CoreHooks, menu_closed) } };

}  // namespace

extern "C" int galaga_register(const LibApi *api, LibRecord *out)
{
    if (api->abi_major != U2A_ABI_MAJOR) {
        return 1;
    }
    g_api = api;
    out->ops = ops;
    out->nops = 4;
    out->poll.op = "galaga.scores";
    out->poll.period_ms = 500;
    out->poll.when_frozen = false;       // the game stands then, and so does its table; media_flush covers what leaves the core from the menu
    out->states = states;
    out->nstates = 1;
    out->export_list = exports;
    out->nexport_list = 1;
    return 0;
}
