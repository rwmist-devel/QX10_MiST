// The firmware through the SPI, a user that changes disks and resets, and a program that reads and writes, at random.
// Each disk is full of its own number (the five high bits of each byte), and a program only writes the number of the disk that is there when its
// order begins: a block that comes with another number was for another disk, or is not in its place.
#include "Vsd_tb.h"
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <random>
#include <vector>
#include <ucontext.h>
typedef unsigned char B;
static Vsd_tb t; static std::mt19937 g; static int R(int n) { return g() % n; }
static long n = 0; static int epoch = 0; struct Reset {};
struct Part { ucontext_t c; long wake = 0; std::vector<char> stack = std::vector<char>(1 << 18); void (*f)(); } part[2]; static ucontext_t host; static int now_;
static void sleep(int k) { part[now_].wake = n + k; swapcontext(&part[now_].c, &host); }
static void w(int k) { int e = epoch; sleep(k); if (e != epoch) throw Reset(); }
static void entry() { for (;;) part[now_].f(); }
#ifndef NIMG
#define NIMG 2
#endif
static std::vector<B> img[4]; static bool valid[4], umounted; static long gen[4], told[4]; static bool talk; static long quiet = 0;
static long raw_ = 0, none = 0, range = 0, cross = 0, wr[4], rd_ = 0, swaps = 0, resets = 0, moved = 0, good = 0, bad = 0, lost = 0, stuck = 0, changed = 0;
#define SAY(...) (talk && fprintf(stderr, __VA_ARGS__))
static B tag(int d) { return (gen[d] * 7 + d * 3 + 1) % 31 << 3; }

///////////////// the images
static void fresh(int d, int k) { // k: another size
    auto &v = img[d]; B x = tag(d); auto fill = [&](size_t s) { v.assign(s, 0); for (auto &b : v) b = x | R(8); };
#if defined U765 || defined SAM
    // CPC DSK: 12 tracks of 9 sectors of 512 bytes
    int T = k ? 12 : 10; fill(256 + T * 4864); memset(&v[0], 0, 256); memcpy(&v[0], "MV - CPCEMU Disk-File\r\nDisk-Info\r\n", 34); v[48] = T; v[49] = 1; v[50] = 0; v[51] = 19;
    for (int i = 0; i < T; i++) { B *p = &v[256 + i * 4864]; memset(p, 0, 256); memcpy(p, "Track-Info\r\n", 12); p[16] = i; p[20] = 2; p[21] = 9; p[22] = 40; p[23] = 0xe5; for (int s = 0; s < 9; s++) { p[24 + s * 8] = i; p[26 + s * 8] = 0xc1 + s; p[27 + s * 8] = 2; } }
#elif defined X820
    fill(k ? 92160 : 184320);
#elif defined HX20
    fill(d ? 327680 : 32768);
#elif defined WOZ
    // WOZ 2: 6 tracks of 13 blocks
    fill(1536 + 6 * 13 * 512); memset(&v[0], 0, 1536); memcpy(&v[0], "WOZ2\xff\n\r\n", 8); auto put32 = [&](int a, unsigned x) { for (int i = 0; i < 4; i++) v[a + i] = x >> (8 * i); };
    memcpy(&v[12], "INFO", 4); put32(16, 60); v[20] = 2; v[21] = 1; v[59] = 32; memcpy(&v[80], "TMAP", 4); put32(84, 160); memset(&v[88], 255, 160); for (int i = 0; i < 6; i++) { v[88 + i * 4] = i; B *p = &v[256 + i * 8]; p[0] = 3 + i * 13; p[2] = 13; p[4] = 51200 & 255; p[5] = 51200 >> 8; } memcpy(&v[248], "TRKS", 4); put32(252, 1280 + 6 * 13 * 512);
#elif defined PC88
    // D88: 12 tracks of 8 sectors of 256 bytes
    size_t L = 0x2b0 + 12 * 8 * 272; fill(L); memset(&v[0], 0, 0x2b0); auto put32 = [&](int a, unsigned x) { for (int i = 0; i < 4; i++) v[a + i] = x >> (8 * i); }; put32(0x1c, L);
    for (int c = 0; c < 12; c++) { put32(0x20 + c * 4, 0x2b0 + c * 8 * 272); for (int q = 0; q < 8; q++) { B *p = &v[0x2b0 + (c * 8 + q) * 272]; memset(p, 0, 16); p[0] = c / 2; p[1] = c & 1; p[2] = q + 1; p[3] = 1; p[4] = 8; p[15] = 1; } }
#elif defined HDD
    fill(k ? 65536 : 40960);
#else
    fill(SIZE);
#endif
}

