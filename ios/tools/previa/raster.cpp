// A small graphics card in software: it draws triangles with the functions of Shaders.metal, as the phone does, but one after the other.
#include "raster.h"
#include <atomic>
#include <condition_variable>
#include <cstring>
#include <functional>
#include <mutex>
#include <thread>
#include <vector>
#include <zlib.h>
#include "metal.hpp"
#undef vertex
#undef fragment
#undef constant
#undef device
#undef thread
#include "functions.h"
static inline int min(int a, int b) { return a < b ? a : b; }
static inline int max(int a, int b) { return a > b ? a : b; }

thread_local Square square;
float softBias = 0;
void soft_level_bias(float b) { softBias = b; }

// MARK: Threads

extern "C" char *getenv(const char *);   // PREVIA_MAOS=3 leaves the other cores to other takes: many small draws gain little from many hands

struct Crew {
    std::vector<std::thread> hands; std::mutex lock; std::condition_variable wake, done;
    const std::function<void(int)> *job = nullptr; std::atomic<int> next{0}; int total = 0, busy = 0; long round = 0;
    Crew() { const char *few = getenv("PREVIA_MAOS"); int n = few ? few[0] - 48 : (int)std::thread::hardware_concurrency(); for (int i = 1; i < n; i++) hands.emplace_back([this] { live(); }); for (auto &h : hands) h.detach(); }
    void live() { long seen = 0;
        for (;;) { const std::function<void(int)> *mine; { std::unique_lock<std::mutex> l(lock); wake.wait(l, [&] { return round != seen; }); seen = round; mine = job; if (!mine) continue; busy++; }
            for (int i; (i = next++) < total;) (*mine)(i);
            { std::lock_guard<std::mutex> l(lock); busy--; } done.notify_one(); } }
    void each(int n, const std::function<void(int)> &f) {
        if (n <= 1) { for (int i = 0; i < n; i++) f(i); return; }
        { std::lock_guard<std::mutex> l(lock); job = &f; next = 0; total = n; round++; } wake.notify_all();
        for (int i; (i = next++) < n;) f(i);
        std::unique_lock<std::mutex> l(lock); done.wait(l, [&] { return busy == 0; }); job = nullptr;
    }
};
static Crew &crew() { static Crew *c = new Crew; return *c; }

// MARK: Textures

enum Format { rgba16Float = 1, depth32Float, bgra8, rgba8, rgba8s, r16Float, r8, rg8, rg16Float, r32Float, bgra8s, rgba32Float };
static int bytesOf(int f) { switch (f) { case rgba16Float: return 8; case depth32Float: case r32Float: case bgra8: case rgba8: case rgba8s: case bgra8s: case rg16Float: return 4; case r16Float: case rg8: return 2; case r8: return 1; default: return 16; } }
static const float *fromScreen() { static float table[256]; static bool ready = [] { for (int i = 0; i < 256; i++) { float c = i / 255.f; table[i] = c <= 0.04045f ? c / 12.92f : __builtin_powf((c + 0.055f) / 1.055f, 2.4f); } return true; }(); (void)ready; return table; }
static float toScreen(float c) { return c <= 0.0031308f ? c * 12.92f : 1.055f * __builtin_powf(c, 1 / 2.4f) - 0.055f; }

SoftTexture *soft_texture(int format, int w, int h, int layers, int levels) {
    SoftTexture *t = new SoftTexture{ format, w, h, layers, levels, bytesOf(format), nullptr, {}, 0 };
    for (int l = 0; l < levels; l++) { t->levelStart[l] = t->layerSize; t->layerSize += (size_t)(w >> l > 0 ? w >> l : 1) * (h >> l > 0 ? h >> l : 1) * t->bytes; }
    t->data = (unsigned char *)calloc(layers, t->layerSize);
    return t;
}
void soft_texture_free(SoftTexture *t) { free(t->data); delete t; }
static inline int side(int n, int l) { n >>= l; return n > 0 ? n : 1; }
static inline unsigned char *place(const SoftTexture *t, int x, int y, int layer, int l) { return t->data + layer * t->layerSize + t->levelStart[l] + ((size_t)y * side(t->width, l) + x) * t->bytes; }
void soft_texture_fill(SoftTexture *t, int x, int y, int w, int h, int l, int layer, const void *bytes, int row) { for (int j = 0; j < h; j++) memcpy(place(t, x, y + j, layer, l), (const char *)bytes + (size_t)j * row, (size_t)w * t->bytes); }

