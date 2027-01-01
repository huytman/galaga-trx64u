// SPDX-License-Identifier: GPL-3.0-or-later
// Made from the example core's file (cores/example/app/tests/test_example.cc). Owned by this core, yours to change; it is not part of the host contract.
//
// The host test of the Galaga core's library (lib/galaga.cc), built with the host's C++ compiler against the pinned SDK's include/ and the driver
// table of app/gateware.toml (the SDK's tools/descrec.py drivers). `trx64mc-cli test` builds and runs it with the host C++ compiler against the SDK restored by `trx64mc-cli restore` (`--require-sdk` fails without the SDK). A fake LibApi stands in for the base: the core's register window as an array, the board's System Mode, the settings.
//   L1  the library registers: its operations, its state, the export corehooks at major 1 reaching the member start
//   L2  init sets CTRL b0 (the hold) and release clears it, the other bits of CTRL stay: Reset and Restart Core hold and release the machine
//   L3  galaga.set_system: the System Mode goes to the board (picture_set_system), VMODE b0 is set for NTSC and PAL-60 and cleared for PAL, and the
//       app never writes C64_VIDEOFORMAT (io->video_format)
//   L4  start applies the stored "Video system" through the settings (the operation galaga.set_system with the value in force)
//   L6  galaga.put_rom: every byte goes to its place, a wrong size, a stopped clock and a byte that did not arrive are refused
//   L7  the high scores: put in when the factory table appears, saved once they stand still or before the core is left, never lost to a restart of the game,
//       to the RAM test, to a medium that refuses or to a file that is damaged
//   L5  a base of another major is refused
#include <stddef.h>
#include <stdio.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>
#include "libapi.h"
#include "libfmt.h"
#include "core_hooks.h"
#include "drvtab.h"

extern "C" int galaga_register(const LibApi *api, LibRecord *out);

static int fails;
#define CHECK(c) do { const bool ok_ = (c); printf("%s line %d: %s\n", ok_ ? "ok  " : "FAIL", __LINE__, #c); fails += !ok_; } while (0)

// ---- the base, as far as the library uses it
static uint8_t regs[0x10000];                // the core's window, offsets from 0x101A0000
static int board_sys = -1, video_format_calls = 0;
static uint8_t mem[0x10000];                 // the machine's RAM behind HSADDR / HSDATA (galaga_hs.v)
static uint32_t hsa() { return regs[DRV_machine_hsaddr_ADDR - DRV_ident_ADDR] | regs[DRV_machine_hsaddr_ADDR - DRV_ident_ADDR + 1] << 8; }
static uint8_t io_rd(uint32_t r) { return r == DRV_machine_hsdata_ADDR - DRV_ident_ADDR ? mem[hsa()] : r < sizeof regs ? regs[r] : 0; }
static void io_wr(uint32_t r, uint8_t v) { if (r == DRV_machine_hsdata_ADDR - DRV_ident_ADDR) mem[hsa()] = v; else if (r < sizeof regs) regs[r] = v; }

