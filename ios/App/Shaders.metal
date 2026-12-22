// One forward pass in linear HDR. Buffer and texture slots match Renderer.swift.
#include <metal_stdlib>
using namespace metal;

struct Frame {
    float4x4 viewProjection;
    float4x4 shadow[2];
    float4 eye;          // xyz, seconds
    float4 sun;          // direction to the sun, shadow texels per side
    float4 sunColor;     // rgb, PCF taps per side
    float4 skyLight;     // rgb, side of the surveyed square in metres
    float4 groundLight;  // rgb, height samples per side
    float4 fog;          // rgb
    float4 right;        // camera right, scaled to the edge of the view
    float4 up;           // camera up, scaled to the edge of the view
    float4 forward;
    float4 mask;         // north-west corner of the path mask, side in metres
};

struct StaticVertex {
    packed_float3 position;
    packed_float3 normal;
    packed_float2 uv;
    packed_float3 color;
    float surface;
};

struct SkinnedVertex {
    packed_float3 position;
    packed_float3 normal;
    packed_float2 uv;
    packed_uchar4 joints;
    packed_float4 weights;
};

struct Varyings {
    float4 position [[position]];
    float3 world;
    float3 normal;
    float2 uv;
    float3 color;
    float surface [[flat]];
};

constexpr sampler repeatSampler(filter::linear, mip_filter::linear, address::repeat, max_anisotropy(4));
constexpr sampler clampSampler(filter::linear, address::clamp_to_edge);
constexpr sampler shadowSampler(filter::linear, address::clamp_to_edge, compare_func::less_equal);

// MARK: Light

static float sunlight(float3 world, float3 normal, constant Frame &f, depth2d_array<float> map) {
    const float halves[2] = { 24.0, 110.0 };
    for (uint c = 0; c < 2; c++) {
        float texel = 2 * halves[c] / f.sun.w;
        float4 p = f.shadow[c] * float4(world + normal * texel * 1.8, 1);
        float edge = max(abs(p.x), abs(p.y));
        if (edge > 0.97 || p.z <= 0 || p.z >= 1) continue;
        float2 uv = float2(p.x * 0.5 + 0.5, 0.5 - p.y * 0.5);
        int taps = int(f.sunColor.w);
        float sum = 0, start = -0.5 * float(taps - 1);
        for (int j = 0; j < taps; j++)
            for (int i = 0; i < taps; i++)
                sum += map.sample_compare(shadowSampler, uv + float2(start + i, start + j) / f.sun.w, c, p.z - 0.0004);
        float lit = sum / float(taps * taps);
        return c == 0 ? lit : mix(lit, 1.0, smoothstep(0.82, 0.97, edge));
    }
    return 1;
}

static float3 shade(float3 albedo, float roughness, float3 n, float3 v, float light, constant Frame &f) {
    float3 l = f.sun.xyz, h = normalize(l + v);
    float nl = saturate(dot(n, l)), nv = max(dot(n, v), 0.02), nh = saturate(dot(n, h)), vh = saturate(dot(v, h));
    float a = max(roughness * roughness, 0.03), a2 = a * a;
    float d = nh * nh * (a2 - 1) + 1;
    float k = a * 0.5;
    float specular = a2 / (M_PI_F * d * d) / (4 * (nl * (1 - k) + k) * (nv * (1 - k) + k)) * (0.04 + 0.96 * pow(1 - vh, 5));
    float3 hemisphere = mix(f.groundLight.rgb, f.skyLight.rgb, n.y * 0.5 + 0.5);
    return albedo / M_PI_F * (f.sunColor.rgb * nl * light + hemisphere) + f.sunColor.rgb * nl * light * specular;
}

static float3 withFog(float3 color, float3 world, constant Frame &f) {
    return mix(color, f.fog.rgb, smoothstep(400.0, 16000.0, distance(world, f.eye.xyz)));
}

/// Normal map frame from screen derivatives. The maps have green pointing to the top of the image.
static float3 bend(float3 n, float3 world, float2 uv, float3 map) {
    float3 dp1 = dfdx(world), dp2 = -dfdy(world);
    float2 du1 = dfdx(uv), du2 = -dfdy(uv);
    float3 across = cross(dp2, n), along = cross(n, dp1);
    float3 t = across * du1.x + along * du2.x, b = across * du1.y + along * du2.y;
    float scale = rsqrt(max(max(dot(t, t), dot(b, b)), 1e-14));
    return normalize(t * scale * map.x - b * scale * map.y + n * map.z);
}