static inline float4 load(const SoftTexture *t, const unsigned char *p) {
    float4 o = { 0, 0, 0, 1 }; const float *s; const _Float16 *h = (const _Float16 *)p;
    switch (t->format) {
        case rgba8: return (float4){ (float)p[0], (float)p[1], (float)p[2], (float)p[3] } * (1 / 255.f);
        case rgba8s: s = fromScreen(); return (float4){ s[p[0]], s[p[1]], s[p[2]], p[3] / 255.f };
        case bgra8: return (float4){ (float)p[2], (float)p[1], (float)p[0], (float)p[3] } * (1 / 255.f);
        case bgra8s: s = fromScreen(); return (float4){ s[p[2]], s[p[1]], s[p[0]], p[3] / 255.f };
        case rgba16Float: return (float4){ (float)h[0], (float)h[1], (float)h[2], (float)h[3] };
        case rg16Float: o.x = h[0]; o.y = h[1]; return o;
        case r16Float: o.x = h[0]; return o;
        case r8: o.x = p[0] / 255.f; return o;
        case rg8: o.x = p[0] / 255.f; o.y = p[1] / 255.f; return o;
        case depth32Float: case r32Float: memcpy(&o, p, 4); return o;
        default: memcpy(&o, p, 16); return o;
    }
}
static inline unsigned char byte(float v) { return (unsigned char)(v <= 0 ? 0 : v >= 1 ? 255 : v * 255 + 0.5f); }
static inline void store(const SoftTexture *t, unsigned char *p, float4 c) {
    _Float16 *h = (_Float16 *)p;
    switch (t->format) {
        case rgba8: for (int i = 0; i < 4; i++) p[i] = byte(c[i]); break;
        case rgba8s: for (int i = 0; i < 3; i++) p[i] = byte(toScreen(c[i])); p[3] = byte(c.w); break;
        case bgra8: p[0] = byte(c.z); p[1] = byte(c.y); p[2] = byte(c.x); p[3] = byte(c.w); break;
        case rgba16Float: for (int i = 0; i < 4; i++) h[i] = (_Float16)c[i]; break;
        case rg16Float: h[0] = (_Float16)c.x; h[1] = (_Float16)c.y; break;
        case r16Float: h[0] = (_Float16)c.x; break;
        case r8: p[0] = byte(c.x); break;
        case rg8: p[0] = byte(c.x); p[1] = byte(c.y); break;
        case depth32Float: case r32Float: memcpy(p, &c, 4); break;
        default: memcpy(p, &c, 16);
    }
}
float4 textureTexel(const SoftTexture *t, int x, int y, uint layer, int l) { return load(t, place(t, min(max(x, 0), side(t->width, l) - 1), min(max(y, 0), side(t->height, l) - 1), layer, l)); }
void soft_texture_mipmaps(SoftTexture *t) {
    for (int layer = 0; layer < t->layers; layer++) for (int l = 1; l < t->levels; l++) {
        int w = side(t->width, l), h = side(t->height, l), pw = side(t->width, l - 1), ph = side(t->height, l - 1);
        crew().each(h, [&](int y) { for (int x = 0; x < w; x++) {
            int x0 = x * 2 < pw ? x * 2 : pw - 1, x1 = x * 2 + 1 < pw ? x * 2 + 1 : pw - 1, y0 = y * 2 < ph ? y * 2 : ph - 1, y1 = y * 2 + 1 < ph ? y * 2 + 1 : ph - 1;
            store(t, place(t, x, y, layer, l), (load(t, place(t, x0, y0, layer, l - 1)) + load(t, place(t, x1, y0, layer, l - 1)) + load(t, place(t, x0, y1, layer, l - 1)) + load(t, place(t, x1, y1, layer, l - 1))) * 0.25f);
        } });
    }
}
static inline int wrap(int i, int n, bool clamps) { if (clamps) return i < 0 ? 0 : i >= n ? n - 1 : i; if ((n & (n - 1)) == 0) return i & (n - 1); i %= n; return i < 0 ? i + n : i; }
static inline float4 blendTexels(const SoftTexture *t, const sampler &s, float2 uv, uint layer, int l) {
    int w = side(t->width, l), h = side(t->height, l);
    if (!(uv.x == uv.x) || !(uv.y == uv.y) || m::abs(uv.x) > 1e7f || m::abs(uv.y) > 1e7f) return float4(0.f);
    if (!s.clampS) uv.x -= m::floor((float)uv.x); if (!s.clampT) uv.y -= m::floor((float)uv.y);
    if (!s.smooth) return load(t, place(t, wrap((int)m::floor((float)uv.x * w), w, s.clampS), wrap((int)m::floor((float)uv.y * h), h, s.clampT), layer, l));
    float x = clamp((float)uv.x * w - 0.5f, -1e6f, 1e6f), y = clamp((float)uv.y * h - 0.5f, -1e6f, 1e6f), fx = m::floor(x), fy = m::floor(y);
    int x0 = wrap((int)fx, w, s.clampS), x1 = wrap((int)fx + 1, w, s.clampS), y0 = wrap((int)fy, h, s.clampT), y1 = wrap((int)fy + 1, h, s.clampT);
    fx = x - fx; fy = y - fy;
    float4 a = load(t, place(t, x0, y0, layer, l)), b = load(t, place(t, x1, y0, layer, l)), c = load(t, place(t, x0, y1, layer, l)), d = load(t, place(t, x1, y1, layer, l));
    return (a + (b - a) * fx) * (1 - fy) + (c + (d - c) * fx) * fy;
}
float4 texturePick(const SoftTexture *t, const sampler &s, float2 uv, uint layer, float lod, float2 along, int taps) {
    if (!t) return float4(0.f);
    lod = s.mips ? clamp(lod, 0.f, (float)(t->levels - 1)) : 0;
    int l = (int)lod, up = l + 1 < t->levels ? l + 1 : l; float part = lod - l;
    float4 sum = float4(0.f);
    for (int i = 0; i < taps; i++) {
        float2 at = uv + along * ((i + 0.5f) / taps - 0.5f);
        float4 c = blendTexels(t, s, at, layer, l);
        if (part > 0.01f) c += (blendTexels(t, s, at, layer, up) - c) * part;
        sum += c;
    }
    return sum * (1.f / taps);
}
float depthCompare(const SoftTexture *t, float2 uv, uint layer, float z) {
    if (!t) return 1;
    int w = t->width, h = t->height; float x = clamp((float)uv.x * w - 0.5f, -1.f, (float)w), y = clamp((float)uv.y * h - 0.5f, -1.f, (float)h), fx = m::floor(x), fy = m::floor(y);
    auto lit = [&](int i, int j) { float d; memcpy(&d, place(t, wrap(i, w, true), wrap(j, h, true), layer, 0), 4); return z <= d ? 1.f : 0.f; };
    int i = (int)fx, j = (int)fy; fx = x - fx; fy = y - fy;
    return (lit(i, j) * (1 - fx) + lit(i + 1, j) * fx) * (1 - fy) + (lit(i, j + 1) * (1 - fx) + lit(i + 1, j + 1) * fx) * fy;
}
void soft_clear(SoftTexture *t, int layer, float r, float g, float b, float a) { float4 c = { r, g, b, a }; crew().each(t->height, [&](int y) { for (int x = 0; x < t->width; x++) store(t, place(t, x, y, layer, 0), c); }); }
void soft_copy(const SoftTexture *from, SoftTexture *to) { crew().each(to->height, [&](int y) { for (int x = 0; x < to->width; x++) store(to, place(to, x, y, 0, 0), load(from, place(from, x, y, 0, 0))); }); }