///////////////// firmware and user
static void sel(int v) { t.ss = !v; sleep(3); }
static int spi(int b) { int r = 0; for (int i = 7; i >= 0; i--) { t.mosi = b >> i & 1; sleep(1); r = r << 1 | t.miso; t.sck = 1; sleep(1); t.sck = 0; } sleep(2); return r; }
static void arm() {
    static long next = 20000; sleep(1 + (R(8) ? R(700) : R(30000)));
    static int first = 0; static bool calm = getenv("CALM");
    if (n > next && !(calm && first >= NIMG)) {
        next = calm ? n : n + (R(4) ? R(EVERY) : R(EVERY / 20)) + 1000; int d = calm ? first++ : R(NIMG), k = calm ? 5 : R(6); if (HX == 1 && d == 1) d = 2; gen[d]++; swaps++; valid[d] = k != 0; told[d] = n + TOLD;
        if (!k) { img[d].clear(); if (!d) umounted = true; } else fresh(d, k > 1);
        if (!R(3)) umounted = false;
        long s = img[d].size(); sel(1); spi(0x1d); for (int i = 0; i < 8; i++) spi(s >> (8 * i) & 255); sel(0); sel(1); spi(0x1c); spi(d); sel(0); SAY("  %ld MOUNT disk %d number %02x size %ld\n", n, d, tag(d), s);
    }
    sel(1); spi(0x16); int c = spi(0), d = spi(0) & 15; unsigned lba = 0; for (int i = 0; i < 4; i++) lba = lba << 8 | spi(0); sel(0);
    if (!R(6) && (c & 3)) sleep(R(40000)); // the card takes its time
    if ((c & 3) == 2) {
        sel(1); spi(0x23); spi(d); sel(0); wr[d]++; SAY("  %ld WRITE disk %d block %u\n", n, d, lba); size_t at = (size_t)lba * 512; bool is = valid[d] && at < img[d].size();
        if (!valid[d]) { none++; if (!d && !umounted) raw_++; } else if (!is) range++;
        B q[512]; sel(1); spi(0x18); for (int i = 0; i < 512; i++) q[i] = spi(0); sel(0);
        if (is) { int diff = 0, i0 = -1; for (int i = 0; i < 512 && at + i < img[d].size(); i++) { B o = img[d][at + i]; bool head = HEADER == 1 && (at + i < 256 || (at + i - 256) % 4864 < 256) || HEADER == 3 && at + i < 1536 || HEADER == 2 && (at + i < 0x2b0 || (at + i - 0x2b0) % 272 < 16); if (head ? q[i] != o : (q[i] & 0xf8) != tag(d)) { if (!diff++) i0 = i; } else if (q[i] != o) changed++; img[d][at + i] = q[i]; }
            if (diff) { cross++; SAY("  %ld disk %d block %u: %d bytes of another (at %d: %02x, its number %02x), epoch %d\n", n, d, lba, diff, i0, q[i0], tag(d), epoch); B x = tag(d); for (int i = 0; i < 512 && at + i < img[d].size(); i++) if (!HEADER) img[d][at + i] = x; } }
    } else if ((c & 3) == 1) {
        sel(1); spi(0x23); spi(d); sel(0); rd_++; sel(1); spi(0x17); for (int i = 0; i < 512; i++) { size_t a = (size_t)lba * 512 + i; spi(d < 4 && valid[d] && a < img[d].size() ? img[d][a] : R(256)); } sel(0);
    }
}