static float hash(float2 p) {
    float3 q = fract(float3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

static float noise(float2 p) {
    float2 i = floor(p), f = p - i;
    f = f * f * (3 - 2 * f);
    return mix(mix(hash(i), hash(i + float2(1, 0)), f.x), mix(hash(i + float2(0, 1)), hash(i + 1), f.x), f.y);
}

static float3 skyGradient(float3 d, constant Frame &f) {
    const float3 top = float3(0.033, 0.205, 0.558), horizon = float3(0.558, 0.716, 0.807), glow = float3(1.0, 0.783, 0.496);
    float3 c = mix(horizon, top, pow(saturate(d.y), 0.3));
    return d.y < 0 ? horizon : mix(c, glow, 0.42 * pow(saturate(dot(d, f.sun.xyz)), 32));
}

// MARK: Depth of the sun

vertex float4 staticShadow(uint id [[vertex_id]], uint instance [[instance_id]], const device StaticVertex *v [[buffer(0)]],
                           constant Frame &f [[buffer(1)]], const device float4x4 *model [[buffer(2)]], constant uint &cascade [[buffer(3)]]) {
    return f.shadow[cascade] * (model[instance] * float4(float3(v[id].position), 1));
}

static float4x4 skin(SkinnedVertex v, const device float4x4 *joints) {
    return joints[v.joints[0]] * v.weights[0] + joints[v.joints[1]] * v.weights[1]
         + joints[v.joints[2]] * v.weights[2] + joints[v.joints[3]] * v.weights[3];
}

vertex float4 skinnedShadow(uint id [[vertex_id]], const device SkinnedVertex *v [[buffer(0)]], constant Frame &f [[buffer(1)]],
                            const device float4x4 *model [[buffer(2)]], constant uint &cascade [[buffer(3)]],
                            const device float4x4 *joints [[buffer(4)]]) {
    return f.shadow[cascade] * (model[0] * (skin(v[id], joints) * float4(float3(v[id].position), 1)));
}

// MARK: Terrain, houses and doors

vertex Varyings staticVertex(uint id [[vertex_id]], uint instance [[instance_id]], const device StaticVertex *v [[buffer(0)]],
                             constant Frame &f [[buffer(1)]], const device float4x4 *model [[buffer(2)]]) {
    Varyings out;
    float4 world = model[instance] * float4(float3(v[id].position), 1);
    out.position = f.viewProjection * world;
    out.world = world.xyz;
    out.normal = (model[instance] * float4(float3(v[id].normal), 0)).xyz;
    out.uv = float2(v[id].uv);
    out.color = float3(v[id].color);
    out.surface = v[id].surface;
    return out;
}

/// Texture relative to its own average, so the authored colour stays in charge.
static float3 grain(texture2d_array<float> map, float2 uv, uint layer) {
    return map.sample(repeatSampler, uv, layer).rgb / max(map.sample(repeatSampler, uv, layer, level(16)).rgb, 0.02);
}

fragment float4 surfaceFragment(Varyings in [[stage_in]], constant Frame &f [[buffer(1)]],
                                texture2d_array<float> albedoMap [[texture(0)]], texture2d_array<float> detailMap [[texture(1)]],
                                depth2d_array<float> shadowMap [[texture(2)]], texture2d<float> pathMask [[texture(3)]]) {
    float3 n = normalize(in.normal), v = normalize(f.eye.xyz - in.world);
    uint surface = uint(in.surface + 0.5);
    if (surface == 7) {
        float half_ = f.skyLight.w * 0.5 - 1;
        if (abs(in.world.x) < half_ && abs(in.world.z) < half_) discard_fragment();
        return float4(withFog(shade(in.color, 0.95, n, v, 1, f), in.world, f), 1);
    }
    float3 albedo;
    float4 detail;
    if (surface == 0) {
        float path = pathMask.sample(clampSampler, (in.world.xz - f.mask.xy) / f.mask.z).r;
        float shore = 1 - smoothstep(0.7, 2.4, in.world.y);
        float2 wide = float2(in.uv.x * 0.21 - in.uv.y * 0.11, in.uv.x * 0.11 + in.uv.y * 0.21);
        float sandy = saturate(shore * (1 - path) + 0.25 * noise(in.world.xz * 0.07));
        float3 near_ = mix(grain(albedoMap, in.uv, 0), grain(albedoMap, in.uv, 1), sandy);
        float3 far_ = mix(grain(albedoMap, wide, 0), grain(albedoMap, wide, 1), sandy);
        albedo = mix(in.color, float3(0.40, 0.27, 0.155), path * 0.72) * mix(near_, far_, 0.38);
        detail = mix(detailMap.sample(repeatSampler, in.uv, 0), detailMap.sample(repeatSampler, in.uv, 1), sandy);
        // Wet sand at the waterline.
        float wet = 1 - smoothstep(0.02, 0.24, in.world.y);
        albedo *= mix(1.0, 0.58, wet);
        detail.a = mix(detail.a, 0.32, wet * 0.8);
    } else {
        albedo = in.color * grain(albedoMap, in.uv, surface);
        detail = detailMap.sample(repeatSampler, in.uv, surface);
    }
    float3 bent = bend(n, in.world, in.uv, detail.xyz * 2 - 1);
    float light = dot(n, f.sun.xyz) > 0 ? sunlight(in.world, n, f, shadowMap) : 0;
    return float4(withFog(shade(albedo, detail.a, bent, v, light, f), in.world, f), 1);
}

// MARK: Hero

vertex Varyings skinnedVertex(uint id [[vertex_id]], const device SkinnedVertex *v [[buffer(0)]], constant Frame &f [[buffer(1)]],
                              const device float4x4 *model [[buffer(2)]], const device float4x4 *joints [[buffer(4)]]) {
    Varyings out;
    float4x4 m = model[0] * skin(v[id], joints);
    float4 world = m * float4(float3(v[id].position), 1);
    out.position = f.viewProjection * world;
    out.world = world.xyz;
    out.normal = (m * float4(float3(v[id].normal), 0)).xyz;
    out.uv = float2(v[id].uv);
    out.color = 1;
    out.surface = 0;
    return out;
}

fragment float4 heroFragment(Varyings in [[stage_in]], constant Frame &f [[buffer(1)]], texture2d<float> baseColor [[texture(0)]],
                             texture2d<float> normalMap [[texture(1)]], depth2d_array<float> shadowMap [[texture(2)]],
                             texture2d<float> roughnessMap [[texture(3)]]) {
    float3 n = normalize(in.normal), v = normalize(f.eye.xyz - in.world);
    float3 albedo = baseColor.sample(repeatSampler, in.uv).rgb;
    float3 bent = bend(n, in.world, in.uv, normalMap.sample(repeatSampler, in.uv).xyz * 2 - 1);
    float roughness = max(roughnessMap.sample(repeatSampler, in.uv).g, 0.35);
    return float4(withFog(shade(albedo, roughness, bent, v, sunlight(in.world, n, f, shadowMap), f), in.world, f), 1);
}

// MARK: Lake

struct LakeVaryings {
    float4 position [[position]];
    float3 world;
};

static float groundAt(float2 p, constant Frame &f, texture2d<float> heights) {
    float n = f.groundLight.w;
    float2 uv = (p / f.skyLight.w + 0.5) * (n - 1) / n + 0.5 / n;
    return all(uv > 0) && all(uv < 1) ? heights.sample(clampSampler, uv, level(0)).r : -6;
}

/// Same swell as lakeElevation() in GTACore, so a swimmer rides the drawn surface.
static float lakeElevation(float2 p, float t, float depth) {
    float swell = 0.028 * sin(0.54 * p.x + 0.21 * p.y - 1.1 * t) + 0.017 * sin(-0.29 * p.x + 0.41 * p.y - 0.77 * t);
    return swell * (0.39 + 0.61 * smoothstep(0.0, 1.0, (depth + 0.08) / 0.163));
}

vertex LakeVaryings lakeVertex(uint id [[vertex_id]], const device float2 *grid [[buffer(0)]], constant Frame &f [[buffer(1)]],
                               texture2d<float> heights [[texture(0)]]) {
    LakeVaryings out;
    float2 p = floor(f.eye.xz) + grid[id];
    out.world = float3(p.x, lakeElevation(p, f.eye.w, -groundAt(p, f, heights)), p.y);
    out.position = f.viewProjection * float4(out.world, 1);
    return out;
}

static float ripples(float2 p, float t) {
    return 0.55 * noise(p * 0.9 + float2(0.32, 0.21) * t) + 0.3 * noise(p * 2.3 - float2(0.27, 0.41) * t)
         + 0.15 * noise(p * 5.7 + float2(-0.6, 0.35) * t);
}

fragment float4 lakeFragment(LakeVaryings in [[stage_in]], constant Frame &f [[buffer(1)]], texture2d<float> heights [[texture(0)]],
                             depth2d_array<float> shadowMap [[texture(2)]]) {
    float2 p = in.world.xz;
    float t = f.eye.w, depth = max(0.0, in.world.y - groundAt(p, f, heights));
    float3 toEye = f.eye.xyz - in.world;
    float range = length(toEye);
    float3 v = toEye / range;
    float c1 = cos(0.54 * p.x + 0.21 * p.y - 1.1 * t), c2 = cos(-0.29 * p.x + 0.41 * p.y - 0.77 * t);
    float2 slope = 0.028 * c1 * float2(0.54, 0.21) + 0.017 * c2 * float2(-0.29, 0.41);
    const float e = 0.09;
    float r0 = ripples(p, t);
    float2 fine = float2(ripples(p + float2(e, 0), t) - r0, ripples(p + float2(0, e), t) - r0) / e;
    slope += fine * 0.085 / (1 + range * 0.018);
    float3 n = normalize(float3(-slope.x, 1, -slope.y));
    float nv = max(dot(n, v), 0.03), fresnel = 0.02 + 0.98 * pow(1 - nv, 5);
    float light = sunlight(in.world, float3(0, 1, 0), f, shadowMap);

    const float3 shallow = float3(0.040, 0.188, 0.150), middle = float3(0.008, 0.058, 0.089), deep = float3(0.006, 0.030, 0.056);
    float3 body = mix(mix(shallow, middle, smoothstep(0.2, 2.6, depth)), deep, smoothstep(2.0, 9.0, depth));
    body *= (f.sunColor.rgb * f.sun.y * light + f.skyLight.rgb) / M_PI_F * 1.5;
    float3 bounce = reflect(-v, n);
    bounce.y = abs(bounce.y);
    float3 color = mix(body, skyGradient(bounce, f), fresnel);
    color += f.sunColor.rgb * light * 1.8 * pow(saturate(dot(bounce, f.sun.xyz)), 420);

    float wash = depth + 0.05 * sin(1.3 * t + 0.35 * p.x - 0.22 * p.y);
    float foam = (1 - smoothstep(0.03, 0.26, wash)) * smoothstep(0.36, 0.72, noise(p * 4.1 + 0.4 * t) * 0.6 + noise(p * 11.0 - 0.3 * t) * 0.5);
    color = mix(color, float3(0.68, 0.76, 0.68) * (0.35 + 0.65 * light), foam * 0.8);
    float alpha = max(max(1 - exp(-2 * depth / max(nv, 0.25)), fresnel), foam * 0.8) * smoothstep(0.0, 0.03, depth);
    return float4(withFog(color, in.world, f), alpha);
}

// MARK: Sky

struct ScreenVaryings {
    float4 position [[position]];
    float2 uv;
};

vertex ScreenVaryings screenVertex(uint id [[vertex_id]]) {
    ScreenVaryings out;
    float2 p = float2(id == 1 ? 3 : -1, id == 2 ? 3 : -1);
    out.position = float4(p, 0, 1);
    out.uv = float2(p.x * 0.5 + 0.5, 0.5 - p.y * 0.5);
    return out;
}

fragment float4 skyFragment(ScreenVaryings in [[stage_in]], constant Frame &f [[buffer(1)]], texture2d<float> clouds [[texture(0)]]) {
    float2 p = float2(in.uv.x * 2 - 1, 1 - in.uv.y * 2);
    float3 d = normalize(f.forward.xyz + f.right.xyz * p.x + f.up.xyz * p.y);
    float3 base = skyGradient(d, f);
    float2 uv = float2(fract(atan2(d.z, d.x) / (2 * M_PI_F) + 0.44), acos(clamp(d.y, -1.0, 1.0)) / M_PI_F);
    float3 photo = clouds.sample(clampSampler, uv, level(0)).rgb;
    float3 color = mix(base, photo * 1.25, smoothstep(0.0, 0.16, d.y));
    return float4(mix(f.fog.rgb, color, smoothstep(-0.01, 0.07, d.y)), 1);
}

// MARK: Screen

/// ACES fit used by three.js, then the sRGB curve: the targets here are plain 8-bit.
fragment float4 toneFragment(ScreenVaryings in [[stage_in]], texture2d<float> scene [[texture(0)]]) {
    const float3x3 toFilm = float3x3(float3(0.59719, 0.07600, 0.02840), float3(0.35458, 0.90834, 0.13383), float3(0.04823, 0.01566, 0.83777));
    const float3x3 toScreen = float3x3(float3(1.60475, -0.10208, -0.00327), float3(-0.53108, 1.10813, -0.07276), float3(-0.07367, -0.00605, 1.07602));
    float3 c = toFilm * (scene.sample(clampSampler, in.uv).rgb * 1.08 / 0.6);
    c = (c * (c + 0.0245786) - 0.000090537) / (c * (0.983729 * c + 0.4329510) + 0.238081);
    c = saturate(toScreen * c);
    c = select(1.055 * pow(c, 1 / 2.4) - 0.055, c * 12.92, c <= 0.0031308);
    return float4(c + (hash(in.position.xy) - 0.5) / 255, 1);
}

fragment float4 copyFragment(ScreenVaryings in [[stage_in]], texture2d<float> image [[texture(0)]]) {
    return float4(image.sample(clampSampler, in.uv).rgb, 1);
}