// the medium: galaga.hi and galaga.hi.bad in the core's folder saves/, and 0.2.0's place in the core's folder itself
struct F { bool there; uint8_t d[64]; uint32_t n; };
static F hi, badf, oldf;
static bool refuse;
static int saves;
static F *file(const char *p) { return !strcmp(p, "/SD/cores/galaga/saves/galaga.hi") ? &hi : !strcmp(p, "/SD/cores/galaga/saves/galaga.hi.bad") ? &badf : !strcmp(p, "/SD/cores/galaga/galaga.hi") ? &oldf : 0; }
static bool core_folder(const char *sub, char *out, int n) { snprintf(out, (size_t)n, "/SD/cores/galaga%s%s", sub ? "/" : "", sub ? sub : ""); return true; }
static bool fs_stat(const char *p, uint64_t *s, bool *d) { F *f = file(p); if (!f || !f->there) return false; *s = f->n; *d = false; return true; }
static int fs_load(const char *p, void *b, uint32_t max) { F *f = file(p); if (!f || !f->there) return -1; const uint32_t n = f->n < max ? f->n : max; memcpy(b, f->d, n); return (int)n; }
static bool fs_save(const char *p, const void *b, uint32_t n) { F *f = file(p); saves++; if (!f || refuse || n > 64) return false; memcpy(f->d, b, n); f->n = n; f->there = true; return true; }
static bool fs_remove(const char *p) { F *f = file(p); if (f) f->there = false; return true; }
static bool fs_rename(const char *a, const char *b) { *file(b) = *file(a); file(a)->there = false; return true; }
// the ROM window as galaga_romwin.v does it: BANK * 256 + offset, a CRC32 of what arrived
static uint8_t machine_rom[0x10000];
static int lose = -1;                        // the byte that gets lost
static uint32_t crc_state;
static void io_rom_write(uint32_t o, const void *p, uint32_t n)
{
    for (uint32_t i = 0; i < n; i++) {
        const uint32_t a = (regs[DRV_machine_bank_ADDR - DRV_ident_ADDR] * 256u + ((o + i) & 0x1FFF)) & 0xFFFF;
        if ((int)a == lose) {
            continue;
        }
        machine_rom[a] = ((const uint8_t *)p)[i];
        crc_state = (a ? crc_state : 0xFFFFFFFFu) ^ machine_rom[a];
        for (int k = 0; k < 8; k++) {
            crc_state = crc_state & 1u ? (crc_state >> 1) ^ 0xEDB88320u : crc_state >> 1;
        }
    }
    for (int i = 0; i < 4; i++) {
        regs[DRV_machine_romcrc_ADDR - DRV_ident_ADDR + i] = (uint8_t)(~crc_state >> (8 * i));
    }
}
static bool host_reset = true;               // the host's reset line, active from power-up (ultimate_sys.vhd c64_reset_i)
static void io_mode_reset(bool on) { host_reset = on; }
static void io_video_format(uint8_t) { video_format_calls++; }
static void board_video_set_system(int sys) { board_sys = sys; }

static LibRecord rec;
static int stored_system = 0;                // the value of "Video system" in force
static int settings_find(const char *key) { return strcmp(key, "Video system") == 0 ? 7 : -1; }
static int settings_value(int ix) { return ix == 7 ? stored_system : -1; }
static void settings_apply(int ix)           // the base: the setting's apply operation with the value in force
{
    for (int i = 0; ix == 7 && i < rec.nops; i++) {
        if (strcmp(rec.ops[i].name, "galaga.set_system") == 0) {
            OpArgs a;
            OpOut o;
            char msg[80] = "";
            memset(&a, 0, sizeof a);
            memset(&o, 0, sizeof o);
            a.n = 1;
            a.iv[0] = stored_system;
            o.msg = msg;
            o.msglen = sizeof msg;
            rec.ops[i].fn(0, a, o);
        }
    }
}

static uint32_t off(uint32_t addr) { return addr - DRV_ident_ADDR; }

static void poll(int n)
{
    OpArgs a;
    OpOut o;
    memset(&a, 0, sizeof a);
    memset(&o, 0, sizeof o);
    for (int i = 0; i < rec.nops; i++) {
        for (int k = 0; k < n && strcmp(rec.ops[i].name, "galaga.scores") == 0; k++) {
            rec.ops[i].fn(0, a, o);
        }
    }
}
// a table: the best score `top` in ten thousands, the others the factory's 20000
static const uint8_t names[15] = { 0x17, 0x2A, 0x17, 0x0A, 0x2A, 0x0A, 0x16, 0x2A, 0x16, 0x0C, 0x2A, 0x0C, 0x18, 0x2A, 0x18 };
static void table(uint8_t *t, int top, int letter)
{
    for (int s = 0; s < 5; s++) {
        const uint8_t v[6] = { 0, 0, 0, 0, (uint8_t)(s ? 2 : top % 10), (uint8_t)(!s && top > 9 ? top / 10 : 0x24) };
        memcpy(t + 6 * s, v, 6);
    }
    memcpy(t + 30, names, 15);
    if (letter) t[30] = (uint8_t)letter;
    memcpy(t + 45, t, 6);
}
static void game(const uint8_t *t) { memcpy(mem + 0x8A20, t, 45); memcpy(mem + 0x83ED, t + 45, 6); }
static bool shows(const uint8_t *t) { return !memcmp(mem + 0x8A20, t, 45) && !memcmp(mem + 0x83ED, t + 45, 6); }

static int set_system(int v)
{
    char msg[80] = "";
    OpArgs a;
    OpOut o;
    memset(&a, 0, sizeof a);
    memset(&o, 0, sizeof o);
    a.n = 1;
    a.iv[0] = v;
    o.msg = msg;
    o.msglen = sizeof msg;
    for (int i = 0; i < rec.nops; i++) {
        if (strcmp(rec.ops[i].name, "galaga.set_system") == 0) {
            return rec.ops[i].fn(0, a, o);
        }
    }
    return -1000;
}

