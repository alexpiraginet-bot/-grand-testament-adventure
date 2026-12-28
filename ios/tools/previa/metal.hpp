// Enough of the Metal shading language for clang to compile Shaders.metal and run it on the processor. See LEIA-ME.md.
#pragma once
#include <cmath>
#include <cstdint>
#include <type_traits>
#include "raster.h"
typedef unsigned int uint; typedef unsigned short ushort; typedef unsigned char uchar;
#define VEC(T) typedef T T##2 __attribute__((ext_vector_type(2))); typedef T T##3 __attribute__((ext_vector_type(3))); typedef T T##4 __attribute__((ext_vector_type(4)));
typedef _Float16 half;
VEC(float) VEC(int) VEC(uint) VEC(ushort) VEC(short) VEC(uchar) VEC(half)
template<class T> struct info { static constexpr int n = 1; typedef T e; };
#define INFO(T) template<> struct info<T##2> { static constexpr int n = 2; typedef T e; }; template<> struct info<T##3> { static constexpr int n = 3; typedef T e; }; template<> struct info<T##4> { static constexpr int n = 4; typedef T e; };
INFO(float) INFO(int) INFO(uint) INFO(ushort) INFO(short) INFO(uchar) INFO(half)
template<class T, int N> struct packed { T v[N]; T &operator[](int i) { return v[i]; } const T &operator[](int i) const { return v[i]; } };
template<class T, int N> struct info<packed<T, N>> { static constexpr int n = N; typedef T e; };
#define PACKED(T) typedef packed<T, 2> packed_##T##2; typedef packed<T, 3> packed_##T##3; typedef packed<T, 4> packed_##T##4;
PACKED(float) PACKED(uchar) PACKED(short) PACKED(ushort) PACKED(half) PACKED(char)
template<class V, class A> void put(V &o, int &i, const A &a) {
    if constexpr (info<A>::n == 1) o[i++] = (typename info<V>::e)a; else for (int k = 0; k < info<A>::n; k++) o[i++] = (typename info<V>::e)a[k]; }
template<class V, class... A> V make(const A &...a) {
    constexpr int total = (info<A>::n + ...); static_assert(total == info<V>::n || (sizeof...(A) == 1 && total == 1), "wrong number of components");
    V o = {}; if constexpr (total == 1) { ((o = (typename info<V>::e)a), ...); } else { int i = 0; (put(o, i, a), ...); } return o; }
#define float2(...) make<float2>(__VA_ARGS__)
#define float3(...) make<float3>(__VA_ARGS__)
#define float4(...) make<float4>(__VA_ARGS__)
#define uint2(...) make<uint2>(__VA_ARGS__)
#define ushort4(...) make<ushort4>(__VA_ARGS__)
#define short4(...) make<short4>(__VA_ARGS__)
#define short2(...) make<short2>(__VA_ARGS__)
#define half3(...) make<half3>(__VA_ARGS__)
struct float4x4 { float4 c[4]; float4 &operator[](int i) { return c[i]; } const float4 &operator[](int i) const { return c[i]; } };
inline float4 operator*(const float4x4 &m, float4 v) { return m.c[0] * v.x + m.c[1] * v.y + m.c[2] * v.z + m.c[3] * v.w; }
inline float4x4 operator*(const float4x4 &a, const float4x4 &b) { return { a * b.c[0], a * b.c[1], a * b.c[2], a * b.c[3] }; }
inline float4x4 operator*(const float4x4 &a, float s) { return { a.c[0] * s, a.c[1] * s, a.c[2] * s, a.c[3] * s }; }
inline float4x4 operator+(const float4x4 &a, const float4x4 &b) { return { a.c[0] + b.c[0], a.c[1] + b.c[1], a.c[2] + b.c[2], a.c[3] + b.c[3] }; }
struct float3x3 { float3 c[3]; float3x3(float3 a, float3 b, float3 d) : c{ a, b, d } {} };
inline float3 operator*(const float3x3 &m, float3 v) { return m.c[0] * v.x + m.c[1] * v.y + m.c[2] * v.z; }
#define E1(N, X) inline float N(float x) { return X; } \
  inline float2 N(float2 v) { return make<float2>(N((float)v.x), N((float)v.y)); } inline float3 N(float3 v) { return make<float3>(N((float)v.x), N((float)v.y), N((float)v.z)); } \
  inline float4 N(float4 v) { return make<float4>(N((float)v.x), N((float)v.y), N((float)v.z), N((float)v.w)); }
