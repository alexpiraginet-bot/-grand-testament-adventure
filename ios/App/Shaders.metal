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
    float4 fog;          // rgb, 1 when the mirror of the lake was drawn
    float4 right;        // camera right, scaled to the edge of the view; x of the hero
    float4 up;           // camera up, scaled to the edge of the view; z of the hero
    float4 forward;      // camera forward; multiplier of the scenery distances
    float4 soil;         // north-west corner of the map of worn soil, width and depth
    float4 cover;        // where the hero stepped a moment ago, range of the plants and of the dry pieces
    float4 rings[4];     // where the water was touched, when and how hard
    float4 sky;          // how much of the morning, sunset and night skies
    float4 lamp;         // the fire of the room he is in, and its strength
    float4 glow;         // lamps of the doors, their light on the walls, lamps of the piers
    float4 water;        // tint of the lake far away, 1 when this level draws its mirror
    float4 origin;       // where the matrices above are built around; 1 when the region is open
    float4 roads;        // metres and number of the squares of the map of the roads on each side, texels of a page without and with its margin
};

/// At ten kilometres from the village a float has steps of one millimetre. Both matrices start at `origin`, near the eye.
static float4 seen(float3 world, constant Frame &f) { return f.viewProjection * float4(world - f.origin.xyz, 1); }
static float4 sunSide(float3 world, uint cascade, constant Frame &f) { return f.shadow[cascade] * float4(world - f.origin.xyz, 1); }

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
constexpr sampler smoothClampSampler(filter::linear, mip_filter::linear, address::clamp_to_edge, max_anisotropy(4));
constexpr sampler shadowSampler(filter::linear, address::clamp_to_edge, compare_func::less_equal);

constant bool cutout [[function_constant(0)]];
/// The scene seen from under the lake, for its reflection: nothing below the water, and simpler light.
constant bool mirrored [[function_constant(1)]];

// MARK: Light

static float sunlight(float3 world, float3 normal, constant Frame &f, depth2d_array<float> map, bool simple = false) {
    const float halves[2] = { 24.0, 110.0 };
    for (uint c = 0; c < 2; c++) {
        float texel = 2 * halves[c] / f.sun.w;
        float4 p = sunSide(world + normal * texel * 1.8, c, f);
        float edge = max(abs(p.x), abs(p.y));
        if (edge > 0.97 || p.z <= 0 || p.z >= 1) continue;
        float2 uv = float2(p.x * 0.5 + 0.5, 0.5 - p.y * 0.5);
        int taps = simple ? 1 : int(f.sunColor.w);
        float sum = 0, start = -0.5 * float(taps - 1);
        for (int j = 0; j < taps; j++)
            for (int i = 0; i < taps; i++)
                sum += map.sample_compare(shadowSampler, uv + float2(start + i, start + j) / f.sun.w, c, p.z - 0.0004);
        float lit = sum / float(taps * taps);
        return c == 0 ? lit : mix(lit, 1.0, smoothstep(0.82, 0.97, edge));
    }
    return 1;
}

static float3 shade(float3 albedo, float roughness, float3 n, float3 v, float light, constant Frame &f, float open = 1, float2 mirrorLike = float2(0.04, 1)) {
    float3 l = f.sun.xyz, h = normalize(l + v);
    float nl = saturate(dot(n, l)), nv = max(dot(n, v), 0.02), nh = saturate(dot(n, h)), vh = saturate(dot(v, h));
    float a = max(roughness * roughness, 0.03), a2 = a * a;
    float d = nh * nh * (a2 - 1) + 1;
    float k = a * 0.5;
    float specular = a2 / (M_PI_F * d * d) / (4 * (nl * (1 - k) + k) * (nv * (1 - k) + k)) * mix(mirrorLike.x, mirrorLike.y, pow(1 - vh, 5));
    float3 hemisphere = mix(f.groundLight.rgb, f.skyLight.rgb, n.y * 0.5 + 0.5);
    return albedo / M_PI_F * (f.sunColor.rgb * nl * light + hemisphere * open) + f.sunColor.rgb * nl * light * specular;
}

