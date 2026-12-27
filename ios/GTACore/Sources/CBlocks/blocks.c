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

// MARK: With alpha

/// Five numbers of three values each in 8 bits, as the format writes them. The first ones change fastest, and 0 stays 0.
static const uint8_t threes[243] = {
    0, 1, 2, 4, 5, 6, 8, 9, 10, 16, 17, 18, 20, 21, 22, 24, 25, 26, 3, 7, 11, 19, 23, 27, 12, 13, 14,
    32, 33, 34, 36, 37, 38, 40, 41, 42, 48, 49, 50, 52, 53, 54, 56, 57, 58, 35, 39, 43, 51, 55, 59, 44, 45, 46,
    64, 65, 66, 68, 69, 70, 72, 73, 74, 80, 81, 82, 84, 85, 86, 88, 89, 90, 67, 71, 75, 83, 87, 91, 76, 77, 78,
    128, 129, 130, 132, 133, 134, 136, 137, 138, 144, 145, 146, 148, 149, 150, 152, 153, 154, 131, 135, 139, 147, 151, 155, 140, 141, 142,
    160, 161, 162, 164, 165, 166, 168, 169, 170, 176, 177, 178, 180, 181, 182, 184, 185, 186, 163, 167, 171, 179, 183, 187, 172, 173, 174,
    192, 193, 194, 196, 197, 198, 200, 201, 202, 208, 209, 210, 212, 213, 214, 216, 217, 218, 195, 199, 203, 211, 215, 219, 204, 205, 206,
    96, 97, 98, 100, 101, 102, 104, 105, 106, 112, 113, 114, 116, 117, 118, 120, 121, 122, 99, 103, 107, 115, 119, 123, 108, 109, 110,
    224, 225, 226, 228, 229, 230, 232, 233, 234, 240, 241, 242, 244, 245, 246, 248, 249, 250, 227, 231, 235, 243, 247, 251, 236, 237, 238,
    28, 29, 30, 60, 61, 62, 92, 93, 94, 156, 157, 158, 188, 189, 190, 220, 221, 222, 31, 63, 95, 159, 191, 223, 124, 125, 126,
};

/// The colours that 3 × 16 and 3 × 64 steps can tell, by the number that stands for each, and the nearest of them for every value.
static uint8_t coarse[48], fine[192], nearCoarse[256], nearFine[256];

static void steps(int bits, int c, uint8_t *values, uint8_t *nearest) {
    for (int v = 0; v < 3 << bits; v++) {
        int low = v & ((1 << bits) - 1), x = low >> 1, all = low & 1 ? 0x1ff : 0, b = bits == 4 ? x << 6 | x : x << 4 | x >> 4;
        values[v] = (uint8_t)((all & 0x80) | (((v >> bits) * c + b) ^ all) >> 2);
    }
    for (int i = 0; i < 256; i++) {
        int best = 0, least = 256;
        for (int v = 0; v < 3 << bits; v++) { int d = values[v] > i ? values[v] - i : i - values[v]; if (d < least) { least = d; best = v; } }
        nearest[i] = (uint8_t)best;
    }
}

void blocks_prepare(void) { steps(4, 22, coarse, nearCoarse); steps(6, 5, fine, nearFine); }

/// Some of the channels of 16 pixels that share their steps, which are numbered from `a`.
typedef struct { float a[4], b[4], error; f16 at; } fit;
#define EACH(k) for (int k = 0; k < 4; k++) if (which >> k & 1)

/// Ends on the main direction, then least squares, on what the steps can tell. `which` has a bit for each channel. `few`: 4 steps, or else 8.
static inline fit match(const f16 p[4], int which, int few) {
    const float last = few ? 3 : 7;
    const uint8_t *values = few ? coarse : fine, *nearest = few ? nearCoarse : nearFine;
    fit best = {.error = 1e30f};
    float mean[4], d[4] = {0}, c[4][4] = {{0}}, a[4], b[4];
    f16 from[4];
    int main = -1;
    EACH(k) { mean[k] = sum(p[k]) / 16; from[k] = p[k] - mean[k]; }
    EACH(k) {
        EACH(l) if (l >= k) c[k][l] = c[l][k] = sum(from[k] * from[l]);
        if (main < 0 || c[k][k] > c[main][main]) main = k;
    }
    EACH(k) d[k] = c[main][k];
    for (int r = 0; r < 4; r++) {
        float e[4] = {0}, most = 1e-6f;
        EACH(k) { EACH(l) e[k] += c[k][l] * d[l]; most = fmaxf(most, fabsf(e[k])); }
        EACH(k) d[k] = e[k] / most;
    }
    float size = 0;
    EACH(k) size += d[k] * d[k];
    size = size > 1e-9f ? 1 / sqrtf(size) : 0;
    f16 along = (f16)0.0f;
    EACH(k) along += from[k] * (d[k] * size);
    float low = __builtin_reduce_min(along), high = __builtin_reduce_max(along);
    EACH(k) { a[k] = mean[k] + d[k] * size * low; b[k] = mean[k] + d[k] * size * high; }
    for (int r = 0; r < 3; r++) {
        fit now = {.error = 0};
        float way[4], length = 0;
        EACH(k) {
            now.a[k] = values[nearest[(int)whole(a[k])]]; now.b[k] = values[nearest[(int)whole(b[k])]];
            way[k] = now.b[k] - now.a[k];
            length += way[k] * way[k];
        }
        f16 t = (f16)0.0f;
        if (length > 0) {
            EACH(k) t += (p[k] - now.a[k]) * (way[k] * last / length);
            t = __builtin_elementwise_trunc(__builtin_elementwise_min(__builtin_elementwise_max(t, (f16)0.0f), (f16)last) + 0.5f);
        }
        now.at = t;
        t /= last;
        EACH(k) { f16 e = now.a[k] + way[k] * t - p[k]; now.error += sum(e * e); }
        if (now.error < best.error) best = now;
        f16 s = 1 - t;
        float ss = sum(s * s), st = sum(s * t), tt = sum(t * t), area = ss * tt - st * st;
        if (area < 1e-3f || r == 2) break;
        EACH(k) { float sp = sum(s * p[k]), tp = sum(t * p[k]); a[k] = (sp * tt - tp * st) / area; b[k] = (tp * ss - sp * st) / area; }
    }
    return best;
}