// MARK: Triangles

int soft_function(const char *name) { for (int i = 0; i < functionCount; i++) if (!strcmp(functions[i].name, name)) return i; return -1; }

// PREVIA_DEFEITOS=1 tells which functions put a value into the picture that is no number: one such pixel can blacken all of it.
static const bool accuses = getenv("PREVIA_DEFEITOS") != nullptr;
extern "C" int dprintf(int, const char *, ...);
static void accuse(const SoftDraw &d, int x, int y, float z, float4 c, const float *in, int words) {
    static std::mutex lock; static std::vector<int> times(functionCount * functionCount, 0); std::lock_guard<std::mutex> l(lock);
    int &n = times[(size_t)d.vertexFunction * functionCount + d.fragmentFunction];
    if (n++ < 12) dprintf(2, "defeito: %s + %s em %d,%d de %dx%d, fundura %g: %g %g %g\n", functions[d.vertexFunction].name, functions[d.fragmentFunction].name, x, y, d.color->width, d.color->height, z, (float)c.x, (float)c.y, (float)c.z);
    // PREVIA_DEFEITOS=2 adds what the vertices handed to that pixel.
    if (n <= 12 && getenv("PREVIA_DEFEITOS")[0] == '2') { for (int i = 0; i < words; i++) dprintf(2, "%d:%g ", i, in[i]); dprintf(2, "\n"); }
}