static int put_rom(const uint8_t *p, uint32_t n)
{
    char msg[120] = "";
    OpArgs a;
    OpOut o;
    memset(&a, 0, sizeof a);
    memset(&o, 0, sizeof o);
    a.n = 1;
    a.pv[0] = p;
    a.nv[0] = n;
    o.msg = msg;
    o.msglen = sizeof msg;
    for (int i = 0; i < rec.nops; i++) {
        if (strcmp(rec.ops[i].name, "galaga.put_rom") == 0) {
            return rec.ops[i].fn(0, a, o);
        }
    }
    return -1000;
}

int main()
{
    SvcIo io;
    SvcBoard board;
    SvcSettings settings;
    LibApi api;
    memset(&io, 0, sizeof io);
    memset(&board, 0, sizeof board);
    memset(&settings, 0, sizeof settings);
    memset(&api, 0, sizeof api);
    memset(&rec, 0, sizeof rec);
    io.size = sizeof io;
    io.rd = io_rd;
    io.wr = io_wr;
    io.rom_write = io_rom_write;
    io.mode_reset = io_mode_reset;
    io.video_format = io_video_format;
    board.size = sizeof board;
    board.video_set_system = board_video_set_system;
    settings.size = sizeof settings;
    settings.find = settings_find;
    settings.value = settings_value;
    settings.apply = settings_apply;
    static SvcFs fs;
    static SvcCtx ctx;
    fs.size = sizeof fs; fs.stat = fs_stat; fs.load = fs_load; fs.save = fs_save; fs.remove = fs_remove; fs.rename = fs_rename;
    ctx.size = sizeof ctx; ctx.core_folder = core_folder;
    api.fs = &fs;
    api.ctx = &ctx;
    api.struct_size = sizeof api;
    api.abi_major = U2A_ABI_MAJOR;
    api.abi_minor = U2A_BASE_MINOR;
    api.io = &io;
    api.board = &board;
    api.settings = &settings;

    // L1
    CHECK(galaga_register(&api, &rec) == 0);
    bool save = false, sys = false;
    for (int i = 0; i < rec.nops; i++) {
        save = save || strcmp(rec.ops[i].name, "galaga.save") == 0;
        sys = sys || (strcmp(rec.ops[i].name, "galaga.set_system") == 0 && rec.ops[i].nargs == 1);
    }
    CHECK(rec.nops == 4 && !strcmp(rec.poll.op, "galaga.scores") && rec.poll.period_ms == 500 && !rec.poll.when_frozen && save && sys);
    CHECK(rec.nstates == 1 && strcmp(rec.states[0].name, "galaga.frames") == 0);
    CHECK(rec.nexport_list == 1 && strcmp(rec.export_list[0].name, "corehooks") == 0 && rec.export_list[0].major == 1);
    const CoreHooks *h = (const CoreHooks *)rec.export_list[0].table;
    CHECK(h && h->size == rec.export_list[0].size && h->size == offsetof(CoreHooks, menu_closed));
    CHECK(h && h->init && h->release && h->start && h->media_flush && h->media_pending && !h->warm_reset && !h->cold_start);
    if (!h || !h->init || !h->release || !h->start) {
        printf("test_galaga: FAILED\n");
        return 1;
    }

    // L2
    char msg[80] = "";
    const uint32_t ctrl = off(DRV_machine_ctrl_ADDR), vmode = off(DRV_machine_vmode_ADDR);
    regs[ctrl] = 0x02;
    CHECK(h->init(msg, sizeof msg) == 0 && regs[ctrl] == 0x03 && host_reset);
    CHECK(h->release(msg, sizeof msg) == 0 && regs[ctrl] == 0x02 && !host_reset);
    CHECK(h->init(msg, sizeof msg) == 0 && host_reset && h->release(msg, sizeof msg) == 0 && !host_reset);        // the menu's Reset

    // L3
    CHECK(set_system(1) == OPE_OK && board_sys == 1 && regs[vmode] == 1);
    CHECK(set_system(0) == OPE_OK && board_sys == 0 && regs[vmode] == 0);
    CHECK(set_system(2) == OPE_OK && board_sys == 2 && regs[vmode] == 1);
    CHECK(video_format_calls == 0);

    // L4
    set_system(0);
    stored_system = 1;
    CHECK(h->start(msg, sizeof msg) == 0 && board_sys == 1 && regs[vmode] == 1 && video_format_calls == 0);

    // L6
    static uint8_t img[43008];
    for (uint32_t i = 0; i < sizeof img; i++) {
        img[i] = (uint8_t)(i * 7 + (i >> 8));
    }
    const uint32_t status = off(DRV_machine_status_ADDR);
    regs[status] = 0x04;
    CHECK(put_rom(img, sizeof img) == OPE_OK && memcmp(machine_rom, img, sizeof img) == 0 && regs[off(DRV_machine_bank_ADDR)] == 0);
    CHECK(put_rom(img, sizeof img - 1) == OPE_FAILED);
    lose = 30000;
    CHECK(put_rom(img, sizeof img) == OPE_FAILED);
    lose = -1;
    regs[status] = 0x00;
    CHECK(put_rom(img, sizeof img) == OPE_FAILED);

    // L7
    uint8_t fac[51], a[51], b[51], junk[51];
    table(fac, 2, 0); table(a, 5, 0x0D); table(b, 12, 0x0E); memset(junk, 0x55, sizeof junk);
    regs[status] = 0x04;
    hi.there = true; hi.n = 51; memcpy(hi.d, a, 51);
    fflush(stdout);
    if (const pid_t kid = fork()) {                                                                // the library starts anew: a damaged file is put aside
        int st = 1;
        waitpid(kid, &st, 0);
        CHECK(st == 0);
    } else {
        hi.d[2] = 0x77; game(fac); poll(2);
        _exit(!(shows(fac) && badf.there && badf.d[2] == 0x77 && !hi.there && (game(a), poll(8), hi.there && !memcmp(hi.d, a, 51))));
    }
    fflush(stdout);
    if (const pid_t kid = fork()) {                                                                // the file of 0.2.0 moves to saves/
        int st = 1;
        waitpid(kid, &st, 0);
        CHECK(st == 0);
    } else {
        oldf = hi; hi.there = false; game(fac); poll(2);
        _exit(!(shows(a) && hi.there && !oldf.there && !memcmp(hi.d, a, 51)));
    }
    fflush(stdout);
    if (const pid_t kid = fork()) {                                                                // with both, the one in saves/ counts and the old one stays
        int st = 1;
        waitpid(kid, &st, 0);
        CHECK(st == 0);
    } else {
        oldf = hi; memcpy(oldf.d, b, 51); game(fac); poll(2);
        _exit(!(shows(a) && oldf.there && !memcmp(hi.d, a, 51)));
    }
    game(junk); poll(10); CHECK(shows(junk) && !saves && !h->media_pending());                    // the RAM test
    memset(mem, 0, sizeof mem); poll(10); CHECK(!saves && !h->media_pending());                    // cleared RAM
    game(fac); memcpy(mem + 0x83ED, junk, 6); poll(1); CHECK(!memcmp(mem + 0x8A20, fac, 45));      // the screen does not show the best score yet
    game(fac); poll(1); CHECK(shows(a) && !saves);                                               // the saved scores are in the game
    poll(10); CHECK(!saves && !h->media_pending());
    for (int l = 0x0A; l < 0x0E; l++) { table(b, 12, l); game(b); poll(3); }                       // a name being entered
    CHECK(!saves && h->media_pending());
    table(b, 12, 0x0E); game(b); poll(6); CHECK(saves == 1 && hi.n == 51 && !memcmp(hi.d, b, 51) && !h->media_pending());
    poll(50); CHECK(saves == 1);
    game(junk); poll(3); game(fac); poll(1); CHECK(shows(b) && saves == 1);                        // the game started over: nothing lost
    table(a, 13, 0x0A); game(a); CHECK(h->media_flush(msg, sizeof msg) == 0 && saves == 2 && !memcmp(hi.d, a, 51));      // left at once
    refuse = true; table(b, 14, 0x0B); game(b); poll(15); CHECK(saves == 3 && h->media_flush(msg, sizeof msg) != 0);
    refuse = false; poll(30); CHECK(!memcmp(hi.d, b, 51) && !h->media_pending());
    regs[status] = 0x05; table(a, 15, 0x0C); game(a); CHECK(!h->media_pending()); poll(10); CHECK(!memcmp(hi.d, b, 51));     // held in reset
    regs[status] = 0x04;

    // L5
    api.abi_major = U2A_ABI_MAJOR + 1;
    CHECK(galaga_register(&api, &rec) != 0);

    printf(fails ? "test_galaga: FAILED\n" : "test_galaga: ok\n");
    return fails ? 1 : 0;
}