static inline void put(uint64_t *out, int at, uint64_t bits) { out[at >> 6] |= bits << (at & 63); if ((at & 63) > 32 && at < 64) out[1] |= bits >> (64 - at); }

/// Two colours with alpha: eight numbers of `bits` bits and one of three values each, from bit 17 on.
static void ends(const fit *f, int bits, const uint8_t *nearest, uint64_t *out) {
    int v[10] = {0}, at = 17;
    for (int k = 0; k < 4; k++) { v[2 * k] = nearest[(int)f->a[k]]; v[2 * k + 1] = nearest[(int)f->b[k]]; }
    static const uint8_t from[5] = {0, 2, 4, 5, 7}, wide[5] = {2, 2, 1, 2, 1};
    for (int g = 0; g < 10; g += 5) {
        int five = 0;
        for (int i = 4; i >= 0; i--) five = five * 3 + (v[g + i] >> bits);
        for (int i = 0; i < 5 && g + i < 8; i++) {
            put(out, at, (uint64_t)(v[g + i] & ((1 << bits) - 1)) | (uint64_t)(threes[five] >> from[i] & ((1 << wide[i]) - 1)) << bits);
            at += bits + wide[i];
        }
    }
}

/// The darker end comes first: the order has a meaning.
static int turnsBack(fit *f) {
    if (f->a[0] + f->a[1] + f->a[2] <= f->b[0] + f->b[1] + f->b[2]) return 0;
    for (int k = 0; k < 4; k++) { float a = f->a[k]; f->a[k] = f->b[k]; f->b[k] = a; }
    return 1;
}

/// One channel has 4 steps of its own and the others share 4, or all four share 8, whichever is nearer.
static void packAlpha(u16 four, uint64_t *out) {
    f16 p[4];
    for (int k = 0; k < 4; k++) p[k] = __builtin_convertvector(four >> 8 * k & 255, f16);
    fit all = match(p, 15, 0), most = all, own = all;
    float least = all.error;
    int alone = -1;
    for (int k = 3; k >= 0 && least > 0; k--) {
        fit three = match(p, 15 & ~(1 << k), 1), one = match(p, 1 << k, 1);
        if (three.error + one.error >= least) continue;
        least = three.error + one.error; most = three; own = one; alone = k;
    }
    out[0] = out[1] = 0;
    if (alone < 0) {
        int back = turnsBack(&all) ? 7 : 0;
        put(out, 0, 0x53 | 12 << 13);
        ends(&all, 6, nearFine, out);
        static const uint8_t turned[8] = {0, 4, 2, 6, 1, 5, 3, 7};
        for (int i = 0; i < 16; i++) out[1] |= (uint64_t)turned[(int)all.at[i] ^ back] << (61 - 3 * i);
        return;
    }
    most.a[alone] = own.a[alone]; most.b[alone] = own.b[alone];
    int back = turnsBack(&most) ? 3 : 0;
    put(out, 0, 0x442 | 12 << 13);
    ends(&most, 4, nearCoarse, out);
    out[0] |= (uint64_t)alone << 62;
    static const uint8_t turned[4] = {0, 2, 1, 3};
    for (int i = 0; i < 16; i++) out[1] |= (uint64_t)turned[(int)most.at[i] ^ back] << (62 - 4 * i) | (uint64_t)turned[(int)own.at[i] ^ back] << (60 - 4 * i);
}

void blocks_pack(const uint8_t *rgba, int w, int h, int alpha, uint64_t *out) {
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
            if (alpha && __builtin_reduce_min(v >> 24) < 255) packAlpha(v, out); else pack(v, out);
        }
    }
}

void blocks_half(const uint8_t *rgba, int w, int h, const float *light, const uint8_t *shade, int alpha, uint8_t *out) {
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
            out[3] = alpha ? (uint8_t)((top[a + 3] + top[b + 3] + under[a + 3] + under[b + 3] + 2) >> 2) : 255;
        }
    }
}