/// The fire of the room, as the point light of src/village-furnishings.ts: nothing beyond 4.6 m.
static float3 hearth(float3 albedo, float3 n, float3 world, constant Frame &f) {
    if (f.lamp.w <= 0) return 0;
    float3 l = f.lamp.xyz - world;
    float d = max(length(l), 0.1), fade = saturate(1 - pow(d / 4.6f, 4.0f));
    return albedo / M_PI_F * float3(1, 0.3712, 0.0823) * (f.lamp.w * saturate(dot(n, l / d)) * pow(d, -1.83f) * fade * fade);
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

constexpr sampler skySampler(filter::linear, mip_filter::linear, s_address::repeat, t_address::clamp_to_edge);

/// The light that the film curve of `toneFragment` turns into this colour: the photographed skies are already as they
/// should be seen.
static float3 beforeFilm(float3 c) {
    const float3x3 fromScreen = float3x3(float3(0.64304, 0.05927, 0.00596), float3(0.31119, 0.93144, 0.06393), float3(0.04578, 0.00929, 0.93012));
    const float3x3 fromFilm = float3x3(float3(1.76474, -0.14703, -0.03634), float3(-0.67578, 1.16025, -0.16244), float3(-0.08896, -0.01322, 1.19877));
    float3 y = clamp(fromScreen * min(c, 0.96), 0.0, 0.97), a = 1 - 0.983729 * y, b = 0.0245786 - 0.4329510 * y;
    float3 x = (sqrt(max(b * b + 4 * a * (0.000090537 + 0.238081 * y), 0.0)) - b) / (2 * a);
    return max(fromFilm * x, 0.0) * (0.6 / 1.08);
}

/// `panoramicSky` of src/harbor-sky.ts: three skies in one picture, night below, each turned so that its own light
/// stands where the scene is lit from.
static float3 skyColor(float3 d, constant Frame &f, texture2d<float> atlas, float softness, bool stars) {
    const float3 noon = normalize(float3(0.68, 0.86, 0.45)), dusk = normalize(float3(-0.88, 0.231, 0.33)), moonward = normalize(float3(0.58, 0.234, 0.71));
    const float turn = 2 * M_PI_F;
    float y = saturate(d.y), edge = pow(1 - y, 7), u = atan2(d.z, -d.x) / turn;
    float latitude = clamp(asin(clamp(d.y, -1.0, 1.0)) * 2 / M_PI_F, 0.004, 0.996);
    float3 color = 0;
    if (f.sky.x > 0.002) {
        float2 at = float2(u + 0.1 + atan2(noon.z, noon.x) / turn, 1 - (latitude + 2) / 3);
        float3 day = atlas.sample(skySampler, at, level(softness)).rgb;
        color += f.sky.x * (mix(pow(day, 1.14) * float3(0.975, 1, 1.03), float3(0.49, 0.59, 0.68), edge * 0.13)
                            + float3(0.092, 0.076, 0.047) * pow(saturate(dot(d, noon)), 86));
    }
    if (f.sky.y > 0.002) {
        float2 at = float2(u + 0.107 + atan2(dusk.z, dusk.x) / turn, 1 - (latitude + 1) / 3);
        float3 low = atlas.sample(skySampler, at, level(softness)).rgb;
        float sun = saturate(dot(d, dusk));
        color += f.sky.y * (low * mix(float3(1.22, 0.62, 0.41), float3(0.77, 0.55, 0.81), smoothstep(0.07, 0.83, y))
                            + float3(1, 0.365, 0.085) * (pow(sun, 8) * 0.24 + pow(sun, 105) * 0.36) + float3(0.72, 0.28, 0.06) * edge * 0.27
                            + float3(1, 0.63, 0.29) * pow(sun, 2800) * 0.32 + float3(1, 0.84, 0.64) * smoothstep(0.99998, 0.999995, sun));
    }
    if (f.sky.z > 0.002) {
        float2 at = float2(u + 0.1 + atan2(moonward.z, moonward.x) / turn, 1 - latitude / 3);
        float3 night = atlas.sample(skySampler, at, level(softness)).rgb;
        float moon = saturate(dot(d, moonward));
        float shine = pow(moon, 376) * 0.108 + pow(moon, 2180) * 0.052 + smoothstep(0.99998, 0.999995, moon) * 0.86;
        if (stars) shine += max(night.r - atlas.sample(skySampler, at, level(softness + 1.85)).r - 0.002f, 0.0f) * (1 - smoothstep(0.94, 0.993, moon)) * smoothstep(0.11, 0.54, y);
        color += f.sky.z * (night * float3(0.063, 0.092, 0.155) + float3(0.77, 0.85, 0.97) * shine);
    }
    return beforeFilm(color);
}

// MARK: Depth of the sun

static float4x4 skin(SkinnedVertex v, const device float4x4 *joints) {
    return joints[v.joints[0]] * v.weights[0] + joints[v.joints[1]] * v.weights[1]
         + joints[v.joints[2]] * v.weights[2] + joints[v.joints[3]] * v.weights[3];
}

vertex float4 skinnedShadow(uint id [[vertex_id]], const device SkinnedVertex *v [[buffer(0)]], constant Frame &f [[buffer(1)]],
                            const device float4x4 *model [[buffer(2)]], constant uint &cascade [[buffer(6)]],
                            const device float4x4 *joints [[buffer(4)]]) {
    return sunSide((model[0] * (skin(v[id], joints) * float4(float3(v[id].position), 1))).xyz, cascade, f);
}

// MARK: Terrain, houses and doors

vertex Varyings staticVertex(uint id [[vertex_id]], uint instance [[instance_id]], const device StaticVertex *v [[buffer(0)]],
                             constant Frame &f [[buffer(1)]], const device float4x4 *model [[buffer(2)]]) {
    Varyings out;
    float4 world = model[instance] * float4(float3(v[id].position), 1);
    out.position = seen(world.xyz, f);
    out.world = world.xyz;
    out.normal = (model[instance] * float4(float3(v[id].normal), 0)).xyz;
    out.uv = float2(v[id].uv);
    out.color = float3(v[id].color);
    out.surface = v[id].surface;
    return out;
}

static float luminance(float3 c) { return dot(c, float3(0.2126, 0.7152, 0.0722)); }

/// The hills around the village while the region is closed.
fragment float4 distantFragment(Varyings in [[stage_in]], constant Frame &f [[buffer(1)]]) {
    if (mirrored && in.world.y < -0.01) discard_fragment();
    float half_ = f.skyLight.w * 0.5 - 1;
    if (abs(in.world.x) < half_ && abs(in.world.z) < half_) discard_fragment();
    return float4(withFog(shade(in.color, 0.95, normalize(in.normal), normalize(f.eye.xyz - in.world), 1, f), in.world, f), 1);
}

/// `LandVertex` of GTACore/Galilee/GalileeLand.swift, for the village and for the region.
struct LandVertex {
    packed_float3 position;
    packed_float3 normal;
    packed_float2 uv;
    packed_float3 color;
    packed_float4 hill;      // colour of the slope seen from afar, and how much of it
    packed_float3 slide;     // rise towards the coarser shape, where it begins and ends
};

struct LandVaryings {
    float4 position [[position]];
    float3 world;
    float3 normal;
    float3 color;
    float4 hill;
};

vertex LandVaryings landVertex(uint id [[vertex_id]], const device LandVertex *v [[buffer(0)]], constant Frame &f [[buffer(1)]]) {
    LandVaryings out;
    out.world = float3(v[id].position);
    float3 slide = float3(v[id].slide);
    out.world.y += slide.x * smoothstep(slide.y, slide.z, distance(out.world.xz, f.eye.xz));
    out.position = seen(out.world, f);
    out.normal = float3(v[id].normal);
    out.color = float3(v[id].color);
    out.hill = float4(v[id].hill);
    return out;
}

/// How much road there is here: `roadMask` of src/galilee-land-surface.ts. The first picture says which page of the second one holds this square.
static float roadAt(float2 xz, constant Frame &f, texture2d<float> lookup, texture2d<float> coverage) {
    if (f.roads.x <= 0) return 0;
    float2 square = clamp((xz + 15360) / f.roads.x, 0.0, f.roads.y - 0.0001f);
    float2 page = round(lookup.read(uint2(square)).rg * 255);
    float2 texel = page * f.roads.w + fract(square) * f.roads.z + 2;
    return coverage.sample(clampSampler, texel / float(coverage.get_width()), level(0)).r;
}

/// The materials `ground-r16` of src/ground-surface.ts and `galilee-land-r17` of src/galilee-land-surface.ts: gravel far away, worn
/// soil in the village, sand at the lake, fields and rock on the hills, and the same roads over all of it.
fragment float4 landFragment(LandVaryings in [[stage_in]], constant Frame &f [[buffer(1)]],
                             texture2d_array<float> albedoMap [[texture(0)]], texture2d_array<float> detailMap [[texture(1)]],
                             depth2d_array<float> shadowMap [[texture(2)]], texture2d<float> soilMap [[texture(3)]],
                             texture2d<float> gravelMap [[texture(4)]], texture2d<float> gravelNormalMap [[texture(5)]],
                             texture2d<float> gravelRoughnessMap [[texture(6)]], texture2d<float> roadPages [[texture(7)]],
                             texture2d<float> roadMap [[texture(8)]]) {
    if (mirrored && in.world.y < -0.01) discard_fragment();
    float3 n = normalize(in.normal), v = normalize(f.eye.xyz - in.world);
    // The maps of the original start at the south; the rows of the files, at the north. So v is z here.
    float2 xz = in.world.xz;
    float2 wear = soilMap.sample(smoothClampSampler, (xz - f.soil.xy) / f.soil.zw).rg;
    float macro = saturate(luminance(gravelMap.sample(repeatSampler, xz / 27).rgb) * 2.2);
    float uneven = sin(dot(xz, float2(0.117, 0.083))) * 0.16 + sin(dot(xz, float2(0.47, -0.31)) + 1.7) * 0.095 + (macro - 0.5) * 0.35;
    float edge = 3.6 - wear.r * 4.8, path = 1 - smoothstep(-0.7, 0.25, edge + uneven), soil = saturate(wear.r * 255.0 / 127.0);
    float height = in.world.y + uneven * 0.12;
    float sand = 1 - smoothstep(0.15, 1.25, height), wet = 1 - smoothstep(-0.08, 0.25, height);

    float2 warp = float2(sin(dot(xz, float2(0.96, 0.37))), -sin(dot(xz, float2(-0.46, 0.79)))) * 0.096;
    float2 near_ = (xz + warp) / 2, stony = xz / 3.6;
    float4 dirtDetail = detailMap.sample(repeatSampler, near_, 0), sandDetail = detailMap.sample(repeatSampler, near_, 1);
    float3 dirt = albedoMap.sample(repeatSampler, near_, 0).rgb, beach = albedoMap.sample(repeatSampler, near_, 1).rgb;
    float3 photographed = gravelMap.sample(repeatSampler, stony).rgb, gravelNormal = gravelNormalMap.sample(repeatSampler, stony).rgb;
    float rough = gravelRoughnessMap.sample(repeatSampler, stony).r;
    float3 gravel = mix(float3(luminance(photographed)), photographed, 0.38);

    float shelter = wear.g, dust = smoothstep(0.055, 0.46, macro + uneven * 0.22);
    float margin = smoothstep(-0.72, 0.21, edge + uneven) * (1 - smoothstep(0.62, 2.12, edge));
    float chips = clamp(dust * 0.28 + margin * 0.31 + shelter * 0.38 + 0.10, 0.08, 0.79);
    float3 stone = gravel * float3(1.02, 1.06, 1.12);
    // The 8 x 8 level removes the colour that would repeat every two metres.
    float3 mean = albedoMap.sample(repeatSampler, near_, 0, level(log2(float(albedoMap.get_width()) / 8))).rgb;
    float3 clay = max(dirt + (float3(0.124, 0.084, 0.047) - mean) * 0.86, 0);
    float3 lane = clay * float3(1.24, 1.29, 1.39) * (dust * 0.26 + 0.91);
    float3 worn = mix(mix(clay * (dust * 0.3 + 0.83), stone, chips), mix(lane, stone, dust * 0.17), path);
    float3 dry = mix(gravel * float3(1.45, 1.42, 1.37) * in.color, worn, soil);
    beach *= smoothstep(0.018, 0.19, luminance(gravel)) * 0.17 + 0.944;
    float contact = shelter * (1 - sand);
    float3 albedo = mix(dry, beach, sand) * mix(1.0, 0.72, wet) * (macro * 0.12 + 0.94) * (1 - contact * 0.23);

    float embedded = mix(chips * 0.9 + 0.07, dust * 0.18 + 0.06, path);
    float3 relief = mix(mix(gravelNormal, mix(dirtDetail.rgb, gravelNormal, embedded), soil), mix(sandDetail.rgb, gravelNormal, (1 - wet) * 0.21), sand) * 2 - 1;
    relief.xy *= mix(mix(mix(0.65, mix(0.78, 0.54, path), soil), 0.36, sand), 0.12, wet);
    float3 east = normalize(float3(1, 0, 0) - n * n.x), north = cross(n, east);
    float3 bent = normalize(east * relief.x + north * relief.y + n * relief.z);

    float dirtRough = clamp(dirtDetail.a, 0.68, 0.98), sandRough = clamp(sandDetail.a, 0.72, 0.98);
    float dryRough = mix(rough * 0.2 + 0.8, clamp(dirtDetail.a, 0.78, 0.98), soil);
    float roughness = mix(mix(mix(mix(dryRough, rough * 0.16 + 0.78, chips * soil), dirtRough, path), sandRough, sand), mix(sandRough, 0.5, 0.55), wet);

    // Beyond the village: fields between the rocks, and the colour of the slope as the distance grows.
    float range = distance(xz, f.eye.xz), radius = max(abs(xz.x), abs(xz.y)), outside = smoothstep(0.0, 115.0, radius - f.skyLight.w * 0.5);
    float3 earth = max(dirt + (float3(0.124, 0.084, 0.047) - mean) * 0.87, 0);
    float mottling = clamp(gravelMap.sample(repeatSampler, float2(dot(xz, float2(0.88, 0.475)), dot(xz, float2(-0.475, 0.88))) / 34).r * 1.75 + 0.63, 0.65, 1.24);
    // Some of the height goes into the picture, so that it is not stretched on steep slopes; those along that direction use another one.
    float2 broad = xz - in.world.y * float2(3.02, 3.36);
    float singular = (1 - smoothstep(0.16, 0.77, abs(dot(n, float3(3.02, 1, 3.36))))) * outside;
    float pattern = mix(gravelMap.sample(repeatSampler, broad / 227).r, gravelMap.sample(repeatSampler, (xz + in.world.y * float2(1.51, 1.68)) / 173).r, singular);
    float wide = clamp(gravelMap.sample(repeatSampler, broad / 1480).r * 1.2 + 0.8, 0.74, 1.22);
    float3 slope = in.hill.rgb * clamp(pattern * 2.95 + 0.42, 0.48, 1.32);
    float far = smoothstep(151.97, 390.0, range), field = in.hill.a * outside;
    float3 base = mix(albedo, slope, far * in.hill.a * 0.75);
    float soft = (1 - smoothstep(0.12, 0.28, length(n.xz)) * 0.58) * 0.67;
    float3 fertile = mix(albedo, earth * float3(1.04, 0.99, 0.9), soft) * (in.hill.rgb * 2.25 + float3(0.67, 0.78, 0.86));
    fertile = mix(fertile, slope, smoothstep(14.0, 132.0, range) * 0.57) * mottling;
    float3 remote = mix(base, in.hill.rgb * wide, smoothstep(480.0, 2700.0, range) * 0.72);
    albedo = mix(base, mix(fertile, remote, far), field);
    float3 clods = dirtDetail.rgb * 2 - 1;
    bent = normalize(mix(bent, normalize(east * clods.x * 0.78 + north * clods.y * 0.78 + n * clods.z), soft * field));
    roughness = mix(roughness, clamp(dirtDetail.a, 0.65, 0.97), soft * field);

    float covered = roadAt(xz, f, roadPages, roadMap);
    float worn_ = saturate(covered + (mottling - 0.89) * covered * (1 - covered) * 1.8) * (1 - smoothstep(450.0, 990.0, range)) * smoothstep(0.25, 1.15, in.world.y);
    albedo = mix(albedo, earth * float3(1.73, 1.69, 1.62) * (mottling * 0.52 + 0.48), worn_ * 0.92);
    roughness = mix(roughness, 0.86, worn_);
    // The air between the hills. The haze of the village would hide them.
    float air = smoothstep(1100.0, 10800.0, range) * outside * 0.72 * f.origin.w;
    albedo = mix(albedo, float3(0.075, 0.124, 0.168) * wide, air);
    float haze = distance(in.world, f.eye.xyz) * (1 - 0.78 * smoothstep(0.0, 1550.0, radius - f.skyLight.w * 0.5));

    float light = dot(n, f.sun.xyz) > 0 ? sunlight(in.world, n, f, shadowMap, mirrored) : 0;
    float3 color = shade(albedo, roughness, bent, v, light, f, 1 - contact * 0.78) + hearth(albedo, bent, in.world, f);
    return float4(mix(color, f.fog.rgb, smoothstep(400.0, 16000.0, haze)), 1);
}

// MARK: Village baked from the web version (GTACore/Scenery.swift)

struct SceneryVertex {
    packed_ushort4 place;    // inside the box of the piece; strength of the wind
    packed_short2 normal;    // octahedral
    packed_uchar4 color;     // square root of the linear colour
    packed_float2 uv;
};

struct SceneryInstance {
    packed_float3 position;
    packed_uchar4 color;
    packed_short4 rotation;
    packed_half3 scale;
    ushort object;           // the loose object it belongs to, plus one
};

struct SceneryPiece {
    float4 low;              // corner of the box, strongest wind
    float4 size;             // size of the box, brightest colour
    float4 range;            // nearest and farthest distance, brightest instance colour
    uint4 kind;              // material, nothing, first vertex (the simulator leaves the base vertex out of `vertex_id`), hours in which it burns
};

struct SceneryMaterial {
    float4 color;            // opacity in w
    float4 emissive;         // alpha test in w
    float4 surface;          // roughness, metalness, strength of the normal map
    uint4 flags;             // 1 lit, 2 leaf, 4 repeats, 8 lies on another surface
};

struct SceneryVaryings {
    float4 position [[position]];
    float3 world;
    float3 normal;
    float2 uv;
    float3 color;
    uint material [[flat]];
};

static float3 octahedral(float2 e) {
    float3 n = float3(e, 1 - abs(e.x) - abs(e.y));
    if (n.z < 0) n.xy = (1 - abs(n.yx)) * select(float2(-1), float2(1), n.xy >= 0);
    return normalize(n);
}

static float3 turned(float3 p, float4 q) { return p + 2 * cross(q.xyz, cross(q.xyz, p) + q.w * p); }

static float3 decoded(packed_uchar4 c) {
    float3 v = float3(c[0], c[1], c[2]) / 255;
    return v * v;
}

/// Place of a vertex in the world, or nothing (all vertices at one point) outside the distances of the piece.
static float3 sceneryPlace(SceneryVertex v, SceneryInstance i, SceneryPiece piece, constant Frame &f, thread float3 &normal, thread bool &exists) {
    float4 place = float4(ushort4(v.place)) / 65535;
    float4 q = normalize(float4(short4(i.rotation)));
    float3 scale = float3(half3(i.scale)), at = float3(i.position);
    float3 p = turned((piece.low.xyz + piece.size.xyz * place.xyz) * scale, q) + at;
    normal = turned(octahedral(max(float2(short2(v.normal)) / 32767, -1)) / scale, q);
    float away = distance(at.xz, float2(f.right.w, f.up.w));
    exists = piece.range.w > 0 || (away >= piece.range.x * f.forward.w && away < piece.range.y * f.forward.w);
    float t = f.eye.w;
    if (piece.low.w > 0.0001) {
        // The gusts of src/grove.ts.
        float swell = sin(p.x * 0.27 + p.z * 0.31 + t * 1.34), wave = sin(p.x * 1.44 - p.z * 2.82 + t * 3.32);
        float gust = swell * 0.55 + wave * 0.29 + sin(p.x * 5.46 + p.z * 8.51 - t * 6.58) * 0.11 + 0.48;
        p += float3(gust, wave * 0.13, gust * 0.5 + wave * 0.25) * place.w * piece.low.w;
    }
    return p;
}

vertex SceneryVaryings sceneryVertex(uint id [[vertex_id]], uint instance [[instance_id]], const device SceneryVertex *v [[buffer(0)]],
                                     constant Frame &f [[buffer(1)]], const device SceneryInstance *instances [[buffer(2)]],
                                     const device SceneryPiece *pieces [[buffer(3)]], constant uint &index [[buffer(4)]],
                                     const device SceneryMaterial *materials [[buffer(5)]]) {
    SceneryPiece piece = pieces[index];
    SceneryVaryings out;
    bool exists;
    out.world = sceneryPlace(v[id + piece.kind.z], instances[instance], piece, f, out.normal, exists);
    out.position = exists ? seen(out.world, f) : float4(0, 0, -1, 1);
    out.uv = float2(v[id + piece.kind.z].uv);
    out.color = decoded(v[id + piece.kind.z].color) * piece.size.w * decoded(instances[instance].color) * piece.range.z;
    out.material = piece.kind.x;
    if (piece.kind.w > 0) {
        float burning = piece.kind.w == 1 ? f.glow.x : piece.kind.w == 2 ? f.glow.y : f.glow.z;
        out.color *= burning;
        if (burning < 0.002) out.position = float4(0, 0, -1, 1);
    }
    // Stains and contact shadows lie on another surface: a little closer, since depth is reversed.
    if (materials[piece.kind.x].flags.x & 8) out.position.z *= 1.0015;
    return out;
}

static float4 surfaceSample(texture2d<float> map, float2 uv, uint flags) {
    return flags & 4 ? map.sample(repeatSampler, uv) : map.sample(smoothClampSampler, uv);
}

fragment float4 sceneryFragment(SceneryVaryings in [[stage_in]], bool front [[front_facing]], constant Frame &f [[buffer(1)]],
                                const device SceneryMaterial *materials [[buffer(5)]], texture2d<float> colorMap [[texture(0)]],
                                texture2d<float> normalMap [[texture(1)]], depth2d_array<float> shadowMap [[texture(2)]],
                                texture2d<float> roughnessMap [[texture(3)]]) {
    if (mirrored && in.world.y < -0.01) discard_fragment();
    SceneryMaterial m = materials[in.material];
    uint flags = m.flags.x;
    float4 texel = surfaceSample(colorMap, in.uv, flags);
    float alpha = texel.a * m.color.a;
    if (cutout) {
        // One soft pixel at the edge of a leaf, shared among the samples of the pixel.
        alpha = saturate((texel.a - m.emissive.w) / max(fwidth(texel.a), 0.0001) + 0.5);
        if (alpha < 0.02) discard_fragment();
    }
    float3 albedo = texel.rgb * in.color * m.color.rgb;
    if (!(flags & 1)) return float4(withFog(albedo, in.world, f), alpha);
    float3 n = normalize(in.normal) * (front ? 1.0 : -1.0), v = normalize(f.eye.xyz - in.world);
    if (mirrored) {
        float light = dot(n, f.sun.xyz) > 0 ? sunlight(in.world, n, f, shadowMap, true) : 0;
        return float4(withFog(shade(albedo * (1 - m.surface.y), m.surface.x, n, v, light, f) + m.emissive.rgb, in.world, f), alpha);
    }
    float3 relief = (surfaceSample(normalMap, in.uv, flags).xyz * 2 - 1) * float3(m.surface.z, -m.surface.w, 1);
    float3 bent = bend(n, in.world, in.uv, relief);
    float roughness = clamp(surfaceSample(roughnessMap, in.uv, flags).g * m.surface.x, 0.05, 1.0);
    float facing = dot(n, f.sun.xyz);
    float light = facing > 0 ? sunlight(in.world, n, f, shadowMap) : 0;
    float3 color = shade(albedo * (1 - m.surface.y), roughness, bent, v, light, f) + m.emissive.rgb + hearth(albedo, bent, in.world, f);
    if (flags & 2) {
        // Daylight through the leaves.
        color += albedo * (max(-n.y, 0.0) * 0.17 + 0.045);
        if (facing <= 0) color += albedo * f.sunColor.rgb * 0.07 * -facing * sunlight(in.world, -n, f, shadowMap);
    }
    return float4(withFog(color, in.world, f), alpha);
}

struct SceneryShadow {
    float4 position [[position]];
    float2 uv;
    uint material [[flat]];
};

vertex SceneryShadow sceneryShadow(uint id [[vertex_id]], uint instance [[instance_id]], const device SceneryVertex *v [[buffer(0)]],
                                   constant Frame &f [[buffer(1)]], const device SceneryInstance *instances [[buffer(2)]],
                                   const device SceneryPiece *pieces [[buffer(3)]], constant uint &index [[buffer(4)]],
                                   constant uint &cascade [[buffer(6)]]) {
    SceneryPiece piece = pieces[index];
    SceneryShadow out;
    float3 normal;
    bool exists;
    float3 world = sceneryPlace(v[id + piece.kind.z], instances[instance], piece, f, normal, exists);
    out.position = exists ? sunSide(world, cascade, f) : float4(0, 0, -1, 1);
    out.uv = float2(v[id + piece.kind.z].uv);
    out.material = piece.kind.x;
    return out;
}

fragment void sceneryShadowCutout(SceneryShadow in [[stage_in]], const device SceneryMaterial *materials [[buffer(5)]],
                                  texture2d<float> colorMap [[texture(0)]]) {
    if (surfaceSample(colorMap, in.uv, materials[in.material].flags.x).a < materials[in.material].emissive.w) discard_fragment();
}

// MARK: Net (GTACore/Crafts/Fishing.swift)

struct CordSegment {
    packed_float3 a;
    float radius;
    packed_float3 b;
    packed_uchar4 color;     // square root of the linear colour
};

/// Corner of the thin prism around a segment: three flat sides of two triangles.
static float3 cordPlace(uint id, CordSegment c, thread float3 &normal) {
    const uint2 corners[6] = { uint2(0, 0), uint2(1, 0), uint2(1, 1), uint2(0, 0), uint2(1, 1), uint2(0, 1) };
    float3 a = float3(c.a), b = float3(c.b), along = normalize(b - a);
    float3 side = normalize(cross(along, abs(along.y) > 0.92f ? float3(1, 0, 0) : float3(0, 1, 0))), up = cross(side, along);
    uint face = id / 6;
    uint2 corner = corners[id % 6];
    float turn = float(face + corner.x) * 2.0943951f, middle = (float(face) + 0.5f) * 2.0943951f;
    normal = side * cos(middle) + up * sin(middle);
    return mix(a, b, float(corner.y)) + (side * cos(turn) + up * sin(turn)) * c.radius;
}

vertex Varyings cordVertex(uint id [[vertex_id]], uint instance [[instance_id]], const device CordSegment *cords [[buffer(0)]], constant Frame &f [[buffer(1)]]) {
    Varyings out;
    out.world = cordPlace(id, cords[instance], out.normal);
    out.position = seen(out.world, f);
    out.uv = 0;
    out.color = decoded(cords[instance].color);
    out.surface = 0;
    return out;
}

vertex float4 cordShadow(uint id [[vertex_id]], uint instance [[instance_id]], const device CordSegment *cords [[buffer(0)]],
                         constant Frame &f [[buffer(1)]], constant uint &cascade [[buffer(6)]]) {
    float3 normal;
    return sunSide(cordPlace(id, cords[instance], normal), cascade, f);
}

struct Ripple {
    packed_float3 at;
    float radius;
    float opacity, kind, pad[2];
};

struct RippleVaryings {
    float4 position [[position]];
    float3 world;
    float opacity [[flat]];
};

vertex RippleVaryings rippleVertex(uint id [[vertex_id]], uint instance [[instance_id]], constant Frame &f [[buffer(1)]], constant Ripple *rings [[buffer(2)]]) {
    const uint2 corners[6] = { uint2(0, 0), uint2(0, 1), uint2(1, 0), uint2(1, 0), uint2(0, 1), uint2(1, 1) };
    Ripple ring = rings[instance];
    uint2 corner = corners[id % 6];
    uint step = id / 6 + corner.x;
    // The edge trembles as in `splash` of src/harbor-fishing.ts, which numbers its points circle by circle.
    float uneven = 1 + 0.037f * sin(float(step + corner.y * 55) * 0.792f + ring.kind), angle = float(step) / 54 * 2 * M_PI_F;
    float r = ring.radius * uneven * (corner.y == 0 ? 0.948f : 1.0f);
    RippleVaryings out;
    out.world = float3(ring.at) + float3(cos(angle) * r, 0, -sin(angle) * r);
    out.position = seen(out.world, f);
    out.opacity = ring.opacity;
    return out;
}

fragment float4 rippleFragment(RippleVaryings in [[stage_in]], constant Frame &f [[buffer(1)]]) {
    return float4(withFog(float3(0.7157f, 0.8388f, 0.8308f), in.world, f), in.opacity);
}

// MARK: Foam of the boats (GTACore/Boats/BoatWater.swift)

struct WakeVertex {
    packed_float3 at;
    float strength;
    packed_float2 uv;
    float shade;             // darker towards the edges of a stroke
    float pad;
};

struct WakeVaryings {
    float4 position [[position]];
    float3 world;
    float2 uv;
    float strength, shade;
};

vertex WakeVaryings wakeVertex(uint id [[vertex_id]], const device WakeVertex *v [[buffer(0)]], constant Frame &f [[buffer(1)]]) {
    WakeVaryings out;
    out.world = float3(v[id].at);
    out.position = seen(out.world, f);
    out.uv = float2(v[id].uv);
    out.strength = v[id].strength;
    out.shade = v[id].shade;
    return out;
}

fragment float4 wakeFragment(WakeVaryings in [[stage_in]], constant Frame &f [[buffer(1)]], constant float4 &light [[buffer(2)]],
                             texture2d<float> foam [[texture(0)]]) {
    float4 texel = foam.sample(repeatSampler, in.uv);
    float alpha = texel.a * in.strength;
    if (alpha < 0.0039f) discard_fragment();
    return float4(withFog(texel.rgb * light.rgb * (1 - in.shade), in.world, f), alpha);
}

// MARK: Glow of the lamps (GTACore/Hearths.swift)

struct Halo {
    packed_float3 at;
    float pad;
    float size;
    float pad2[3];
    float4 look;             // 0 room, 1 pier; strength
};

struct HaloVaryings {
    float4 position [[position]];
    float2 uv;
    float2 look [[flat]];
};

vertex HaloVaryings haloVertex(uint id [[vertex_id]], uint instance [[instance_id]], constant Frame &f [[buffer(1)]], constant Halo *halos [[buffer(2)]]) {
    const float2 corners[6] = { float2(-1, -1), float2(1, -1), float2(-1, 1), float2(-1, 1), float2(1, -1), float2(1, 1) };
    HaloVaryings out;
    float2 q = corners[id] * halos[instance].size * 0.5;
    float3 at = float3(halos[instance].at) + normalize(f.right.xyz) * q.x + normalize(f.up.xyz) * q.y;
    out.position = seen(at, f);
    out.uv = corners[id];
    out.look = halos[instance].look.xy;
    return out;
}

fragment float4 haloFragment(HaloVaryings in [[stage_in]]) {
    float r = length(in.uv), soft = saturate(1 - r * r);
    if (in.look.x < 0.5) return float4(1, 0.4678, 0.0976, soft * soft * soft * in.look.y);
    return float4(1, 0.4452, 0.1356, max(exp(-r * 5) * 0.72f + exp(-r * r * 72) * 0.28f - 0.006f, 0.0f) * in.look.y);
}

// MARK: Ground cover (GTACore/GroundCover.swift)

struct CoverInstance {
    packed_float3 at;
    float heading;
    packed_float3 size;
    packed_float2 slope;
    packed_float3 color;
};

struct CoverVaryings {
    float4 position [[position]];
    float3 world;
    float3 normal;
    float3 color;
    float roughness [[flat]];
};

/// The base lies on the drawn triangle and the height stays upright. Plants sway, and bend away from the steps of the hero.
static float3 coverPlace(SceneryVertex v, CoverInstance i, SceneryPiece piece, bool plant, constant Frame &f, thread float3 &normal) {
    float4 place = float4(ushort4(v.place)) / 65535;
    float3 p = piece.low.xyz + piece.size.xyz * place.xyz, size = float3(i.size);
    float c = cos(i.heading), s = sin(i.heading);
    float2 slope = float2(i.slope);
    float3 x = size.x * float3(c, slope.x * c - slope.y * s, -s), y = float3(0, size.y, 0), z = size.z * float3(s, slope.x * s + slope.y * c, c);
    float3 n = octahedral(max(float2(short2(v.normal)) / 32767, -1));
    normal = normalize(cross(y, z) * n.x + cross(z, x) * n.y + cross(x, y) * n.z);
    float3 world = x * p.x + y * p.y + z * p.z + float3(i.at);
    float2 hero = float2(f.right.w, f.up.w), delta = world.xz - hero;
    float range = plant ? f.cover.z : f.cover.w;
    world.y -= smoothstep(range - (plant ? 3.2 : 2.7), range, length(delta)) * (plant ? 0.68 : 0.09);
    if (!plant) return world;
    float t = f.eye.w, swell = sin(world.x * 0.27 + world.z * 0.31 + t * 1.34), gust = sin(world.x * 1.44 - world.z * 2.82 + t * 3.32);
    float flex = swell * 0.55 + gust * 0.29 + 0.43;
    float3 wind = float3(flex, -0.13 * flex, flex * 0.49 + gust * 0.16);
    float2 swath = hero - f.cover.xy;
    float along = saturate(-dot(delta, swath) / (dot(swath, swath) + 0.018));
    float2 side = delta + swath * along;
    float pressure = (1 - smoothstep(0.061, 0.36, length(side))) * (1 - along * 0.68);
    float2 brush = side * 7.4 + swath * 0.94;
    world += (wind * (1 - pressure * 0.72) + float3(brush.x, 0, brush.y) * pressure) * place.w * piece.low.w;
    world.y -= max(p.y, 0.0) * 0.157 * pressure;
    return world;
}

vertex CoverVaryings coverVertex(uint id [[vertex_id]], uint instance [[instance_id]], const device SceneryVertex *v [[buffer(0)]],
                                 constant Frame &f [[buffer(1)]], const device CoverInstance *instances [[buffer(2)]],
                                 const device SceneryPiece *pieces [[buffer(3)]], constant uint2 &index [[buffer(4)]]) {
    CoverVaryings out;
    out.world = coverPlace(v[id + pieces[index.x].kind.z], instances[instance], pieces[index.x], index.y, f, out.normal);
    out.position = seen(out.world, f);
    out.color = decoded(v[id + pieces[index.x].kind.z].color) * pieces[index.x].size.w * float3(instances[instance].color);
    out.roughness = index.y ? 0.898 : 0.976;
    return out;
}

/// Trees, bushes and stones of the region (GTACore/Galilee/GalileeGrove.swift). Their place and size are final: they shrink by themselves
/// at the end of their range.
static float3 grovePlace(SceneryVertex v, CoverInstance i, SceneryPiece piece, constant Frame &f, thread float3 &normal) {
    float4 place = float4(ushort4(v.place)) / 65535;
    float3 p = piece.low.xyz + piece.size.xyz * place.xyz, size = float3(i.size);
    float c = cos(i.heading), s = sin(i.heading), t = f.eye.w;
    float2 slope = float2(i.slope);
    float3 x = size.x * float3(c, slope.x * c - slope.y * s, -s), y = float3(0, size.y, 0), z = size.z * float3(s, slope.x * s + slope.y * c, c);
    float3 n = octahedral(max(float2(short2(v.normal)) / 32767, -1));
    normal = normalize(cross(y, z) * n.x + cross(z, x) * n.y + cross(x, y) * n.z);
    float3 world = x * p.x + y * p.y + z * p.z + float3(i.at);
    if (piece.low.w > 0.0001) {
        float swell = sin(world.x * 0.27 + world.z * 0.31 + t * 1.34), wave = sin(world.x * 1.44 - world.z * 2.82 + t * 3.32);
        float gust = swell * 0.55 + wave * 0.29 + sin(world.x * 5.46 + world.z * 8.51 - t * 6.58) * 0.11 + 0.48;
        world += float3(gust, wave * 0.13, gust * 0.5 + wave * 0.25) * place.w * piece.low.w;
    }
    return world;
}

vertex SceneryVaryings groveVertex(uint id [[vertex_id]], uint instance [[instance_id]], const device SceneryVertex *v [[buffer(0)]],
                                   constant Frame &f [[buffer(1)]], const device CoverInstance *instances [[buffer(2)]],
                                   const device SceneryPiece *pieces [[buffer(3)]], constant uint &index [[buffer(4)]],
                                   const device SceneryMaterial *materials [[buffer(5)]]) {
    SceneryPiece piece = pieces[index];
    SceneryVaryings out;
    out.world = grovePlace(v[id + piece.kind.z], instances[instance], piece, f, out.normal);
    out.position = seen(out.world, f);
    out.uv = float2(v[id + piece.kind.z].uv);
    out.color = decoded(v[id + piece.kind.z].color) * piece.size.w * float3(instances[instance].color);
    out.material = piece.kind.x;
    if (materials[piece.kind.x].flags.x & 8) out.position.z *= 1.0015;
    return out;
}

vertex SceneryShadow groveShadow(uint id [[vertex_id]], uint instance [[instance_id]], const device SceneryVertex *v [[buffer(0)]],
                                 constant Frame &f [[buffer(1)]], const device CoverInstance *instances [[buffer(2)]],
                                 const device SceneryPiece *pieces [[buffer(3)]], constant uint &index [[buffer(4)]],
                                 constant uint &cascade [[buffer(6)]]) {
    SceneryPiece piece = pieces[index];
    SceneryShadow out;
    float3 normal;
    out.position = sunSide(grovePlace(v[id + piece.kind.z], instances[instance], piece, f, normal), cascade, f);
    out.uv = float2(v[id + piece.kind.z].uv);
    out.material = piece.kind.x;
    return out;
}

fragment float4 coverFragment(CoverVaryings in [[stage_in]], bool front [[front_facing]], constant Frame &f [[buffer(1)]],
                              depth2d_array<float> shadowMap [[texture(2)]]) {
    float3 n = normalize(in.normal) * (front ? 1.0 : -1.0), v = normalize(f.eye.xyz - in.world);
    float light = dot(n, f.sun.xyz) > 0 ? sunlight(in.world, n, f, shadowMap) : 0;
    return float4(withFog(shade(in.color, in.roughness, n, v, light, f), in.world, f), 1);
}

vertex float4 coverShadow(uint id [[vertex_id]], uint instance [[instance_id]], const device SceneryVertex *v [[buffer(0)]],
                          constant Frame &f [[buffer(1)]], const device CoverInstance *instances [[buffer(2)]],
                          const device SceneryPiece *pieces [[buffer(3)]], constant uint2 &index [[buffer(4)]], constant uint &cascade [[buffer(6)]]) {
    float3 normal;
    return sunSide(coverPlace(v[id + pieces[index.x].kind.z], instances[instance], pieces[index.x], index.y, f, normal), cascade, f);
}

struct ContactVaryings {
    float4 position [[position]];
    float2 uv;
    float strength;
};

/// The soft stain under each piece.
vertex ContactVaryings contactVertex(uint id [[vertex_id]], uint instance [[instance_id]], constant Frame &f [[buffer(1)]],
                                     const device CoverInstance *instances [[buffer(2)]], constant uint2 &index [[buffer(4)]]) {
    const float2 corners[6] = { float2(-1, -1), float2(-1, 1), float2(1, -1), float2(1, -1), float2(-1, 1), float2(1, 1) };
    CoverInstance i = instances[instance];
    float2 q = corners[id], size = float2(i.size[0], i.size[2]) * (index.x == 0 ? float2(0.162, 0.125) : index.y ? float2(0.349, 0.277) : float2(0.17, 0.103)) * 0.5;
    float c = cos(i.heading), s = sin(i.heading), a = q.x * size.x, b = q.y * size.y;
    float2 flat_ = float2(a * c + b * s, -a * s + b * c);
    float3 world = float3(i.at) + float3(flat_.x, dot(flat_, float2(i.slope)) + 0.004, flat_.y);
    ContactVaryings out;
    out.position = seen(world, f);
    out.position.z *= 1.0015;
    out.uv = q;
    float range = f.cover.w - 1.5;
    out.strength = 0.47 * (1 - smoothstep(range - 2, range, distance(world.xz, float2(f.right.w, f.up.w))));
    return out;
}

fragment float4 contactFragment(ContactVaryings in [[stage_in]]) {
    float r = saturate(1 - dot(in.uv, in.uv));
    return float4(0.0176, 0.0080, 0.0012, r * r * r * in.strength);
}

// MARK: Hero

static Varyings skinned(const device SkinnedVertex &v, constant Frame &f, const device float4x4 *model, const device float4x4 *joints) {
    Varyings out;
    float4x4 m = model[0] * skin(v, joints);
    float4 world = m * float4(float3(v.position), 1);
    out.position = seen(world.xyz, f);
    out.world = world.xyz;
    out.normal = (m * float4(float3(v.normal), 0)).xyz;
    out.uv = float2(v.uv);
    out.color = 1;
    out.surface = 0;
    return out;
}

vertex Varyings skinnedVertex(uint id [[vertex_id]], const device SkinnedVertex *v [[buffer(0)]], constant Frame &f [[buffer(1)]],
                              const device float4x4 *model [[buffer(2)]], const device float4x4 *joints [[buffer(4)]]) {
    return skinned(v[id], f, model, joints);
}

fragment float4 heroFragment(Varyings in [[stage_in]], constant Frame &f [[buffer(1)]], texture2d<float> baseColor [[texture(0)]],
                             texture2d<float> normalMap [[texture(1)]], depth2d_array<float> shadowMap [[texture(2)]],
                             texture2d<float> roughnessMap [[texture(3)]]) {
    if (mirrored && in.world.y < -0.01) discard_fragment();
    float3 n = normalize(in.normal), v = normalize(f.eye.xyz - in.world);
    float3 albedo = baseColor.sample(repeatSampler, in.uv).rgb;
    float3 bent = bend(n, in.world, in.uv, normalMap.sample(repeatSampler, in.uv).xyz * 2 - 1);
    float roughness = max(roughnessMap.sample(repeatSampler, in.uv).g, 0.35);
    return float4(withFog(shade(albedo, roughness, bent, v, sunlight(in.world, n, f, shadowMap), f) + hearth(albedo, bent, in.world, f), in.world, f), 1);
}

/// The blanket and the bridle of the donkey. `shade` darkens the picture in the folds.
vertex Varyings padVertex(uint id [[vertex_id]], const device SkinnedVertex *v [[buffer(0)]], constant Frame &f [[buffer(1)]],
                          const device float4x4 *model [[buffer(2)]], const device float4x4 *joints [[buffer(4)]], const device float *shade [[buffer(5)]]) {
    Varyings out = skinned(v[id], f, model, joints);
    out.color = shade[id];
    return out;
}

fragment float4 padFragment(Varyings in [[stage_in]], bool front [[front_facing]], constant Frame &f [[buffer(1)]], texture2d<float> picture [[texture(0)]],
                            depth2d_array<float> shadowMap [[texture(2)]]) {
    if (mirrored && in.world.y < -0.01) discard_fragment();
    float3 n = normalize(in.normal) * (front ? 1.0 : -1.0), v = normalize(f.eye.xyz - in.world);
    float3 albedo = picture.sample(repeatSampler, in.uv).rgb * in.color;
    float light = dot(n, f.sun.xyz) > 0 ? sunlight(in.world, n, f, shadowMap, mirrored) : 0;
    return float4(withFog(shade(albedo, 0.91, n, v, light, f) + hearth(albedo, n, in.world, f), in.world, f), 1);
}

// MARK: Well (GTACore/Well)

struct WellVertex {
    packed_float3 position;
    packed_char4 normal;
    packed_half4 color;      // linear, opacity in w
    packed_float2 uv;
};

static float3 wellNormal(WellVertex v) { return float3(v.normal[0], v.normal[1], v.normal[2]) / 127; }
static float4 wellColor(WellVertex v) { return float4(v.color[0], v.color[1], v.color[2], v.color[3]); }

vertex SceneryVaryings wellRopeVertex(uint id [[vertex_id]], const device WellVertex *v [[buffer(0)]], constant Frame &f [[buffer(1)]], constant uint &material [[buffer(4)]]) {
    SceneryVaryings out;
    out.world = float3(v[id].position);
    out.position = seen(out.world, f);
    out.normal = wellNormal(v[id]);
    out.uv = float2(v[id].uv);
    out.color = wellColor(v[id]).rgb;
    out.material = material;
    return out;
}

vertex float4 wellRopeShadow(uint id [[vertex_id]], const device WellVertex *v [[buffer(0)]], constant Frame &f [[buffer(1)]], constant uint &cascade [[buffer(6)]]) {
    return sunSide(float3(v[id].position), cascade, f);
}

struct WellWaterVaryings {
    float4 position [[position]];
    float3 world;
    float3 normal;
    float4 color;
};

vertex WellWaterVaryings wellWaterVertex(uint id [[vertex_id]], const device WellVertex *v [[buffer(0)]], constant Frame &f [[buffer(1)]]) {
    WellWaterVaryings out;
    out.world = float3(v[id].position);
    out.position = seen(out.world, f);
    out.normal = wellNormal(v[id]);
    out.color = wellColor(v[id]);
    return out;
}

/// Fresh water in the pail, in the flask and between them. The sky above gives its shine, since no mirror is drawn for it.
fragment float4 wellWaterFragment(WellWaterVaryings in [[stage_in]], bool front [[front_facing]], constant Frame &f [[buffer(1)]], depth2d_array<float> shadowMap [[texture(2)]]) {
    float3 n = normalize(in.normal) * (front ? 1.0 : -1.0), v = normalize(f.eye.xyz - in.world);
    float light = dot(n, f.sun.xyz) > 0 ? sunlight(in.world, n, f, shadowMap) : 0;
    float fresnel = 0.04 + 0.96 * pow(1 - saturate(dot(n, v)), 5), up = saturate(reflect(-v, n).y);
    float3 color = shade(in.color.rgb * 0.88, 0.13, n, v, light, f, 1, float2(0.05, 1)) + f.skyLight.rgb / M_PI_F * fresnel * up;
    return float4(withFog(color, in.world, f), saturate(in.color.a + fresnel * 0.3));
}

// MARK: Residents (GTACore/Townspeople.swift)

struct PersonVaryings {
    float4 position [[position]];
    float3 world;
    float3 normal;
    float2 uv;
    float3 dye;
    float roughness [[flat]];
    float fade [[flat]];
};

/// `joints` holds the 31 of the skeleton, then the place in the world, then the colour of the cloth and how much of him is seen.
vertex PersonVaryings personVertex(uint id [[vertex_id]], const device SkinnedVertex *v [[buffer(0)]], constant Frame &f [[buffer(1)]],
                                   const device float4x4 *joints [[buffer(4)]], const device float *strength [[buffer(5)]],
                                   constant float2 &part [[buffer(6)]]) {
    PersonVaryings out;
    float4x4 m = joints[31] * skin(v[id], joints);
    out.world = (m * float4(float3(v[id].position), 1)).xyz;
    out.position = seen(out.world, f);
    out.normal = (m * float4(float3(v[id].normal), 0)).xyz;
    out.uv = float2(v[id].uv[0], 1 - v[id].uv[1]);
    out.dye = part.y > 0 ? 1 + (joints[32][0].rgb - 1) * strength[id] : float3(1);
    out.roughness = part.x;
    out.fade = joints[32][0].w;
    return out;
}

fragment float4 personFragment(PersonVaryings in [[stage_in]], bool front [[front_facing]], constant Frame &f [[buffer(1)]],
                               texture2d<float> colorMap [[texture(0)]], texture2d<float> normalMap [[texture(1)]],
                               depth2d_array<float> shadowMap [[texture(2)]], texture2d<float> surfaceMap [[texture(3)]]) {
    if (mirrored && in.world.y < -0.01) discard_fragment();
    // Far away he comes into view grain by grain, shared among the samples of the pixel.
    float seen = 1;
    if (cutout) {
        seen = saturate(in.fade + (hash(floor(in.position.xy)) - 0.5) * 0.25);
        if (seen < 0.02) discard_fragment();
    }
    float3 n = normalize(in.normal) * (front ? 1.0 : -1.0), v = normalize(f.eye.xyz - in.world);
    float3 albedo = colorMap.sample(repeatSampler, in.uv).rgb * in.dye;
    float light = dot(n, f.sun.xyz) > 0 ? sunlight(in.world, n, f, shadowMap, mirrored) : 0;
    if (mirrored) return float4(withFog(shade(albedo, in.roughness, n, v, light, f), in.world, f), 1);
    float3 relief = (normalMap.sample(repeatSampler, in.uv).xyz * 2 - 1) * float3(0.34, -0.34, 1);
    float2 surface = surfaceMap.sample(repeatSampler, in.uv).rg;
    float3 bent = bend(n, in.world, in.uv, relief);
    return float4(withFog(shade(albedo, in.roughness * surface.g, bent, v, light, f, 1 + 0.42 * (surface.r - 1)) + hearth(albedo, bent, in.world, f), in.world, f), seen);
}

/// Baskets are stretched to the hands, so the normal turns with the inverse of each axis.
vertex Varyings basketVertex(uint id [[vertex_id]], uint instance [[instance_id]], const device StaticVertex *v [[buffer(0)]],
                             constant Frame &f [[buffer(1)]], const device float4x4 *model [[buffer(2)]]) {
    Varyings out;
    float4x4 m = model[instance];
    float3 n = float3(v[id].normal), x = m[0].xyz, y = m[1].xyz, z = m[2].xyz;
    out.world = (m * float4(float3(v[id].position), 1)).xyz;
    out.position = seen(out.world, f);
    out.normal = x * (n.x / dot(x, x)) + y * (n.y / dot(y, y)) + z * (n.z / dot(z, z));
    out.uv = 0;
    out.color = float3(v[id].color);
    out.surface = 0;
    return out;
}

fragment float4 basketFragment(Varyings in [[stage_in]], bool front [[front_facing]], constant Frame &f [[buffer(1)]],
                               depth2d_array<float> shadowMap [[texture(2)]]) {
    if (mirrored && in.world.y < -0.01) discard_fragment();
    float3 n = normalize(in.normal) * (front ? 1.0 : -1.0), v = normalize(f.eye.xyz - in.world);
    float light = dot(n, f.sun.xyz) > 0 ? sunlight(in.world, n, f, shadowMap, mirrored) : 0;
    return float4(withFog(shade(in.color, 0.91, n, v, light, f), in.world, f), 1);
}

vertex float4 staticShadow(uint id [[vertex_id]], uint instance [[instance_id]], const device StaticVertex *v [[buffer(0)]],
                           constant Frame &f [[buffer(1)]], const device float4x4 *model [[buffer(2)]], constant uint &cascade [[buffer(6)]]) {
    return sunSide((model[instance] * float4(float3(v[id].position), 1)).xyz, cascade, f);
}

// MARK: Lake

struct LakeVaryings {
    float4 position [[position]];
    float4 screen;
    float3 world;
};

/// Metres of the ground above the lake: the village every 12 m, the region every 24 m around it.
static float groundAt(float2 p, constant Frame &f, texture2d<float> heights, texture2d<float> region) {
    float n = f.groundLight.w;
    if (all(abs(p) < f.skyLight.w * 0.5)) return heights.sample(clampSampler, (p / f.skyLight.w + 0.5) * (n - 1) / n + 0.5 / n, level(0)).r;
    float m = float(region.get_width());
    float2 uv = (p / 30720 + 0.5) * (m - 1) / m + 0.5 / m;
    return f.origin.w > 0 && all(uv > 0) && all(uv < 1) ? region.sample(clampSampler, uv, level(0)).r : -6;
}

/// Same swell as lakeElevation() in GTACore, so a swimmer rides the drawn surface.
static float lakeElevation(float2 p, float t, float depth) {
    float swell = 0.028 * sin(0.54 * p.x + 0.21 * p.y - 1.1 * t) + 0.017 * sin(-0.29 * p.x + 0.41 * p.y - 0.77 * t);
    return swell * (0.39 + 0.61 * smoothstep(0.0, 1.0, (depth + 0.08) / 0.163));
}

vertex LakeVaryings lakeVertex(uint id [[vertex_id]], const device float2 *grid [[buffer(0)]], constant Frame &f [[buffer(1)]],
                               texture2d<float> heights [[texture(0)]], texture2d<float> region [[texture(5)]]) {
    LakeVaryings out;
    float2 p = floor(f.eye.xz) + grid[id];
    out.world = float3(p.x, lakeElevation(p, f.eye.w, -groundAt(p, f, heights, region)), p.y);
    out.position = seen(out.world, f);
    out.screen = out.position;
    return out;
}

/// The surface `lake-r17` of src/lake-surface.ts: two sets of ripples, foam at the edge, rings where it is touched, the
/// bed through the water and the shore on it.
fragment float4 lakeFragment(LakeVaryings in [[stage_in]], constant Frame &f [[buffer(1)]], texture2d<float> heights [[texture(0)]],
                             texture2d<float> waves [[texture(1)]], depth2d_array<float> shadowMap [[texture(2)]],
                             texture2d<float> mirror [[texture(3)]], texture2d<float> sky [[texture(4)]],
                             texture2d<float> region [[texture(5)]]) {
    float2 p = in.world.xz, uv = float2(p.x, -p.y);
    float t = f.eye.w, depth = in.world.y - groundAt(p, f, heights, region);
    float3 toEye = f.eye.xyz - in.world;
    float range = length(toEye);
    float3 v = toEye / range;
    float angle = saturate(v.y);

    float3 a = waves.sample(repeatSampler, uv / 18 + float2(t * 0.005, t * 0.0018)).xyz * 2 - 1;
    float2 fine = float2(uv.x * 0.61 + uv.y * 0.7924, uv.y * 0.61 - uv.x * 0.7924);
    float3 b = waves.sample(repeatSampler, fine / 4.6 + float2(t * -0.008, t * 0.0031)).xyz * 2 - 1;
    float2 crossed = float2(b.x * 0.61 - b.y * 0.7924, b.x * 0.7924 + b.y * 0.61), pulse = 0;
    float chop = a.x * 0.046 + b.y * 0.017, froth = 0;
    for (int i = 0; i < 4; i++) {
        float2 offset = p - f.rings[i].xy;
        float age = max(t - f.rings[i].z, 0.0), d = max(length(offset), 0.001), edge = d - (age * 1.29 + 0.06) + chop;
        float weight = (1 - smoothstep(0.0, 0.46, abs(edge))) * (1 - smoothstep(0.0, 1.16, age)) * f.rings[i].w, slope = cos(edge * 19) * weight;
        pulse += float2(offset.x, -offset.y) / d * slope * 0.48;
        froth += weight * abs(slope);
    }
    float3 local = normalize(float3(a.xy * 0.59 + crossed * 0.4 + pulse, 1)), n = float3(local.x, local.z, -local.y);

    float fresnel = 0.02 + 0.98 * pow(1 - angle, 5);
    const float3 shallow = float3(0.0395, 0.1878, 0.1500), middle = float3(0.0080, 0.0578, 0.0887), deep = float3(0.0060, 0.0296, 0.0561);
    float3 body = mix(mix(shallow, middle, smoothstep(0.13, 1.7, depth)), deep, smoothstep(1.7, 6.0, depth));
    float4 detail = waves.sample(repeatSampler, fine / 3.4 + float2(t * 0.022, t * -0.057));
    float2 grain = detail.xy * 2 - 1;
    float cloud = detail.a - 0.5, surge = sin(uv.x * 1.18 + uv.y * 0.37 + t * 0.97 + cloud * 0.71);
    float swash = depth + surge * 0.014 + cloud * 0.059 + grain.y * 0.009;
    float lace = smoothstep(-0.13, 0.94, sin(swash * 113 - t * 1.53 + cloud * 3));
    float foam = smoothstep(-0.006, 0.012, swash) * (1 - smoothstep(0.019, 0.087, swash)) * (lace + 0.26)
               * smoothstep(0.26, 0.66, detail.a + grain.y * 0.37 + b.x * 0.18);
    float trail = saturate(froth * 0.31 * smoothstep(0.0, 0.054, depth) + foam * 0.58);
    float lens = (1 - smoothstep(0.01, 0.13, abs(a.y + b.x + grain.y * 0.33))) * (1 - smoothstep(0.13, 1.4, depth)) * 0.28;
    float3 albedo = mix(body * (lens + 1), float3(0.6867, 0.7682, 0.6795), trail);
    float roughness = mix(0.11, 0.255, abs(b.x)) + trail * 0.46;
    // Light crosses more water at a grazing angle, at most 1.51 times the depth.
    float loss = 1 - exp2(max(depth, 0.0) * -2 / sqrt(angle * angle * 0.5625 + 0.4375));
    float opacity = saturate(mix(mix(0.055, 0.945, max(loss, smoothstep(-0.03, 1.36, depth))), 0.97, fresnel) * smoothstep(-0.008, 0.045, depth) + trail);

    float amount = (fresnel * 0.78 + 0.087) * (1 - trail);
    float3 bounce = reflect(-v, n);
    bounce.y = abs(bounce.y);
    float3 reflected = skyColor(bounce, f, sky, 2, false);
    if (f.fog.w > 0.5) {
        float2 at = float2(in.screen.x, -in.screen.y) / in.screen.w * 0.5 + 0.5 + local.xy * float2(0.042, -0.069) / (range * 0.031 + 1);
        reflected = mirror.sample(clampSampler, at).rgb;
    }
    // Far away the mirror gives way to the colour that the lake has at this hour.
    reflected = mix(reflected * float3(0.53, 0.65, 0.76), f.water.rgb, f.water.w * smoothstep(47.0, 144.0, range));
    float light = sunlight(in.world, float3(0, 1, 0), f, shadowMap);
    float3 color = shade(albedo * (1 - amount), roughness, n, v, light, f, 1, float2(0.0204 * 0.64, 0.64)) + reflected * amount;
    return float4(withFog(color, in.world, f), opacity);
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

fragment float4 skyFragment(ScreenVaryings in [[stage_in]], constant Frame &f [[buffer(1)]], texture2d<float> sky [[texture(0)]]) {
    float2 p = float2(in.uv.x * 2 - 1, 1 - in.uv.y * 2);
    float3 d = normalize(f.forward.xyz + f.right.xyz * p.x + f.up.xyz * p.y);
    return float4(mix(f.fog.rgb, skyColor(d, f, sky, 0, true), smoothstep(-0.012, 0.03, d.y)), 1);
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