///////////////// the program
static int U = 0; static long began; static long gen0;
#define STUCK(x) (stuck++, SAY("  %ld stuck: %s, status %02x, epoch %d\n", n, x, get(0), epoch), quiet = n)
static void put(int a, int v) { t.a = a; t.din = v; t.wr = 1; w(HOLD); t.wr = 0; w(HOLD); }
#ifdef HX20
static int get(int a) { t.a = a; w(1); int v = t.dout; t.rd = 1; w(1); t.rd = 0; w(1); return v; }
#else
static int get(int a) { t.a = a; t.rd = 1; w(HOLD); int v = t.dout; t.rd = 0; w(HOLD); return v; }
#endif
static int ready_disk(int d) { return valid[d] && told[d] < began; }
static void check(bool ok, bool should) { if (ok) good++; else { bad++; if (should && gen0 == gen[U] && told[U] < began) { lost++; SAY("  %ld error without a reason: unit %d began %ld, epoch %d\n", n, U, began, epoch); } } }

#if defined IMSAI || defined WD || defined SAM || defined X820 // the WD controllers
#ifdef IMSAI
enum { REG = 4 };
#else
enum { REG = 0 };
#endif
#ifdef X820
enum { X8 = 1 };
#else
enum { X8 = 0 };
#endif
#ifdef SAM // the bit 7 is the motor
enum { ERR = 0x7c };
#else
enum { ERR = 0xfc };
#endif
#if defined SAM || defined X820 // the disk turns
enum { ABORT = 400000 };
#else
enum { ABORT = 4000 };
#endif
static int wait_idle(long most) { long c = n; for (;;) { int s = get(REG); if (!(s & 1)) return s; if (n - c > most) { STUCK("busy"); put(REG, 0xd0); w(400); return -1; } w(20); } }
static void program() {
    try {
        static int seen = 0; t.rd = t.wr = 0; if (seen != epoch) { seen = epoch; w(3000); } w(R(3000)); U = R(UNITS); t.unit = U; t.side = SIDES > 1 ? R(2) : 0;
#ifdef IMSAI
        put(3, 1 << U | t.side << 4); w(20); began = n; if (!ready_disk(U)) { w(2000); return; }
#endif
        if (wait_idle(4000000) < 0) return;
#if defined SAM || defined X820 // the head to the track 0: after a reset (SAM: one controller for each drive) and when the drive changes
        static int at[2] = {-1, -1}, lastu = -1; if (at[U] != epoch || (lastu != U && X8)) { put(REG, 0x08); w(100); if (wait_idle(40000000) < 0) return; at[U] = epoch; lastu = U; }
#endif
        int cyl = R(CYLS), sec = R(SECS); put(REG + 3, cyl); w(40); put(REG, 0x18); w(100); if (wait_idle(40000000) < 0) return;
        put(REG + 2, sec + FIRST); w(40); bool write = R(3), multi = R(3) == 0; B x = tag(U); gen0 = gen[U]; began = n; bool there = ready_disk(U);
        put(REG, (write ? 0xa0 : 0x80) | multi << 4 | X8 << 3); w(HOLD * 2); long c = n; int got = 0, diff = 0;
        for (;;) {
            int s = get(REG); if (s & 2) { c = n; if (write) put(REG + 3, x | R(8)); else { int v = get(REG + 3); diff += (v & 0xf8) != x; } got++; continue; }
            if (!(s & 1)) { bool ok = !(s & ERR) && got; if (ok && !write && diff && gen0 == gen[U]) { lost++; SAY("  %ld wrong read: %d of %d\n", n, diff, got); } check(ok || multi, there); break; }
            if (!R(ABORT)) { put(REG, 0xd0); w(500); wait_idle(4000000); break; }
            if (n - c > 60000000) { STUCK("transfer"); put(REG, 0xd0); w(500); return; } w(R(10));
        }
    } catch (Reset &) { }
}
#endif