struct Corner { float x, y, z, w; };
struct Triangle { int v[3]; };
static inline float factor(int kind, float alpha) { return kind == 0 ? 1 : kind == 1 ? 0 : kind == 2 ? alpha : 1 - alpha; }
static inline bool passes(int compare, float z, float was) { switch (compare) { case 0: return z < was; case 1: return z <= was; case 2: return z > was; case 3: return z >= was; case 5: return z == was; default: return true; } }
enum { tile = 64, words = mostWords };

// The drawing whose depth stands at each point, for the count of what is drawn in vain.
static std::vector<int> owners; static int ownersWide = 0, drawing = -1;
void soft_watch(int w, int h) { owners.assign((size_t)w * h, -1); ownersWide = w; drawing = -1; }
void soft_shown(int *points, int draws) { for (int o : owners) if (o >= 0 && o < draws) points[o]++; }

static void drawBatch(const SoftDraw &d, const Function &vf, const Function *ff, const std::vector<float> &points, int stride, const std::vector<Triangle> &triangles) {
    const SoftTexture *size = d.color ? d.color : d.depth; const int width = size->width, height = size->height;
    const int across = (width + tile - 1) / tile, down = (height + tile - 1) / tile;
    static std::vector<std::vector<int>> bins; if ((int)bins.size() < across * down) bins.resize(across * down);
    for (int i = 0; i < across * down; i++) bins[i].clear();
    const int n = (int)(points.size() / stride); std::vector<Corner> on(n);
    crew().each((n + 4095) / 4096, [&](int part) { for (int i = part * 4096; i < n && i < (part + 1) * 4096; i++) { const float *p = &points[(size_t)i * stride]; float r = 1 / p[3]; on[i] = { (p[0] * r * 0.5f + 0.5f) * width, (0.5f - p[1] * r * 0.5f) * height, p[2] * r, r }; } });
    for (int i = 0; i < (int)triangles.size(); i++) {
        const Corner &a = on[triangles[i].v[0]], &b = on[triangles[i].v[1]], &c = on[triangles[i].v[2]];
        double area = ((double)b.x - a.x) * ((double)c.y - a.y) - ((double)b.y - a.y) * ((double)c.x - a.x);
        if (area == 0 || area != area) continue;
        if (d.cull) { bool front = (area > 0) == (d.clockwise != 0); if ((d.cull == 1) == front) continue; }
        float x0 = min(a.x, min(b.x, c.x)), x1 = max(a.x, max(b.x, c.x)), y0 = min(a.y, min(b.y, c.y)), y1 = max(a.y, max(b.y, c.y));
        if (x1 < 0 || y1 < 0 || x0 >= width || y0 >= height) continue;
        // Small ones may fall between the centres of the pixels.
        if (m::floor(x0 + 0.5f) == m::floor(x1 + 0.5f) || m::floor(y0 + 0.5f) == m::floor(y1 + 0.5f)) continue;
        int tx0 = (int)max(x0, 0.f) / tile, tx1 = (int)min(x1, width - 1.f) / tile, ty0 = (int)max(y0, 0.f) / tile, ty1 = (int)min(y1, height - 1.f) / tile;
        for (int y = ty0; y <= ty1; y++) for (int x = tx0; x <= tx1; x++) bins[y * across + x].push_back(i);
    }
    crew().each(across * down, [&](int t) {
        const int left = t % across * tile, top = t / across * tile, right = min(left + tile, width), bottom = min(top + tile, height);
        for (int index : bins[t]) {
            const int *v = triangles[index].v; const Corner *k[3] = { &on[v[0]], &on[v[1]], &on[v[2]] };
            const float *p[3] = { &points[(size_t)v[0] * stride], &points[(size_t)v[1] * stride], &points[(size_t)v[2] * stride] };
            double area = ((double)k[1]->x - k[0]->x) * ((double)k[2]->y - k[0]->y) - ((double)k[1]->y - k[0]->y) * ((double)k[2]->x - k[0]->x);
            const bool front = (area > 0) == (d.clockwise != 0); const double inverse = 1 / area;
            // Weight of each corner at a pixel: a plane over the screen.
            double wx[3], wy[3], w0[3]; bool owns[3];
            for (int i = 0; i < 3; i++) { const Corner &b = *k[(i + 1) % 3], &c = *k[(i + 2) % 3]; double ex = (double)c.x - b.x, ey = (double)c.y - b.y;
                wx[i] = -ey * inverse; wy[i] = ex * inverse; w0[i] = (ey * b.x - ex * b.y) * inverse;
                owns[i] = area > 0 ? (ey < 0 || (ey == 0 && ex > 0)) : (ey > 0 || (ey == 0 && ex < 0)); }
            float bias = 0;
            if (d.biasConstant != 0 || d.biasSlope != 0) {
                float zx = (float)(wx[0] * k[0]->z + wx[1] * k[1]->z + wx[2] * k[2]->z), zy = (float)(wy[0] * k[0]->z + wy[1] * k[1]->z + wy[2] * k[2]->z);
                bias = d.biasConstant * 5.96e-8f + d.biasSlope * max(m::abs(zx), m::abs(zy));
                if (d.biasClamp > 0) bias = min(bias, d.biasClamp); else if (d.biasClamp < 0) bias = max(bias, d.biasClamp);
            }
            int x0 = max(left, (int)m::floor(max(min(k[0]->x, min(k[1]->x, k[2]->x)) - 0.5f, -1.f))), x1 = min(right - 1, (int)min(max(k[0]->x, max(k[1]->x, k[2]->x)) + 0.5f, 1e6f));
            int y0 = max(top, (int)m::floor(max(min(k[0]->y, min(k[1]->y, k[2]->y)) - 0.5f, -1.f))), y1 = min(bottom - 1, (int)min(max(k[0]->y, max(k[1]->y, k[2]->y)) + 0.5f, 1e6f));
            x0 = max(x0, 0) & ~1; y0 = max(y0, 0) & ~1;
            for (int y = y0; y <= y1; y += 2) for (int x = x0; x <= x1; x += 2) {
                int covered = 0; double b[4][3]; float z[4];
                for (int lane = 0; lane < 4; lane++) {
                    int px = x + (lane & 1), py = y + (lane >> 1); bool in = px < right && py < bottom && px >= left && py >= top;
                    for (int i = 0; i < 3; i++) { double e = wx[i] * (px + 0.5) + wy[i] * (py + 0.5) + w0[i]; b[lane][i] = e; if (e < 0 || (e == 0 && !owns[i])) in = false; }
                    z[lane] = (float)(b[lane][0] * k[0]->z + b[lane][1] * k[1]->z + b[lane][2] * k[2]->z) + bias;
                    if (!in) continue;
                    if (d.depth) { float was; memcpy(&was, place(d.depth, px, py, d.depthSlice, 0), 4); if (!passes(d.compare, z[lane], was)) continue; }
                    covered |= 1 << lane;
                }
                if (!covered) continue;
                float4 out[4]; alignas(16) float in[4][words];
                if (ff) {
                    for (int lane = 0; lane < 4; lane++) {
                        double r0 = b[lane][0] * k[0]->w, r1 = b[lane][1] * k[1]->w, r2 = b[lane][2] * k[2]->w, r = 1 / (r0 + r1 + r2);
                        float f0 = (float)(r0 * r), f1 = (float)(r1 * r), f2 = (float)(r2 * r);
                        for (int i = 4; i < stride; i++) in[lane][i] = p[0][i] * f0 + p[1][i] * f1 + p[2][i] * f2;
                        for (int i = 0; i < vf.flatCount; i++) in[lane][vf.flat[i]] = p[0][vf.flat[i]];
                        in[lane][0] = x + (lane & 1) + 0.5f; in[lane][1] = y + (lane >> 1) + 0.5f; in[lane][2] = z[lane]; in[lane][3] = (float)(r0 + r1 + r2);
                    }
                    if (ff->derives) for (int lane = 0; lane < 4; lane++) { square.lane = lane; square.mode = 1; square.at = 0; square.count[lane] = 0; ff->shade(d, in[lane], front, &out[lane]); }
                    if (ff->derives > 1) {
                        memcpy(square.before, square.notes, sizeof square.notes); memcpy(square.had, square.count, sizeof square.count);
                        for (int lane = 0; lane < 4; lane++) { square.lane = lane; square.mode = 3; square.at = 0; ff->shade(d, in[lane], front, &out[lane]); }
                    }
                    for (int lane = 0; lane < 4; lane++) if (covered >> lane & 1) {
                        square.lane = lane; square.mode = ff->derives ? 2 : 0; square.at = 0; square.discarded = false;
                        ff->shade(d, in[lane], front, &out[lane]);
                        if (square.discarded || (d.cutsByAlpha && out[lane].w < 0.5f)) covered &= ~(1 << lane);
                    }
                    square.mode = 0;
                }
                for (int lane = 0; lane < 4; lane++) if (covered >> lane & 1) {
                    int px = x + (lane & 1), py = y + (lane >> 1);
                    if (d.depth && d.writesDepth) { memcpy(place(d.depth, px, py, d.depthSlice, 0), &z[lane], 4); if (ownersWide) owners[(size_t)py * ownersWide + px] = drawing; }
                    if (!d.color || !ff) continue;
                    unsigned char *at = place(d.color, px, py, 0, 0); float4 c = out[lane];
                    if (d.blends) { float4 was = load(d.color, at); float a = c.w, s = factor(d.source, a), t = factor(d.target, a), sa = factor(d.sourceAlpha, a), ta = factor(d.targetAlpha, a);
                        c = (float4){ c.x * s + was.x * t, c.y * s + was.y * t, c.z * s + was.z * t, c.w * sa + was.w * ta }; }
                    if (accuses && !(m::abs((float)c.x) < 1e30f && m::abs((float)c.y) < 1e30f && m::abs((float)c.z) < 1e30f)) accuse(d, px, py, z[lane], c, in[lane], vf.words);
                    store(d.color, at, c);
                }
            }
        }
    });
}

