#include "CBlocks.h"
#include <math.h>
#include <string.h>

typedef float f16 __attribute__((ext_vector_type(16)));
typedef float f8 __attribute__((ext_vector_type(8)));
typedef float f4 __attribute__((ext_vector_type(4)));
typedef uint32_t u16 __attribute__((ext_vector_type(16)));
typedef struct { float r, g, b; } rgb;

static inline float sum(f16 v) { f8 a = v.lo + v.hi; f4 b = a.lo + a.hi; return b.x + b.y + b.z + b.w; }
static inline float whole(float v) { return v <= 0 ? 0 : v >= 255 ? 255 : (float)(int)(v + 0.5f); }
static inline rgb near(float r, float g, float b) { return (rgb){whole(r), whole(g), whole(b)}; }
static inline int same(rgb a, rgb b) { return a.r == b.r && a.g == b.g && a.b == b.b; }

/// Bits 0–10 say 4 × 4 steps of 3 bits, 13–16 two RGB colours; the colours follow, and the steps run backwards from the last bit.
static inline void join(rgb a, rgb b, uint64_t steps, uint64_t *out) {
    uint64_t last = (uint64_t)b.b;
    out[0] = 0x53 | 8 << 13 | (uint64_t)a.r << 17 | (uint64_t)b.r << 25 | (uint64_t)a.g << 33 | (uint64_t)b.g << 41 | (uint64_t)a.b << 49 | last << 57;
    out[1] = steps | last >> 7;
}

/// Where each pixel lies between the two ends, 0 to 7.
static inline u16 places(f16 r, f16 g, f16 b, rgb a, rgb z) {
    float x = z.r - a.r, y = z.g - a.g, w = z.b - a.b, k = 7 / (x * x + y * y + w * w);
    f16 t = (r - a.r) * (x * k) + (g - a.g) * (y * k) + (b - a.b) * (w * k);
    t = __builtin_elementwise_min(__builtin_elementwise_max(t, (f16)0.0f), (f16)7.0f) + 0.5f;
    return __builtin_convertvector(t, u16);
}

/// The two ends lie on the main direction of the 16 colours, and then where they leave the least error.
static inline void pack(u16 four, uint64_t *out) {
    f16 r = __builtin_convertvector(four & 255, f16), g = __builtin_convertvector(four >> 8 & 255, f16), b = __builtin_convertvector(four >> 16 & 255, f16);
    float mr = sum(r) / 16, mg = sum(g) / 16, mb = sum(b) / 16;
    f16 dr = r - mr, dg = g - mg, db = b - mb;
    float rr = sum(dr * dr), gg = sum(dg * dg), bb = sum(db * db);
    rgb mean = near(mr, mg, mb);
    if (rr + gg + bb <= 0.5f) { join(mean, mean, 0, out); return; }
    float rg = sum(dr * dg), rb = sum(dr * db), gb = sum(dg * db);
    float x = rr, y = rg, z = rb;
    if (gg > rr && gg >= bb) { x = rg; y = gg; z = gb; } else if (bb > rr) { x = rb; y = gb; z = bb; }
    for (int i = 0; i < 3; i++) {
        float k = 1 / fmaxf(1e-6f, fmaxf(fabsf(x), fmaxf(fabsf(y), fabsf(z))));
        x *= k; y *= k; z *= k;
        float nx = rr * x + rg * y + rb * z, ny = rg * x + gg * y + gb * z, nz = rb * x + gb * y + bb * z;
        x = nx; y = ny; z = nz;
    }
    float k = 1 / fmaxf(1e-6f, sqrtf(x * x + y * y + z * z));
    x *= k; y *= k; z *= k;
    f16 along = dr * x + dg * y + db * z;
    float low = __builtin_reduce_min(along), high = __builtin_reduce_max(along);
    rgb first = near(mr + x * low, mg + y * low, mb + z * low), last = near(mr + x * high, mg + y * high, mb + z * high);
    if (same(first, last)) { join(mean, mean, 0, out); return; }
    // Least squares for the ends, with each pixel on its step.
    f16 t = __builtin_convertvector(places(r, g, b, first, last), f16) * (1.0f / 7), s = 1 - t;
    float ss = sum(s * s), st = sum(s * t), tt = sum(t * t), area = ss * tt - st * st;
    if (area > 1e-3f) {
        float a = 1 / area, sr = sum(s * r), sg = sum(s * g), sb = sum(s * b), tr = sum(t * r), tg = sum(t * g), tb = sum(t * b);
        rgb from = near((sr * tt - tr * st) * a, (sg * tt - tg * st) * a, (sb * tt - tb * st) * a);
        rgb to = near((tr * ss - sr * st) * a, (tg * ss - sg * st) * a, (tb * ss - sb * st) * a);
        if (!same(from, to)) { first = from; last = to; }
    }
    // The order of the ends has a meaning: the darker one comes first.
    if (first.r + first.g + first.b > last.r + last.g + last.b) { rgb kept = first; first = last; last = kept; }
    // Bit b of step i belongs at bit 63 − 3 i − b.
    static const uint8_t turned[8] = {0, 4, 2, 6, 1, 5, 3, 7};
    u16 p = places(r, g, b, first, last);
    uint64_t all = 0;
    for (int i = 0; i < 16; i++) all |= (uint64_t)turned[p[i]] << (61 - 3 * i);
    join(first, last, all, out);
}

void blocks_pack(const uint8_t *rgba, int w, int h, uint64_t *out) {
    for (int y = 0; y < h; y += 4) {
        for (int x = 0; x < w; x += 4, out += 2) {
            uint32_t four[16];
            if (x + 4 <= w && y + 4 <= h) {
                for (int i = 0; i < 4; i++) memcpy(four + 4 * i, rgba + ((size_t)(y + i) * w + x) * 4, 16);
            } else {
                for (int i = 0; i < 16; i++) {
                    int px = x + i % 4 < w ? x + i % 4 : w - 1, py = y + i / 4 < h ? y + i / 4 : h - 1;
                    memcpy(four + i, rgba + ((size_t)py * w + px) * 4, 4);
                }
            }
            u16 v;
            memcpy(&v, four, 64);
            pack(v, out);
        }
    }
}

void blocks_half(const uint8_t *rgba, int w, int h, const float *light, const uint8_t *shade, uint8_t *out) {
    int nw = w > 1 ? w / 2 : 1, nh = h > 1 ? h / 2 : 1;
    for (int y = 0; y < nh; y++) {
        const uint8_t *top = rgba + (size_t)(2 * y) * w * 4, *under = 2 * y + 1 < h ? top + (size_t)w * 4 : top;
        for (int x = 0; x < nw; x++, out += 4) {
            int a = 8 * x, b = 2 * x + 1 < w ? a + 4 : a;
            for (int k = 0; k < 3; k++) {
                if (light && shade) {
                    out[k] = shade[(int)((light[top[a + k]] + light[top[b + k]] + light[under[a + k]] + light[under[b + k]]) * 2048 + 0.5f)];
                } else {
                    out[k] = (uint8_t)((top[a + k] + top[b + k] + under[a + k] + under[b + k] + 2) >> 2);
                }
            }
            out[3] = 255;
        }
    }
}