#if defined U765 || defined HX20
static int msr() { return get(0); }
static bool command(std::vector<int> v) { for (long c = n; (msr() & 0xf0) != 0x80;) { if ((msr() & 0xd0) == 0xd0) get(1); if (n - c > 20000000) { STUCK("command"); return false; } w(5); } for (int b : v) { long c = n; while ((msr() & 0xc0) != 0x80) { if (n - c > 20000000) { STUCK("parameters"); return false; } w(5); } put(1, b); } return true; }
static std::vector<int> result() { std::vector<int> r; for (long c = n;;) { int s = msr(); if ((s & 0xe0) == 0xc0) { r.push_back(get(1)); w(60); c = n; } else if ((s & 0xf0) == 0x80 || (s & 0xd0) == 0x80) { if (r.size()) return r; w(20); if (n - c > 3000) return r; } else { w(10); if (n - c > 20000000) { STUCK("result"); return r; } } } }
static void program() {
    try {
        static int seen = 0; static bool setup = false; t.rd = t.wr = t.tc = 0; if (seen != epoch) { seen = epoch; setup = false; w(5000); } w(R(3000));
        if (!setup) { command({3, 0xdf, 3}); setup = true; for (int u = 0; u < 2; u++) { command({7, u}); w(HX ? 2000000 : 20000); for (int k = 0; k < 9; k++) { command({8}); if (result().size() < 2) break; } } }
#ifdef HX20
        if (R(3) == 0) { for (int i = R(20); i; i--) { if (!t.drq) { t.tag = tag(0) | R(8); t.din = R(200); t.a = 4; t.rd = 1; w(1); t.rd = 0; t.a = 0; } w(R(200)); } return; }
        U = R(2); int D = U + 2;
#else
        U = R(2); int D = U;
#endif
        int cyl = R(CYLS), side = SIDES > 1 ? R(2) : 0, sec = R(SECS), count = 1 + R(SECS - sec); if (!command({0x0f, U | side << 2, cyl})) return; w(200);
        for (int k = 0; k < 4000; k++) { if (!command({8})) return; auto r = result(); if (r.size() == 2 && (r[0] & 3) == U && (r[0] & 0x20)) { if (r[0] & 0xc0 || r[1] != cyl) return; break; } w(5000); }
        began = n; bool write = R(3), there = valid[D] && told[D] < n; B x = tag(D); gen0 = gen[D]; long told0 = told[D];
        if (!command({write ? 0x45 : 0x46, U | side << 2, cyl, side, sec + FIRST, NSIZE, sec + FIRST + count - 1, 30, 255})) return;
        if (gen0 != gen[D]) { x = tag(D); gen0 = gen[D]; told0 = told[D]; there = false; } // the disk changed before the order
        SAY("  %ld ORDER %s disk %d cyl %d side %d sec %d x %d number %02x\n", n, write ? "write" : "read", D, cyl, side, sec, count, x);
        long c = n; int got = 0, diff = 0;
        for (;;) { int s = msr(); if ((s & 0xe0) == 0xc0) break; if ((s & 0xa0) == 0xa0) { c = n; if (s & 0x40) { int v = get(1); diff += (v & 0xf8) != x; } else put(1, x | R(8)); got++; } else w(3); if (n - c > 60000000) { STUCK("transfer"); return; } }
        auto r = result(); bool still = gen0 == gen[D] && told0 == told[D]; bool ok = got == count * (128 << NSIZE) && r.size() == 7 && ((r[0] & 0xc0) == 0 || r[1] == 0x80);
        if (ok) { good++; if (!write && diff && still) { lost++; SAY("  %ld wrong read: %d of %d\n", n, diff, got); } } else { bad++; if (there && still && cyl < (D == U ? 10 : 40)) { lost++; SAY("  %ld error without a reason: unit %d, %d bytes, %02x %02x\n", n, U, got, r.size() ? r[0] : -1, r.size() ? r[1] : -1); } }
    } catch (Reset &) { }
}
#endif

