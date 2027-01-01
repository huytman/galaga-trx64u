// Runs the Galaga machine alone (converted from VHDL by ghdl synth): ROM download, frames to PPM, audio to raw s16.
//   Vgalaga ROM OUTDIR FRAMES [SAVE_EVERY] [coin@F start@F fire@F left@F right@F ...]   (an input is held 6 frames from F)
// The model runs at about 1 to 2 frames a second, so long runs are cut with checkpoints: SAVE=FILE writes the machine's state at the
// end, LOAD=FILE starts from one (frame numbers go on), and different scenarios from one checkpoint can run side by side.
#include "Vgalaga.h"
#include "verilated.h"
#include "verilated_save.h"
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>
struct Ev { std::string k; int f; };
int main(int c, char **v) {
    if (c < 4) return 2;
    FILE *f = fopen(v[1], "rb"); std::vector<unsigned char> rom(43008);
    if (!f || fread(rom.data(), 1, rom.size(), f) != rom.size()) { fprintf(stderr, "bad ROM file\n"); return 2; }
    fclose(f);
    std::string out = v[2]; int frames = atoi(v[3]), every = c > 4 ? atoi(v[4]) : 1; std::vector<Ev> ev;
    for (int i = 5; i < c; i++) { char *a = strchr(v[i], '@'); if (!a) return 2; ev.push_back({std::string(v[i], a - v[i]), atoi(a + 1)}); }
    Vgalaga t; t.clock_18 = 0; t.reset = 1; t.eval();      // the first eval only sets the start values: without it the first clock edge is lost
    t.dip_switch_a = (unsigned char)~0x08; t.dip_switch_b = (unsigned char)~0x68;      // the MRA's defaults, inverted as the wrapper does
    auto tick = [&] { t.clock_18 = 1; t.eval(); t.clock_18 = 0; t.eval(); };
    const char *load = getenv("LOAD"), *save = getenv("SAVE");
    int n = 0, pv = 1, ph = 1; long clk = 0;
    if (load) { VerilatedRestore r; r.open(load); int64_t x[4]; r.read(x, sizeof x); n = x[0]; pv = x[1]; ph = x[2]; clk = x[3]; r >> t; r.close(); }
    else { for (int i = 0; i < 43008; i++) { t.dn_addr = i; t.dn_data = rom[i]; t.dn_wr = 1; tick(); }
    t.dn_wr = 0; for (int i = 0; i < 100; i++) tick(); t.reset = 0; }
    FILE *au = fopen((out + "/audio.raw").c_str(), "wb"); FILE *hash = fopen((out + "/hashes.txt").c_str(), "w");
    std::vector<unsigned char> px; int w = 0, lw = 0, h = 0, amin = 65535, amax = 0;
    while (n < frames) {
        t.coin1 = t.start1 = t.fire1 = t.left1 = t.right1 = 0;
        for (auto &e : ev) if (n >= e.f && n < e.f + 6) {
            if (e.k == "coin") t.coin1 = 1; else if (e.k == "start") t.start1 = 1; else if (e.k == "fire") t.fire1 = 1;
            else if (e.k == "left") t.left1 = 1; else if (e.k == "right") t.right1 = 1; }
        bool ce = t.video_ce; int bh = t.blank_h, bv = t.blank_v, r = t.video_r, g = t.video_g, b = t.video_b;
        tick();
        if (clk++ % 384 == 0) { short s = (short)(t.audio - 32768); fwrite(&s, 2, 1, au); if (t.audio < amin) amin = t.audio; if (t.audio > amax) amax = t.audio; }
        if (!ce) continue;
        if (!bh && !bv) { px.push_back(r * 255 / 7); px.push_back(g * 255 / 7); px.push_back(b * 255 / 3); w++; }
        if (bh && !ph && w) { lw = w; w = 0; h++; }
        if (bv && !pv) {
            unsigned long long x = 1469598103934665603ULL; for (auto q : px) x = (x ^ q) * 1099511628211ULL;
            fprintf(hash, "%d %dx%d %016llx\n", n, lw, h, x);
            if (n % every == 0 && lw && px.size() == (size_t)lw * h * 3) {
                char nm[32]; snprintf(nm, 32, "/f%05d.ppm", n); FILE *o = fopen((out + nm).c_str(), "wb");
                fprintf(o, "P6\n%d %d\n255\n", lw, h); fwrite(px.data(), 1, px.size(), o); fclose(o); }
            px.clear(); h = 0; w = 0; n++;
        }
        ph = bh; pv = bv;
    }
    if (save) { VerilatedSave o; o.open(save); int64_t x[4] = {n, pv, ph, clk}; o.write(x, sizeof x); o << t; o.close(); }
    printf("%d frames, last %ld clocks, audio %d..%d\n", n, clk, amin, amax); fclose(au); fclose(hash);
}
