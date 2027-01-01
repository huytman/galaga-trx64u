// The whole core: layer2_galaga with the machine, driven as the host and the app drive it.  The ROM goes in through the app's DMA window.
//   Vlayer2_galaga ROM OUTDIR FRAMES [SAVE_EVERY] [WHAT@FRAME[+LEN] ...]     (LEN: frames held, 6 without it)
//   WHAT: coin start fire left right (keyboard)  jfire jleft jright (joystick 2)  pcoin pstart pfire pleft pright (pad 1)
//         halt (the host's c64_halt_req)  flat (Rotate picture = Off)
//         hsdump (prints the high-score table)  hsput (writes HSFILE, 51 bytes, into it, as the app does)
//   LOAD=FILE / SAVE=FILE: checkpoints.  Every SAVE_EVERY frames the buffer the core reports as the latest goes to OUTDIR as a PPM, 288 x 288.
#include "Vlayer2_galaga.h"
#include "verilated.h"
#include "verilated_save.h"
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>
static Vlayer2_galaga t; static std::vector<unsigned char> ram(4 << 20, 0xA5); static long clk = 0, stray = 0, masked = 0; static int bad = 0; static FILE *au;
#define CHECK(c, ...) do { bool ok_ = (c); printf("%s  ", ok_ ? "ok  " : "FAIL"); printf(__VA_ARGS__); printf("\n"); if (!ok_) bad++; } while (0)
static void host(bool v) {                              // cpu_clk, ui_clk and sys_clk together, 36 MHz here: slower than the board's, so harder for the DDR2 side
    if (v && t.e_en && t.e_rdy) { long o = (long)t.e_addr * 2 - 0x01C00000, in = o & 0xFFFFF; if (t.e_wdf_mask) masked++;
        if (o < 0 || (o >> 20) > 3 || in + 16 > 288 * 288 * 2 || (o & 15)) stray++; else for (int i = 0; i < 16; i++) ram[o + i] = t.e_wdf_data[i / 4] >> (8 * (i % 4)); }
    t.cpu_clk = t.ui_clk = t.sys_clk = v; t.eval();
}
static void tick() {                                    // one cycle of the 18 MHz clock with two host cycles, whose edges fall beside its own
    extern void pll(bool); pll(1); t.mclk = 1; t.eval(); host(1); host(0); pll(0); t.mclk = 0; t.eval(); host(1); host(0);
    if (clk++ % 384 == 0 && au) { short s = (short)((int)(t.audio_l << 8) >> 16); fwrite(&s, 2, 1, au); }
}
#include "Vlayer2_galaga___024root.h"
void pll(bool v) { t.rootp->layer2_galaga__DOT__u_clk18__DOT__pll__DOT__clk = v; }
static void wr(int a, int d) { t.cw_addr = a; t.cw_wdata = d; t.cw_we = 1; host(1); host(0); t.cw_we = 0; for (int i = 0; i < 4; i++) { host(1); host(0); } }
static int rd(int a) { t.cw_addr = a; t.cw_re = 1; host(1); host(0); t.cw_re = 0; for (int i = 0; i < 20; i++) { if (t.cw_ack) return t.cw_rdata; host(1); host(0); } return -1; }
static unsigned rd32(int a) { unsigned v = 0; for (int i = 0; i < 4; i++) v |= (unsigned)rd(a + i) << (8 * i); return v; }
static void shot(const std::string &p) { const unsigned char *b = &ram[(long)(rd(0xC0) & 3) << 20]; FILE *f = fopen(p.c_str(), "wb"); fprintf(f, "P6\n288 288\n255\n");
    for (int i = 0; i < 288 * 288; i++) { int c = b[2 * i] | b[2 * i + 1] << 8; unsigned char q[3] = {(unsigned char)((c >> 11) * 255 / 31), (unsigned char)((c >> 5 & 63) * 255 / 63), (unsigned char)((c & 31) * 255 / 31)}; fwrite(q, 1, 3, f); } fclose(f); }