#ifdef HDD
static void program() {
    static int seen = 0; try { t.rd = t.wr = 0; if (seen != epoch) { seen = epoch; w(60000); } w(R(4000)); U = R(2); for (long c = n; t.busy; ) { w(20); if (n - c > 20000000) { STUCK("dma"); return; } } bool write = R(3);
        put(2, write ? 2 : 1); put(3, U ? 0xf0 : 0x70); put(6, R(80)); put(7, 0); began = n; t.tag = tag(U) | R(8); get(0); w(40); long c = n; while (t.busy) { w(20); if (n - c > 20000000) { STUCK("dma"); return; } } good++;
    } catch (Reset &) { }
}
#endif

#ifdef WOZ
static void program() {
    try { t.rd = t.wr = 0; U = 0; static int track = 0; if (R(3) == 0) track = R(6) * 4; t.tag = track; w(60000); for (long c = n; !t.busy;) { w(50); if (!valid[0]) return; if (n - c > 20000000) { STUCK("track"); return; } }
        t.tc = 1; for (int i = R(5); i; i--) { w(R(2000)); if (!t.busy) return; t.a = R(6); t.side = R(2); t.din = tag(0) | R(8); t.wr = 1; w(1); t.wr = 0; } w(R(20000)); if (R(2)) t.tc = 0; good++; w(R(100000));
    } catch (Reset &) { }
}
#endif
#ifdef PC88
static void program() {
    try { t.rd = t.wr = 0; w(R(60000)); U = R(2); t.unit = U; w(3); for (long c = n; !t.busy;) { w(50); if (!valid[U] || n - c > 40000000) { if (valid[U] && told[U] < c) STUCK("load"); return; } }
        for (int i = 1 + R(4); i; i--) { t.a = R(6); t.side = R(2); t.din = R(256); t.wr = 1; w(1); t.wr = 0; w(R(3000)); } began = n; if (!t.busy) return; t.rd = 1; w(1); t.rd = 0; good++; w(R(100000));
    } catch (Reset &) { }
}
#endif

int main(int argc, char **argv) {
    talk = getenv("TALK"); g.seed(atoi(argv[1])); long M = atol(argv[2]) * 1000000L;
    void (*f[2])() = {arm, program}; for (int i = 0; i < 2; i++) { Part &p = part[i]; p.f = f[i]; getcontext(&p.c); p.c.uc_stack.ss_sp = p.stack.data(); p.c.uc_stack.ss_size = p.stack.size(); p.c.uc_link = 0; makecontext(&p.c, entry, 0); }
    t.ss = 1; t.fast = !getenv("SLOW"); long reset_to = 200;
    for (n = 0; n < M; n++) {
        if (n > reset_to && !getenv("CALM") && !R(RESETS)) { reset_to = n + 2000 + R(3000); epoch++; resets++; }
        t.reset = n < reset_to; t.ce = n % CE == 0;
        for (now_ = 0; now_ < 2; now_++) if (part[now_].wake <= n && (now_ == 0 || !t.reset)) swapcontext(&host, &part[now_].c);
        t.clk = 0; t.eval(); t.clk = 1; t.eval();
        static int prq = 0, pwr = 0; static unsigned plba; static bool pack = false; int rq = t.rq_rd | t.rq_wr;
        if (prq && !pack && !t.ack && (rq != prq || t.rq_lba != plba || (t.rq_wr & ~pwr))) moved++;
        prq = rq; pwr = t.rq_wr; plba = t.rq_lba; pack = t.ack;
    }
    printf("seed %s: %ld disk changes, %ld resets, %ld reads, %ld writes, orders %ld good %ld with an error\n    TO THE CARD %ld, without a file %ld, out of it %ld, OF ANOTHER DISK %ld, errors without a reason %ld, moved %ld, stuck %ld\n",
        argv[1], swaps, resets, rd_, wr[0] + wr[1] + wr[2] + wr[3], good, bad, raw_, none, range, cross, lost, moved, stuck);
    return raw_ || none || range || cross || lost || stuck;
}