#define E2(N, X) inline float N(float x, float y) { return X; } \
  inline float2 N(float2 a, float2 b) { return make<float2>(N((float)a.x, (float)b.x), N((float)a.y, (float)b.y)); } \
  inline float3 N(float3 a, float3 b) { return make<float3>(N((float)a.x, (float)b.x), N((float)a.y, (float)b.y), N((float)a.z, (float)b.z)); } \
  inline float4 N(float4 a, float4 b) { return make<float4>(N((float)a.x, (float)b.x), N((float)a.y, (float)b.y), N((float)a.z, (float)b.z), N((float)a.w, (float)b.w)); } \
  inline float2 N(float2 a, float b) { return N(a, make<float2>(b)); } inline float3 N(float3 a, float b) { return N(a, make<float3>(b)); } inline float4 N(float4 a, float b) { return N(a, make<float4>(b)); }
template<class T, class S> inline T as_type(S s) { static_assert(sizeof(T) == sizeof(S)); return __builtin_bit_cast(T, s); }
namespace m {
inline float abs(double x) { return __builtin_fabs(x); }
E1(round, __builtin_roundf(x)) E1(sin, __builtin_sinf(x)) E1(cos, __builtin_cosf(x)) E1(acos, __builtin_acosf(x)) E1(abs, __builtin_fabsf(x)) E1(floor, __builtin_floorf(x)) E1(sqrt, __builtin_sqrtf(x))
E1(exp, __builtin_expf(x)) E1(exp2, __builtin_exp2f(x)) E1(log2, __builtin_log2f(x)) E1(fract, x - __builtin_floorf(x)) E1(rsqrt, 1 / __builtin_sqrtf(x)) E1(saturate, x < 0 ? 0 : x > 1 ? 1 : x)
E1(sign, x > 0 ? 1 : x < 0 ? -1 : 0)
E2(fmod, __builtin_fmodf(x, y)) E2(max, x > y ? x : y) E2(min, x < y ? x : y) E2(pow, __builtin_powf(x, y)) E2(atan2, __builtin_atan2f(x, y)) E2(step, y < x ? 0 : 1)
inline float pow(float a, int b) { return __builtin_powf(a, b); } inline float pow(float a, double b) { return __builtin_powf(a, b); } inline float max(float a, double b) { return max(a, (float)b); } inline float max(double a, float b) { return max((float)a, b); }
template<class V> V mix(V a, V b, float t) { return a + (b - a) * t; } template<class V> V mix(V a, V b, V t) requires (info<V>::n > 1) { return a + (b - a) * t; }
inline float mix(float a, double b, float t) { return a + ((float)b - a) * t; } inline float mix(double a, double b, float t) { return a + (b - a) * t; } inline float mix(double a, float b, float t) { return a + (b - a) * t; }
inline float clamp(float x, float a, float b) { return x < a ? a : x > b ? b : x; }
template<class V> V clamp(V v, float a, float b) requires (info<V>::n > 1) { return min(max(v, a), b); }
template<class V> V clamp(V v, V a, V b) requires (info<V>::n > 1) { return min(max(v, a), b); }
inline float smoothstep(float a, float b, float x) { float t = saturate((x - a) / (b - a)); return t * t * (3 - 2 * t); }
template<class V> float dot(V a, V b) { float s = 0; for (int i = 0; i < info<V>::n; i++) s += a[i] * b[i]; return s; }
template<class V> float length(V a) { return sqrt(dot(a, a)); } template<class V> float distance(V a, V b) { return length(a - b); } template<class V> V normalize(V a) { return a / length(a); }
inline float3 cross(float3 a, float3 b) { return a.yzx * b.zxy - a.zxy * b.yzx; } inline float3 reflect(float3 i, float3 n) { return i - 2 * dot(n, i) * n; }
template<class V, class B> V select(V a, V b, B c) { V o; for (int i = 0; i < info<V>::n; i++) o[i] = c[i] ? b[i] : a[i]; return o; }
template<class B> bool all(B b) { for (int i = 0; i < info<B>::n; i++) if (!b[i]) return false; return true; }
template<class B> bool any(B b) { for (int i = 0; i < info<B>::n; i++) if (b[i]) return true; return false; }
}
using namespace m;
namespace metal { using m::sin; }
#define M_PI_F 3.14159265f
enum class filter { linear, nearest }; enum class mip_filter { linear, nearest, none }; enum class address { repeat, clamp_to_edge, mirrored_repeat }; enum class s_address { repeat, clamp_to_edge }; enum class t_address { repeat, clamp_to_edge }; enum class compare_func { less_equal, less };
struct max_anisotropy { int n; constexpr max_anisotropy(int n) : n(n) {} };
struct sampler {
    bool smooth = false, mips = false, clampS = true, clampT = true; int taps = 1;
    template<class... A> constexpr sampler(A... a) { (set(a), ...); }
    constexpr void set(filter f) { smooth = f == filter::linear; } constexpr void set(mip_filter f) { mips = f != mip_filter::none; }
    constexpr void set(address a) { clampS = clampT = a != address::repeat; } constexpr void set(s_address a) { clampS = a != s_address::repeat; }
    constexpr void set(t_address a) { clampT = a != t_address::repeat; } constexpr void set(max_anisotropy a) { taps = a.n; } constexpr void set(compare_func) {}
};
struct level { float v; level(float v) : v(v) {} }; struct bias { float v; bias(float v) : v(v) {} }; struct gradient2d { float2 dx, dy; gradient2d(float2 dx, float2 dy) : dx(dx), dy(dy) {} };

