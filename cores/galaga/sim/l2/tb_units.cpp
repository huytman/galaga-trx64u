// Unit checks of galaga_rotw, galaga_romwin and galaga_audio.  Exit 0 = all pass.
#include "Vtb_units.h"
#include "verilated.h"
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <map>
#include <vector>
static int bad = 0;
#define CHECK(c, ...) do { bool ok_ = (c); printf("%s  ", ok_ ? "ok  " : "FAIL"); printf(__VA_ARGS__); printf("\n"); if (!ok_) bad++; } while (0)
static Vtb_units t; static double now = 0;
struct Clk { double half, next; }; static Clk c18{27.778, 27.778}, ccpu{5, 5}, cui{4.0, 4.1}, cm{40.69, 40.7};      // ui: 125 MHz
static std::vector<unsigned char> ram; static long writes = 0, masked = 0, stray = 0; static bool stall = false, rom_clk = true; static int bufmask = 0;
static std::map<int, int> rom; static unsigned rnd = 1; static unsigned rng() { return rnd = rnd * 1103515245u + 12345u, rnd >> 16; }
static bool step() {                                    // to the next clock edge; true on a rising edge of clk18
    double n = fmin(fmin(c18.next, ccpu.next), fmin(cui.next, cm.next)); now = n; bool r = false;
    if (c18.next == n) { c18.next += c18.half; t.clk18 = !t.clk18; if (rom_clk) t.clk18_rom = t.clk18; r = t.clk18; if (r && t.dn_wr) rom[t.dn_addr] = t.dn_data; }
    if (ccpu.next == n) { ccpu.next += ccpu.half; t.cpu_clk = !t.cpu_clk; }
    bool ur = false;
    if (cui.next == n) { cui.next += cui.half; t.ui_clk = !t.ui_clk; ur = t.ui_clk;
        if (ur && t.e_en && t.e_rdy) { long a = (long)t.e_addr * 2; writes++; if (t.e_mask) masked++;
            long o = a - 0x01C00000; int b = o >> 20; long in = o & 0xFFFFF;
            if (o < 0 || b > 3 || in + 16 > 288 * 288 * 2 || (a & 15)) stray++;
            else { bufmask |= 1 << b; for (int i = 0; i < 16; i++) ram[o + i] = t.e_data[i / 4] >> (8 * (i % 4)); } } }
    if (cm.next == n) { cm.next += cm.half; t.mclk = !t.mclk; }
    t.eval();
    if (ur) { t.e_rdy = stall ? (rng() % 4 == 0) : 1; t.eval(); }
    return r;
}
static void tick18() { while (!step()) {} }
static unsigned char pix(int f, int s, int p) { return (unsigned char)(p * 7 + s * 13 + f * 31 + (p ^ s)); }
static unsigned short c565(int c) { int r = c >> 5, g = (c >> 2) & 7, b = c & 3; return (r << 2 | r >> 1) << 11 | (g << 3 | g) << 5 | (b << 3 | b << 1 | b >> 1); }
static void frame(int f) {                              // the machine's raster: 264 lines of 384 pixels, a pixel every 3 clocks, blanks change inside hblank
    for (int l = 0; l < 264; l++) for (int x = 0; x < 384; x++) for (int k = 0; k < 3; k++) {
        t.ce = k == 0; t.hblank = x < 96; if (x == 40) t.vblank = l < 40;
        t.rgb = (!t.hblank && l >= 40) ? pix(f, l - 40, x - 96) : 0xFF;   tick18(); }
}
static long wrong(int f, int buf, bool flat) {          // the expected frame is worked out from the definition of the turn, not from the RTL
    long n = 0; for (int y = 0; y < 288; y++) for (int x = 0; x < 288; x++) {
        int e = 0; if (flat) { if (y >= 32 && y < 256) e = c565(pix(f, y - 32, x)); } else if (x >= 32 && x < 256) e = c565(pix(f, 223 - (x - 32), y));
        long o = ((long)buf << 20) + (y * 288 + x) * 2; if ((ram[o] | ram[o + 1] << 8) != e) n++; }
    return n;
}
static bool dma(int bank, int a, int d, bool we, double limit = 100000) {
    t.bank = bank; t.dma_addr = a; t.dma_wdata = d; t.dma_we = we; t.dma_rom = 1; int was = t.dma_done; t.dma_tgl = !t.dma_tgl; double t0 = now;
    while (t.dma_done == was) { step(); if (now - t0 > limit) return false; } return true;
}
int main() {
    ram.assign(4 << 20, 0xA5); t.rst18 = 1; t.ui_rst = 1; t.vblank = t.hblank = 1; t.e_rdy = 1; t.snd = 20000; t.eval();
    for (int i = 0; i < 50; i++) tick18(); t.rst18 = 0; t.ui_rst = 0;
    int seq = t.seq;
    frame(1); frame(2);                                 // the frame counts once its last write is in; the blank lines of the next frame leave room for it
    for (int i = 0; i < 40 * 384 * 3; i++) { t.ce = i % 3 == 0; t.vblank = t.hblank = 1; tick18(); }
    CHECK((unsigned char)(t.seq - seq) == 2 && (t.latest & 0x80), "two frames reported (seq +%d, latest %02x)", (unsigned char)(t.seq - seq), t.latest);
    CHECK(wrong(2, t.latest & 3, false) == 0, "rotated frame: every pixel of 288 x 288 (%ld wrong)", wrong(2, t.latest & 3, false));
    t.flat = 1; frame(3); for (int i = 0; i < 40 * 384 * 3; i++) { t.ce = i % 3 == 0; t.vblank = t.hblank = 1; tick18(); }
    CHECK(wrong(3, t.latest & 3, true) == 0, "flat frame (%ld wrong)", wrong(3, t.latest & 3, true));
    t.flat = 0; stall = true; frame(4); frame(5); for (int i = 0; i < 40 * 384 * 3; i++) { t.ce = i % 3 == 0; t.vblank = t.hblank = 1; tick18(); }
    CHECK(wrong(5, t.latest & 3, false) == 0, "rotated again over a buffer that was flat, the DDR2 busy 3 clocks of 4 (%ld wrong)", wrong(5, t.latest & 3, false));
    CHECK(t.over == 0 && masked == 0 && stray == 0 && bufmask == 15, "%ld writes: overruns %d, masked %ld, outside the buffers %ld, buffers used %x", writes, t.over, masked, stray, bufmask);
    stall = false;

    unsigned crc = 0xFFFFFFFF; bool all = true; std::vector<int> img(43008);
    for (int i = 0; i < 43008; i++) { img[i] = rng() & 255; crc ^= img[i]; for (int k = 0; k < 8; k++) crc = crc & 1 ? crc >> 1 ^ 0xEDB88320u : crc >> 1; }
    double t0 = now; for (int i = 0; i < 43008; i++) all &= dma((i >> 13) << 5, 0x4000 + (i & 0x1FFF), img[i], true);
    long diff = 0; for (int i = 0; i < 43008; i++) if (!rom.count(i) || rom[i] != img[i]) diff++;
    CHECK(all && diff == 0 && rom.size() == 43008, "ROM window: 43008 bytes arrive (%ld wrong, %zu addresses, %.1f ms)", diff, rom.size(), (now - t0) / 1e6);
    CHECK(t.crc == ~crc && !t.rom_err, "ROMCRC %08x, the file's %08x", t.crc, ~crc);
    size_t n = rom.size(); all = dma(0, 0x4000, 0, false); CHECK(all && rom.size() == n && t.crc == ~crc, "a read is answered and changes nothing");
    rom_clk = false; t0 = now; all = dma(0, 0x4001, 1, true); CHECK(all && t.rom_err, "no 18 MHz clock: answered after %.1f us, error set", (now - t0) / 1e3);
    rom_clk = true; for (int i = 0; i < 20; i++) tick18(); dma(0, 0x4000, 7, true); CHECK(!t.rom_err, "the error goes with the next image");

    auto run = [&](double hz, double amp, double ms) { int lo = 1 << 30, hi = -(1 << 30); double s = now;
        while (now - s < ms * 1e6) { t.snd = 20000 + (int)(amp * sin(6.2831853 * hz * now / 1e9)); tick18(); int a = (int)(t.audio << 8) >> 8; if (now - s > ms * 5e5) { lo = a < lo ? a : lo; hi = a > hi ? a : hi; } }
        return std::pair<int, int>(lo, hi); };
    auto q = run(1000, 0, 4); CHECK(abs(q.first) < 20000 && abs(q.second) < 20000, "a constant level is silence (%d..%d)", q.first, q.second);
    auto a = run(1000, 5000, 8); CHECK(a.second > 400000 && a.first < -400000 && abs(a.second + a.first) < 200000, "1 kHz +-5000 comes out as %d..%d", a.first, a.second);
    t.mute = 1; q = run(1000, 5000, 2); CHECK(q.first == 0 && q.second == 0, "muted: %d..%d", q.first, q.second);
    printf(bad ? "%d checks FAILED\n" : "all unit checks pass\n", bad); return bad != 0;
}