void soft_draw(const SoftDraw *draw) {
    const SoftDraw &d = *draw; drawing++; if (d.vertexFunction < 0 || d.count < 3 || d.instances < 1) return;
    const Function &vf = functions[d.vertexFunction]; const Function *ff = d.fragmentFunction >= 0 ? &functions[d.fragmentFunction] : nullptr;
    setConstants(d.constants);
    auto index = [&](int i) { return !d.indices ? d.start + i : d.wideIndices ? (int)((const uint32_t *)d.indices)[i] : (int)((const uint16_t *)d.indices)[i]; };
    int low = INT32_MAX, high = -1; for (int i = 0; i < d.count; i++) { int v = index(i); low = v < low ? v : low; high = v > high ? v : high; }
    const int each = high - low + 1, stride = vf.words; const int batch = max(1, 200000 / (d.count / 3 + 1));
    static std::vector<float> points; static std::vector<Triangle> triangles;
    for (int first = 0; first < d.instances; first += batch) {
        const int now = min(batch, d.instances - first); const size_t corners = (size_t)each * now;
        points.resize(corners * stride); triangles.clear();
        crew().each((int)((corners + 1023) / 1024), [&](int part) { alignas(16) float out[words];
            for (size_t i = (size_t)part * 1024; i < corners && i < (size_t)(part + 1) * 1024; i++) { vf.place(d, (uint)(low + i % each + (d.indices ? d.baseVertex : 0)), (uint)(first + i / each + d.baseInstance), out); memcpy(&points[i * stride], out, stride * 4); } });
        auto inside = [&](int v) { const float *p = &points[(size_t)v * stride]; return p[2] >= 0 && p[2] <= p[3] && p[3] > 1e-6f; };
        for (int k = 0; k < now; k++) for (int i = 0; i + 2 < d.count; i += 3) {
            int v[3]; for (int j = 0; j < 3; j++) v[j] = index(i + j) - low + k * each;
            const float *p[3] = { &points[(size_t)v[0] * stride], &points[(size_t)v[1] * stride], &points[(size_t)v[2] * stride] };
            if (!(p[0][3] == p[0][3])) continue;
            bool out = false; for (int axis = 0; axis < 2 && !out; axis++) out = (p[0][axis] > p[0][3] && p[1][axis] > p[1][3] && p[2][axis] > p[2][3]) || (p[0][axis] < -p[0][3] && p[1][axis] < -p[1][3] && p[2][axis] < -p[2][3]);
            if (out) continue;
            bool a = inside(v[0]), b = inside(v[1]), c = inside(v[2]);
            if (a && b && c) { triangles.push_back({ { v[0], v[1], v[2] } }); continue; }
            // Cut by what is behind the eye, nearer than the near plane or beyond the far one.
            std::vector<std::vector<float>> shape; for (auto q : p) shape.emplace_back(q, q + stride);
            for (int plane = 0; plane < 3 && shape.size() > 2; plane++) {
                auto far = [&](const std::vector<float> &q) { return plane == 0 ? q[3] - 1e-5f : plane == 1 ? q[2] : q[3] - q[2]; };
                std::vector<std::vector<float>> kept;
                for (size_t i = 0; i < shape.size(); i++) { auto &q = shape[i], &r = shape[(i + 1) % shape.size()]; float dq = far(q), dr = far(r);
                    if (dq >= 0) kept.push_back(q);
                    if ((dq >= 0) != (dr >= 0)) { float t = dq / (dq - dr); std::vector<float> mid(stride); for (int w = 0; w < stride; w++) mid[w] = q[w] + (r[w] - q[w]) * t; for (int f = 0; f < vf.flatCount; f++) mid[vf.flat[f]] = p[0][vf.flat[f]]; kept.push_back(mid); } }
                shape = kept;
            }
            if (shape.size() < 3) continue;
            int start = (int)(points.size() / stride); for (auto &q : shape) points.insert(points.end(), q.begin(), q.end());
            for (int j = 1; j + 1 < (int)shape.size(); j++) triangles.push_back({ { start, start + j, start + j + 1 } });
        }
        if (!triangles.empty()) drawBatch(d, vf, ff, points, stride, triangles);
    }
}