// Four neighbours of a square run twice: the first time each writes down what it wants the derivative of, the second time it reads the others.
// Where the derivative of a derivative is asked for they run three times: in between, with mode 3, each reads what was written and writes it down anew.
struct Square { int lane = 0, mode = 0, at = 0; int count[4], had[4]; float notes[4][256], before[4][256]; bool discarded = false; };
extern thread_local Square square;
inline void derive(const float *v, int n, float *dx, float *dy) {
    Square &q = square;
    if (q.mode == 1) { for (int i = 0; i < n; i++) { if (q.at < 256) q.notes[q.lane][q.at++] = v[i]; dx[i] = dy[i] = 0; } q.count[q.lane] = q.at; return; }
    if (q.mode == 0) { for (int i = 0; i < n; i++) dx[i] = dy[i] = 0; return; }
    int row = q.lane & 2, column = q.lane & 1; const bool again = q.mode == 3; const int *count = again ? q.had : q.count; const auto &notes = again ? q.before : q.notes;
    for (int i = 0; i < n; i++, q.at++) {
        auto apart = [&](int a, int b) { return q.at < count[a] && q.at < count[b] ? notes[b][q.at] - notes[a][q.at] : 0.f; };
        if (again && q.at < 256) q.notes[q.lane][q.at] = v[i];
        dx[i] = apart(row, row + 1); dy[i] = apart(column, column + 2);
    }
}
inline float dfdx(float v) { float x, y; derive(&v, 1, &x, &y); return x; }
inline float dfdy(float v) { float x, y; derive(&v, 1, &x, &y); return y; }
inline float fwidth(float v) { float x, y; derive(&v, 1, &x, &y); return m::abs(x) + m::abs(y); }
#define EACH(N, V, K) inline V N(V v) { V o; for (int i = 0; i < K; i++) o[i] = N((float)v[i]); return o; }
EACH(dfdx, float2, 2) EACH(dfdy, float2, 2) EACH(fwidth, float2, 2) EACH(dfdx, float3, 3) EACH(dfdy, float3, 3) EACH(fwidth, float3, 3)
#define discard_fragment() ((void)(square.discarded = true))