static void slow() { extern void pll(bool); for (int v = 1; v >= 0; v--) { pll(v); t.eval(); for (int i = 0; i < 3; i++) { host(1); host(0); } } }     // the board's ratio: 5.6 cpu_clk to one clk18, 6 here
static int hswait() { int n = 0; while (rd(0xB3)) if (++n > 999) return 0; else slow(); return 1; }
static int hsrd(int a) { wr(0xB0, a & 255); wr(0xB1, a >> 8); return hswait() ? rd(0xB2) : -1; }
static void hswr(int a, int d) { wr(0xB0, a & 255); wr(0xB1, a >> 8); hswait(); wr(0xB2, d); hswait(); }
static int hsat(int i) { return i < 45 ? 0x8A20 + i : 0x83ED + i - 45; }
struct Ev { std::string k; int f, n; bool done = false; };
int main(int c, char **v) {
    if (c < 4) return 2;
    FILE *f = fopen(v[1], "rb"); std::vector<unsigned char> rom(43008); if (!f || fread(rom.data(), 1, 43008, f) != 43008) { fprintf(stderr, "bad ROM file\n"); return 2; } fclose(f);
    std::string out = v[2]; int frames = atoi(v[3]), every = c > 4 ? atoi(v[4]) : 10; std::vector<Ev> ev;
    for (int i = 5; i < c; i++) { char *a = strchr(v[i], '@'); if (!a) return 2; char *l = strchr(a, '+'); ev.push_back({std::string(v[i], a - v[i]), atoi(a + 1), l ? atoi(l + 1) : 6}); }
    auto *root = t.rootp; (void)root; const char *load = getenv("LOAD"), *save = getenv("SAVE");
    t.cpu_rst = t.ui_rst = t.sys_rst = 1; t.e_rdy = 1; t.app_pause = 1; t.core_reset_req = 1; t.eval();      // the host's reset is active until the app lets go of it
    if (load) { t.core_reset_req = 0; VerilatedRestore r; r.open(load); r.read(&clk, sizeof clk); r.read(ram.data(), ram.size()); r >> t; r.close(); }
    else {
        for (int i = 0; i < 20; i++) tick(); t.cpu_rst = t.ui_rst = t.sys_rst = 0; for (int i = 0; i < 400; i++) tick();
        char id[5] = {(char)rd(0), (char)rd(1), (char)rd(2), (char)rd(3), 0}; CHECK(!strcmp(id, "GALA"), "ID %s", id);
        wr(0xA0, 1); for (int i = 0; i < 20; i++) tick(); CHECK((rd(0xA4) & 5) == 5, "held by the app, 18 MHz clock runs (status %02x)", rd(0xA4));
        unsigned crc = ~0u; bool all = true;
        for (int i = 0; i < 43008; i++) { if (!(i & 0x1FFF)) wr(0xA3, i >> 8); t.dma_addr = 0x4000 | (i & 0x1FFF); t.dma_wdata = rom[i]; t.dma_we = t.dma_rom = 1; int was = t.dma_done_tgl; t.dma_req_tgl = !t.dma_req_tgl;
            int n = 0; do tick(); while (t.dma_done_tgl == was && ++n < 200); all &= n < 200; crc ^= rom[i]; for (int k = 0; k < 8; k++) crc = crc & 1 ? crc >> 1 ^ 0xEDB88320u : crc >> 1; }
        CHECK(all && rd32(0xAC) == ~crc && !(rd(0xA4) & 8), "ROM image in, ROMCRC %08x", rd32(0xAC));
        wr(0xA3, 0); wr(0xA0, 0); for (int i = 0; i < 20; i++) tick(); CHECK((rd(0xA4) & 7) == 5, "the host's own reset still holds it (status %02x)", rd(0xA4));
        if (!getenv("HELD")) t.core_reset_req = 0;                         // the app's release hook: mode_reset(false). HELD=1: an app that forgets it
        for (int i = 0; i < 20; i++) tick(); CHECK(getenv("HELD") || (rd(0xA4) & 7) == 4, "released (status %02x)", rd(0xA4));
    }
    au = fopen((out + "/audio.raw").c_str(), "wb"); int last = rd32(0xA8);
    while (last < frames) {
        auto on = [&](const char *k) { for (auto &e : ev) if (e.k == k && last >= e.f && last < e.f + e.n) return true; return false; };
        t.c64_keys = (uint64_t)on("coin") << 16 | (uint64_t)on("start") << 56 | (uint64_t)on("fire") << 60 | (uint64_t)on("right") << 44 | (uint64_t)on("left") << 47;
        t.c64_joy2 = on("jfire") << 4 | on("jright") << 3 | on("jleft") << 2; t.c64_halt_req = on("halt");
        wr(0xF8, on("pfire") | on("pleft") << 1 | on("pright") << 2 | on("pstart") << 3 | on("pcoin") << 5); wr(0xF9, 0); wr(0xA2, on("flat"));
        for (auto &e : ev) if (last >= e.f && !e.done) { if (e.k == "hsdump") { e.done = true; printf("hs %d ", last); for (int i = 0; i < 51; i++) printf("%s%02x", i % 6 && i < 30 || (i > 30 && i % 3) ? "" : " ", hsrd(hsat(i))); printf("\n"); fflush(stdout); }
            if (e.k == "hsput") { e.done = true; unsigned char h[51]; FILE *q = fopen(getenv("HSFILE"), "rb"); if (!q || fread(h, 1, 51, q) != 51) return 2; fclose(q); bool same = true;
                for (int i = 0; i < 51; i++) hswr(hsat(i), h[i]); for (int i = 0; i < 51; i++) same &= hsrd(hsat(i)) == h[i]; CHECK(same, "the high scores written and read back at frame %d", last); } }
        int n; do { for (int i = 0; i < 3000; i++) tick(); n = rd32(0xA8); } while (n == last); last = n;
        if (last % every == 0) { char b[32]; snprintf(b, sizeof b, "/f%05d.ppm", last); shot(out + b); }
    }
    int over = rd(0xC2) | rd(0xC3) << 8; fclose(au);
    CHECK(!over && !stray && !masked, "to frame %d: %d frames lost, %ld writes outside the buffers", last, over, stray);
    if (save) { VerilatedSave o; o.open(save); o.write(&clk, sizeof clk); o.write(ram.data(), ram.size()); o << t; o.close(); }
    return bad != 0;
}