// MARK: What the system gives on the phone

long soft_inflate(const void *bytes, size_t length, void *out, size_t room) {
    z_stream z = {}; if (inflateInit2(&z, -15) != Z_OK) return -1;
    z.next_in = (Bytef *)bytes; z.avail_in = (uInt)length; z.next_out = (Bytef *)out; z.avail_out = (uInt)room;
    int r = inflate(&z, Z_FINISH); long n = (long)z.total_out; inflateEnd(&z); return r == Z_STREAM_END ? n : r == Z_BUF_ERROR || r == Z_OK ? -2 : -1;
}
void soft_sha256(const void *bytes, size_t length, unsigned char *out) {
    static const uint32_t k[64] = { 0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2 };
    uint32_t h[8] = { 0x6a09e667,0xbb67ae85,0x3c6ef372,0xa54ff53a,0x510e527f,0x9b05688c,0x1f83d9ab,0x5be0cd19 };
    std::vector<unsigned char> m((const unsigned char *)bytes, (const unsigned char *)bytes + length); m.push_back(0x80); while (m.size() % 64 != 56) m.push_back(0);
    for (int i = 7; i >= 0; i--) m.push_back((unsigned char)((uint64_t)length * 8 >> (i * 8)));
    auto r = [](uint32_t x, int n) { return x >> n | x << (32 - n); };
    for (size_t o = 0; o < m.size(); o += 64) { uint32_t w[64]; for (int i = 0; i < 16; i++) w[i] = (uint32_t)m[o + i * 4] << 24 | m[o + i * 4 + 1] << 16 | m[o + i * 4 + 2] << 8 | m[o + i * 4 + 3];
        for (int i = 16; i < 64; i++) w[i] = w[i - 16] + (r(w[i - 15], 7) ^ r(w[i - 15], 18) ^ w[i - 15] >> 3) + w[i - 7] + (r(w[i - 2], 17) ^ r(w[i - 2], 19) ^ w[i - 2] >> 10);
        uint32_t a = h[0], b = h[1], c = h[2], d = h[3], e = h[4], f = h[5], g = h[6], q = h[7];
        for (int i = 0; i < 64; i++) { uint32_t t = q + (r(e, 6) ^ r(e, 11) ^ r(e, 25)) + ((e & f) ^ (~e & g)) + k[i] + w[i], u = (r(a, 2) ^ r(a, 13) ^ r(a, 22)) + ((a & b) ^ (a & c) ^ (b & c)); q = g; g = f; f = e; e = d + t; d = c; c = b; b = a; a = t + u; }
        h[0] += a; h[1] += b; h[2] += c; h[3] += d; h[4] += e; h[5] += f; h[6] += g; h[7] += q; }
    for (int i = 0; i < 32; i++) out[i] = (unsigned char)(h[i / 4] >> (24 - i % 4 * 8));
}