float4 texturePick(const SoftTexture *t, const sampler &s, float2 uv, uint layer, float lod, float2 along, int taps);
extern float softBias;
struct Picture {
    const SoftTexture *t = nullptr;
    float4 at(const sampler &s, float2 uv, uint layer, float lod) const { return texturePick(t, s, uv, layer, lod, float2(0.f), 1); }
    float4 around(const sampler &s, float2 uv, uint layer, float more) const {
        return along(s, uv, layer, more, dfdx(uv), dfdy(uv));
    }
    float4 along(const sampler &s, float2 uv, uint layer, float more, float2 dx, float2 dy) const {
        if (square.mode == 1 || !t) return t ? at(s, uv, layer, 0) : float4(0.f);
        float2 size = float2((float)t->width, (float)t->height);
        dx *= size; dy *= size;
        float a = length(dx), b = length(dy), most = max(a, b), least = max(min(a, b), 1e-8);
        int taps = s.taps > 1 && s.mips ? (int)clamp(__builtin_ceilf(most / least - 0.01f), 1.f, (float)s.taps) : 1;
        float lod = most > 0 ? log2(most / (float)taps) : -10;
        return texturePick(t, s, uv, layer, lod + more + softBias, (a > b ? dx : dy) / size, taps);
    }
    uint get_width() const { return t ? t->width : 1; } uint get_height() const { return t ? t->height : 1; } uint get_num_mip_levels() const { return t ? t->levels : 1; }
};
template<class T> struct texture2d : Picture {
    float4 sample(sampler s, float2 uv) const { return around(s, uv, 0, 0); } float4 sample(sampler s, float2 uv, level l) const { return at(s, uv, 0, l.v); } float4 sample(sampler s, float2 uv, bias b) const { return around(s, uv, 0, b.v); }
    float4 read(uint2 p) const;
};
template<class T> struct texture2d_array : Picture { float4 sample(sampler s, float2 uv, uint i) const { return around(s, uv, i, 0); } float4 sample(sampler s, float2 uv, uint i, level l) const { return at(s, uv, i, l.v); } float4 sample(sampler s, float2 uv, uint i, gradient2d g) const { return along(s, uv, i, 0, g.dx, g.dy); } };
float depthCompare(const SoftTexture *t, float2 uv, uint layer, float z);
template<class T> struct depth2d : Picture { float read(uint2 p) const { return t ? textureTexel(t, (int)p.x, (int)p.y, 0, 0).x : 0.f; } float sample_compare(sampler, float2 uv, float z) const { return depthCompare(t, uv, 0, z); } };
template<class T> struct depth2d_ms : Picture { float read(uint2 p, uint) const { return t ? textureTexel(t, (int)p.x, (int)p.y, 0, 0).x : 0.f; } };
template<class T> struct depth2d_array : Picture { float sample(sampler, float2 uv, uint i, level) const { return t ? textureTexel(t, (int)m::floor((float)uv.x * t->width), (int)m::floor((float)uv.y * t->height), i, 0).x : 1.f; } float sample_compare(sampler, float2 uv, uint i, float z) const { return depthCompare(t, uv, i, z); } float sample_compare(sampler s, float2 uv, uint i, float z, level) const { return sample_compare(s, uv, i, z); } };
float4 textureTexel(const SoftTexture *t, int x, int y, uint layer, int level);
template<class T> float4 texture2d<T>::read(uint2 p) const { return t ? textureTexel(t, (int)p.x, (int)p.y, 0, 0) : float4(0.f); }
#define constant const
#define device
#define thread
#define vertex
#define fragment
