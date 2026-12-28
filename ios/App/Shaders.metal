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
    float4 sky;          // how much of the morning, sunset and night skies; height of the water that is mirrored
    float4 lamp;         // the fire of the room he is in, and its strength
    float4 glow;         // lamps of the doors, their light on the walls, lamps of the piers
    float4 water;        // tint of the lake far away, 1 when this level draws its mirror
    float4 origin;       // where the matrices above are built around; 1 when the region is open
    float4 roads;        // metres and number of the squares of the map of the roads on each side, texels of a page without and with its margin
    float4 air;          // how far plants and cloth bend, seconds of the wind, height of the waves, rain; 1, the time, 1 and 0 in the breeze
    float4 weather;      // clouds, wet ground, light of a flash; turn of the house below
    float4 roof;         // the slab over the rear rooms of the house where he is: middle and half sizes, or nothing
    float4 porch;        // the same for its porch
    float4 yard;         // the same for the whole house
    float4 eaves;        // height of the underside of both slabs, of the floor, and of the terrace
    float4 noon;         // where the bright spot of the day's sky stands; how far the hero sits on the ground
    float4 dusk;         // the same for the low sun; 1 when it is that of the morning
    float4 moon;         // the same for the night
    float4 doorway;      // where the light of the day enters the room he is in, and its strength
    float4 daylight;     // its colour
    float4 grace;        // the soft light over an act of care, and its strength
    float4 blaze;        // the nearest fire of wood of a scene, and its strength
    float4 edge;         // looks for what casts a shadow and samples of its edge, or 0 for one width everywhere; how much it widens per metre, the widest in metres
    float4 dust;         // looks for the sun on the way to each place, or 0 where the air shows none of it; how much thicker the air of a room is; 1 where light goes through cloth, leaves and hands; the height of the ground under him in w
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
    packed_ushort4 joints;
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
constexpr sampler casterSampler(filter::nearest, address::clamp_to_edge);

constant bool cutout [[function_constant(0)]];
/// The scene seen from under the lake, for its reflection: nothing below the water, and simpler light.
constant bool mirrored [[function_constant(1)]];
/// In the court of the Temple the photographed sky shines on stone and metal.
constant bool reflecting [[function_constant(2)]];
/// Whether the picture has contact shade.
constant bool shaded [[function_constant(3)]];

// MARK: Light

static float luminance(float3 c) { return dot(c, float3(0.2126, 0.7152, 0.0722)); }

static float hash(float2 p);
static float noise(float2 p);

/// The next of the points that fill a disc evenly from its middle: a turn by the golden angle.
static float2 turned(float2 way) { return float2(-0.7373688f * way.x - 0.6754903f * way.y, 0.6754903f * way.x - 0.7373688f * way.y); }

/// The shade in the near map. Its edge widens with the way from what casts it: sharp at the feet and at the foot of a wall, soft under palms and awnings,
/// and never so wide that a leaflet, a rope or a strip of sun loses its shape: as wide as the sun makes it.
/// Four neighbours look at four quarters of the same discs, and `evened` brings them together.
static float nearLight(float3 world, float3 normal, float2 pixel, constant Frame &f, depth2d_array<float> map) {
    const float side = 48, reach = 299;
    constant float4x4 &m = f.shadow[0];
    float texel = side / f.sun.w;
    float4 p = sunSide(world + normal * texel * 1.2f, 0, f);
    float2 uv = float2(p.x * 0.5f + 0.5f, 0.5f - p.y * 0.5f);
    // What it falls on is a plane, whose depth in the map changes along the discs.
    float facing = -reach * (m[0].z * normal.x + m[1].z * normal.y + m[2].z * normal.z);
    float2 lean = 0.5f * side * float2(m[0].x * normal.x + m[1].x * normal.y + m[2].x * normal.z, -(m[0].y * normal.x + m[1].y * normal.y + m[2].y * normal.z));
    lean *= smoothstep(0.02f, 0.12f, facing) / max(facing, 0.12f);
    float steep = length(lean);
    uint quarter = (uint(pixel.x) & 1) | (uint(pixel.y) & 1) << 1;
    float2 way = quarter == 0 ? float2(1, 0) : quarter == 1 ? float2(0, 1) : quarter == 2 ? float2(-1, 0) : float2(0, -1), first = way;
    float share = (float(quarter) + 0.5f) * 0.25f, found = 0, far = 0;
    int looks = int(f.edge.x), samples = int(f.edge.y);
    for (int i = 0; i < looks; i++, way = turned(way)) {
        float2 o = way * (sqrt((float(i) + share) / float(looks)) * f.edge.w);
        float over = (p.z - map.sample(casterSampler, uv + o / side, 0, level(0))) * reach + dot(lean, o) - 0.03f - 0.1f * f.edge.w * steep;
        if (over > 0) { found += 1; far += over; }
    }
    float wide = clamp(found > 0 ? far / found * f.edge.z : 0.0f, texel * 1.3f, f.edge.w), sum = 0;
    float z = p.z - (0.02f + 0.06f * wide * (1 + steep)) / reach;
    way = first;
    for (int i = 0; i < samples; i++, way = turned(way)) {
        float2 o = way * (sqrt((float(i) + share) / float(samples)) * wide);
        sum += map.sample_compare(shadowSampler, uv + o / side, 0, z + dot(lean, o) / reach);
    }
    return sum / float(samples);
}

/// The mean of four neighbours, each of which saw a quarter of the edge: no grain is left that could crawl when he walks. What is sharp stays sharp.
static float evened(float light, float2 pixel, constant Frame &f) {
    if (mirrored || f.edge.y < 1) return light;
    float2 other = 0.5f - 2 * fract(floor(pixel) * 0.5f);
    float across = dfdx(light), mean = light + across * other.x, down = dfdy(mean);
    return mix(mean + down * other.y, light, smoothstep(0.35f, 0.7f, abs(across) + abs(down)));
}

static float castLight(float3 world, float3 normal, float2 pixel, constant Frame &f, depth2d_array<float> map, bool simple) {
    const float halves[2] = { 24.0, 110.0 };
    for (uint c = 0; c < 2; c++) {
        float texel = 2 * halves[c] / f.sun.w;
        float4 p = sunSide(world + normal * texel * 1.8, c, f);
        float edge = max(abs(p.x), abs(p.y));
        if (edge > 0.97 || p.z <= 0 || p.z >= 1) continue;
        if (c == 0 && !simple && f.edge.y > 0) return nearLight(world, normal, pixel, f, map);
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

/// The sun that reaches a place: between broken clouds their shades cross the land with the wind.
static float sunlight(float3 world, float3 normal, float2 pixel, constant Frame &f, depth2d_array<float> map, bool simple = false) {
    float light = castLight(world, normal, pixel, f, map, simple);
    float broken = 4 * f.weather.x * (1 - f.weather.x);
    if (broken < 0.02 || light <= 0) return light;
    float2 p = world.xz - float2(0.894, 0.447) * f.air.y * 5.5;
    float shade = smoothstep(0.42, 0.62, noise(p * 0.0115) * 0.66 + noise(p * 0.031 + 7.3) * 0.34);
    return light * (1 - 0.78 * broken * shade);
}

/// Highlight of the sun: the part that comes back whatever the colour of the surface, and in y how much of it glances off.
static float2 highlight(float roughness, float3 n, float3 v, constant Frame &f) {
    float3 l = f.sun.xyz, h = normalize(l + v);
    float nl = saturate(dot(n, l)), nv = max(dot(n, v), 0.02), nh = saturate(dot(n, h)), vh = saturate(dot(v, h));
    float a = max(roughness * roughness, 0.03), a2 = a * a;
    float d = nh * nh * (a2 - 1) + 1;
    float k = a * 0.5;
    return float2(nl * a2 / (M_PI_F * d * d) / (4 * (nl * (1 - k) + k) * (nv * (1 - k) + k)), pow(1 - vh, 5));
}

static float3 diffuse(float3 albedo, float3 n, float light, constant Frame &f, float open = 1) {
    float3 hemisphere = mix(f.groundLight.rgb, f.skyLight.rgb, n.y * 0.5 + 0.5);
    return albedo / M_PI_F * (f.sunColor.rgb * saturate(dot(n, f.sun.xyz)) * light + hemisphere * open);
}

static float3 shadeDry(float3 albedo, float roughness, float3 n, float3 v, float light, constant Frame &f, float open = 1, float2 mirrorLike = float2(0.04, 1)) {
    float2 shine = highlight(roughness, n, v, f);
    return diffuse(albedo, n, light, f, open) + f.sunColor.rgb * light * shine.x * mix(mirrorLike.x, mirrorLike.y, shine.y);
}

/// The same in the rain: what looks up is dark and smooth, and shows the sky at a low angle. `open` keeps the rooms dry.
static bool within(float2 p, float4 box, constant Frame &f) {
    float c = cos(f.weather.w), s = sin(f.weather.w);
    float2 d = p - box.xy;
    return abs(c * d.x - s * d.y) < box.z && abs(s * d.x + c * d.y) < box.w;
}

/// Where no rain falls in the house he is in.
static bool underRoof(float3 p, constant Frame &f) {
    if (f.roof.z <= 0) return false;
    return (p.y < f.eaves.x && within(p.xz, f.roof, f)) || (p.y < f.eaves.y && within(p.xz, f.porch, f));
}

static float3 shade(float3 albedo, float roughness, float3 n, float3 v, float light, constant Frame &f, float open = 1, float2 mirrorLike = float2(0.04, 1)) {
    float soaked = f.weather.y * saturate(n.y * 1.3 + 0.22) * smoothstep(0.28, 0.72, open);
    if (soaked < 0.004) return shadeDry(albedo, roughness, n, v, light, f, open, mirrorLike);
    // Clods and tufts hide most of that light from each other: only a smooth surface mirrors the sky.
    float film = pow(1 - saturate(dot(n, v)), 5) * soaked * saturate(n.y) * (1 - 0.78 * smoothstep(0.35, 0.85, roughness));
    return shadeDry(albedo * (1 - 0.44 * soaked), mix(roughness, max(0.14f, roughness * 0.45f), soaked), n, v, light, f, open, mirrorLike) + f.skyLight.rgb / M_PI_F * film * 0.42;
}

/// The same for what may stand in a room, where the rain does not reach.
static float3 shadeIn(float3 at, float3 albedo, float roughness, float3 n, float3 v, float light, constant Frame &f, float open = 1) {
    return underRoof(at, f) ? shadeDry(albedo, roughness, n, v, light, f, open) : shade(albedo, roughness, n, v, light, f, open);
}

/// What the ground in the sun gives back to the side of a body that is turned away from it, so that a face against the light can be read.
static float3 bounced(float3 albedo, float3 n, constant Frame &f) {
    return albedo / M_PI_F * f.sunColor.rgb * float3(1.0, 0.86, 0.68) * (0.17 * f.sun.y * saturate(0.5 - 0.7 * dot(n, f.sun.xyz)));
}

/// What the open passage gives to the room behind it. It is wide, so its light also reaches a little around a corner.
static float3 throughDoor(float3 albedo, float3 n, float3 world, constant Frame &f) {
    if (f.doorway.w <= 0 || world.y > f.eaves.x || !within(world.xz, f.roof, f)) return 0;
    float3 l = f.doorway.xyz - world;
    float d = max(length(l), 0.6);
    return albedo / M_PI_F * f.daylight.rgb * (f.doorway.w * saturate(dot(n, l / d) * 0.7 + 0.3) * pow(d, -1.4f));
}

/// The fire of the room, as the point light of src/village-furnishings.ts: nothing beyond 4.6 m. A fire of wood (Hearths.blaze)
/// reaches the faces of those who stand around it.
static float3 flame(float4 fire, float reach, float3 albedo, float3 n, float3 world) {
    if (fire.w <= 0) return 0;
    float3 l = fire.xyz - world;
    float d = max(length(l), 0.1), fade = saturate(1 - pow(d / reach, 4.0f));
    return albedo / M_PI_F * float3(1, 0.3712, 0.0823) * (fire.w * saturate(dot(n, l / d)) * pow(d, -1.83f) * fade * fade);
}
/// The fire of the room and the soft light over an act of care. By day also the passage.
static float3 hearth(float3 albedo, float3 n, float3 world, constant Frame &f) {
    return throughDoor(albedo, n, world, f) + flame(f.lamp, 4.6f, albedo, n, world) + flame(f.grace, 4.6f, albedo, n, world) + flame(f.blaze, 13.0f, albedo, n, world);
}

/// The air of the lake: haze over the hills and, by day, the dust of the streets, which glows towards the sun.
static float3 throughAir(float3 color, float3 world, float far, constant Frame &f) {
    float3 ray = world - f.eye.xyz;
    float range = length(ray), glow = saturate(dot(ray, f.sun.xyz) / max(range, 0.01f) * 0.5f + 0.5f);
    float dust = 0.3f * f.sky.x * (1 - f.weather.x) * (1 - exp(-range * 0.0034f)) * (0.55f + 0.45f * glow);
    float3 seen = mix(color, f.fog.rgb * (1 + 0.5f * f.sky.x * (1 - f.weather.x) * glow * glow * (1 - far)), max(dust, far));
    // Rain hides the far shore.
    return mix(seen, f.fog.rgb, 1 - exp(-range * (0.0005f * f.weather.x * f.weather.x + 0.0034f * f.air.w)));
}

static float3 withFog(float3 color, float3 world, constant Frame &f) {
    return throughAir(color, world, smoothstep(400.0, 16000.0, distance(world, f.eye.xyz)), f);
}

/// Whether this is a number at all. The compiler may take that for granted, so the bits are asked.
static bool isNumber(float x) { return (as_type<uint>(x) & 0x7f800000u) != 0x7f800000u; }

/// Where a wall is seen exactly along its face, it runs beside the pixel to no place at all, and the product of two such steps is no number.
/// One pixel of that kind can blacken the whole picture.
static float3 near(float3 step) { return min(max(step, -100.0f), 100.0f); }
static float2 near(float2 step) { return min(max(step, -100.0f), 100.0f); }

/// Normal map frame from screen derivatives. The maps have green pointing to the top of the image.
static float3 bend(float3 n, float3 world, float2 uv, float3 map) {
    float3 dp1 = near(dfdx(world)), dp2 = -near(dfdy(world));
    float2 du1 = near(dfdx(uv)), du2 = -near(dfdy(uv));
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

/// Rings of the drops on still water: how much they tilt it.
static float2 drops(float2 p, float t) {
    float2 sum = 0;
    for (int k = 0; k < 2; k++) {
        float2 q = p * (k == 0 ? 5.5 : 8.7) + float(k) * 7.7, cell = floor(q);
        float clock = t * 1.7 + hash(cell + float(k) * 13.0) * 9, turn = floor(clock), age = clock - turn;
        float2 at = q - cell - 0.5 - (float2(hash(cell + turn * 0.37 + 5.3), hash(cell + turn * 0.61 + 9.1)) - 0.5) * 0.5;
        float r = length(at);
        sum += at / max(r, 0.01f) * (1 - smoothstep(0.0, 0.07, abs(r - age * 0.36))) * (1 - age);
    }
    return sum;
}

/// Clouds over the photographed sky, from the first ones to a closed cover. `fine` draws them; the light around needs only their colour.
static float3 clouded(float3 color, float3 d, constant Frame &f, bool fine) {
    float c = f.weather.x;
    if (c < 0.003) return color;
    float y = saturate(d.y), body = 0.5;
    float3 tone = f.sky.x * float3(0.62, 0.655, 0.70) + f.sky.y * float3(0.53, 0.44, 0.44) + f.sky.z * float3(0.045, 0.060, 0.095);
    if (fine) {
        float2 p = d.xz / (y + 0.17), drift = float2(0.894, 0.447) * f.air.y * 0.013;
        body = noise(p * 0.8 - drift) * 0.48 + noise(p * 1.9 - drift * 1.6 + 4.1) * 0.27 + noise(p * 4.3 - drift * 2.3 + 9.3) * 0.16 + noise(p * 9.7 - drift * 3.1 + 2.7) * 0.09;
    }
    tone *= mix(1.24, 0.70, smoothstep(0.28, 0.74, body)) * mix(1.06, 0.84, y) * (1 - 0.32 * f.air.w);
    tone += f.weather.z * float3(0.42, 0.45, 0.52) * (0.4 + body) * (f.sky.x + f.sky.y + 0.55 * f.sky.z);
    return mix(color, tone, smoothstep(0.80 - 0.92 * c, 1.02 - 0.72 * c, body));
}

constexpr sampler skySampler(filter::linear, mip_filter::linear, s_address::repeat, t_address::clamp_to_edge);

/// The light that the film curve of `toneFragment` turns into this colour: the photographed skies are already as they
/// should be seen.
static float3 beforeFilm(float3 c) {
    const float3x3 fromScreen = float3x3(float3(0.64304, 0.05927, 0.00596), float3(0.31119, 0.93144, 0.06393), float3(0.04578, 0.00929, 0.93012));
    const float3x3 fromFilm = float3x3(float3(1.76474, -0.14703, -0.03634), float3(-0.67578, 1.16025, -0.16244), float3(-0.08896, -0.01322, 1.19877));
    float3 y = clamp(fromScreen * min(c, 0.96), 0.0, 0.97), a = 1 - 0.983729 * y, b = 0.0245786 - 0.4329510 * y;
    float3 x = (sqrt(max(b * b + 4 * a * (0.000090537 + 0.238081 * y), 0.0)) - b) / (2 * a);
    return max(fromFilm * x, 0.0) * (0.6 / 1.16);
}

/// `panoramicSky` of src/harbor-sky.ts: three skies in one picture, night below, each turned so that its own light
/// stands where the scene is lit from.
static float3 skyColor(float3 d, constant Frame &f, texture2d<float> atlas, float softness, bool stars) {
    const float3 noon = f.noon.xyz, dusk = f.dusk.xyz, moonward = f.moon.xyz;
    const float turn = 2 * M_PI_F;
    float y = saturate(d.y), edge = pow(1 - y, 7), u = atan2(d.z, -d.x) / turn;
    float latitude = clamp(asin(clamp(d.y, -1.0, 1.0)) * 2 / M_PI_F, 0.004, 0.996);
    float3 color = 0;
    if (f.sky.x > 0.002) {
        float2 at = float2(u + 0.1 + atan2(noon.z, noon.x) / turn, 1 - (latitude + 2) / 3);
        float3 day = atlas.sample(skySampler, at, level(softness)).rgb;
        // Late in a summer day: a milky blue above, warm haze over the hills, and the glow around the sun.
        float toward = saturate(dot(d, noon));
        day = mix(float3(luminance(day)), day, 0.62) * mix(float3(1.0), float3(1.06, 0.99, 0.88), edge);
        color += f.sky.x * (mix(pow(day, 1.04), mix(float3(0.56, 0.64, 0.72), float3(0.87, 0.77, 0.64), edge), 0.14 + edge * 0.62)
                            + float3(0.17, 0.11, 0.05) * pow(toward, 7) + float3(0.13, 0.1, 0.06) * pow(toward, 86));
    }
    if (f.sky.y > 0.002) {
        float2 at = float2(u + 0.107 + atan2(dusk.z, dusk.x) / turn, 1 - (latitude + 1) / 3);
        float3 low = atlas.sample(skySampler, at, level(softness)).rgb;
        float sun = saturate(dot(d, dusk));
        float3 near = mix(float3(1.22, 0.62, 0.41), float3(1.14, 0.78, 0.62), f.dusk.w), high = mix(float3(0.77, 0.55, 0.81), float3(0.70, 0.70, 0.98), f.dusk.w);
        color += f.sky.y * (low * mix(near, high, smoothstep(0.07, 0.83, y))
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
    return beforeFilm(clouded(color, d, f, stars));
}

/// The sky of the court goes all around, turned by the angle in `sky.x`: `dome` of src/templo/main.ts.
static float3 aroundCourt(float3 d, constant Frame &f, texture2d<float> picture, float softness) {
    float c = cos(f.sky.x), s = sin(f.sky.x);
    float3 p = float3(d.x * c + d.z * s, d.y, d.z * c - d.x * s);
    return picture.sample(skySampler, float2(atan2(p.z, -p.x) / (2 * M_PI_F), acos(clamp(p.y, -1.0, 1.0)) / M_PI_F), level(softness)).rgb;
}

/// Stone and metal under that sky, which gives `sky.y` of its light. `metal` takes the colour from the light inside to the light it returns.
static float3 shadeCourt(float3 albedo, float metal, float roughness, float3 n, float3 v, float light, constant Frame &f, texture2d<float> around) {
    float3 own = mix(float3(0.04), albedo, metal);
    float2 shine = highlight(roughness, n, v, f);
    float3 color = diffuse(albedo * (1 - metal), n, light, f) + f.sunColor.rgb * light * shine.x * mix(own, float3(1), shine.y);
    // How much of the surroundings comes back at this angle, in the fit for phones that three.js uses too.
    float nv = saturate(dot(n, v));
    float4 r = roughness * float4(-1, -0.0275, -0.572, 0.022) + float4(1, 0.0425, 1.04, -0.04);
    float2 part = float2(-1.04, 1.04) * (min(r.x * r.x, exp2(-9.28 * nv)) * r.x + r.y) + r.zw;
    float softness = roughness * max(float(around.get_num_mip_levels()) - 3, 0.0f);
    return color + aroundCourt(reflect(-v, n), f, around, softness) * f.sky.y * (own * part.x + part.y);
}

// MARK: Depth of the sun

static float4x4 skin(SkinnedVertex v, const device float4x4 *joints) {
    return joints[v.joints[0]] * v.weights[0] + joints[v.joints[1]] * v.weights[1]
         + joints[v.joints[2]] * v.weights[2] + joints[v.joints[3]] * v.weights[3];
}

/// Who wears a robe has in the lowest row of his joints how high its hem is in the file, and how deep the wool lies in folds there, in metres.
struct Worn {
    float4x4 at;
    float fold, hem;
};
static Worn worn(SkinnedVertex v, const device float4x4 *joints) {
    Worn w;
    w.at = skin(v, joints);
    w.fold = w.at[0].w;
    w.hem = w.at[2].w;
    w.at[0].w = 0;
    w.at[2].w = 0;
    return w;
}

static float2 spun(float2 a, float2 b) { return float2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }

/// The folds of a skirt between its few joints, nine and fourteen around him: two that do not go together, so that no fold is like the next.
/// `a` is a way from the middle of him. Gives how far the cloth stands out and how that changes around him, both in depths of a fold.
static float2 waves(float2 a) {
    float2 b = spun(a, a), d = spun(b, b), h = spun(d, d);
    float2 nine = spun(spun(h, a), float2(0.45, 0.893)), more = spun(spun(spun(h, d), b), float2(-0.6, 0.8));
    return float2(0.6 * nine.x + 0.4 * more.x, -5.4 * nine.y - 5.6 * more.y);
}

/// How far a fold moves the cloth here, in metres. `lie` is the way from the middle of him, as long as the fold is deep beside its distance.
static float3 folded(SkinnedVertex v, Worn w, float3 normal, thread float2 &lie) {
    lie = 0;
    if (w.fold < 0.0002) return 0;
    float3 arm = (w.at * float4(v.position[0], 0, v.position[2], 0)).xyz;
    float wide = max(length(arm), 0.02f);
    float2 a = normalize(float2(v.position[0], v.position[2]) + 1e-5f);
    float3 out = arm / wide;
    lie = a * (w.fold / wide);
    // The lining lies three millimetres under the robe on other corners: with the fold it would come out between them.
    float lining = saturate(-2 * dot(normal, out) / max(length(normal), 1e-4f));
    return out * (w.fold * (waves(a).x + 0.35 - 0.35 * lining));
}

/// Matrices from one person of a crowd to the next (App/CrowdPainter.swift).
constant uint personStride = 40;

vertex float4 skinnedShadow(uint id [[vertex_id]], uint instance [[instance_id]], const device SkinnedVertex *v [[buffer(0)]], constant Frame &f [[buffer(1)]],
                            const device float4x4 *model [[buffer(2)]], constant uint &cascade [[buffer(6)]],
                            const device float4x4 *joints [[buffer(4)]]) {
    model += instance * personStride;
    joints += instance * personStride;
    Worn w = worn(v[id], joints);
    float3 normal = (w.at * float4(float3(v[id].normal), 0)).xyz;
    float2 lie;
    float3 place = (w.at * float4(float3(v[id].position), 1)).xyz + folded(v[id], w, normal, lie);
    return sunSide((model[0] * float4(place, 1)).xyz, cascade, f);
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


/// The hills around the village while the region is closed.
fragment float4 distantFragment(Varyings in [[stage_in]], constant Frame &f [[buffer(1)]]) {
    if (mirrored && in.world.y < f.sky.w - 0.01) discard_fragment();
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

/// How much road there is here, and in y how trodden the ground around the houses of a town: `roadMask` of src/galilee-land-surface.ts. The first picture says which page of the second one holds this square.
static float2 roadAt(float2 xz, constant Frame &f, texture2d<float> lookup, texture2d<float> coverage) {
    float half_ = f.roads.x * f.roads.y * 0.5;
    if (f.roads.x <= 0 || !all(abs(xz) <= half_)) return 0;
    float2 square = clamp((xz + half_) / f.roads.x, 0.0, f.roads.y - 0.0001f);
    float2 page = round(lookup.read(uint2(square)).rg * 255);
    float2 texel = page * f.roads.w + fract(square) * f.roads.z + (f.roads.w - f.roads.z) * 0.5f;
    return coverage.sample(clampSampler, texel / float(coverage.get_width()), level(0)).rg;
}

// The shingle of the beach (GTACore/Shore/PebbleTile.swift): stones that lie in the sand, more or less deep.
struct Shingle {
    float3 albedo, normal;
    float cover, open, lit;
};

/// Two layings of the same stones, turned against each other, so that the square does not repeat in sight.
static float2 stonesAt(float2 xz, bool second, float side) {
    return (second ? float2(xz.x * 0.8290 - xz.y * 0.5592, xz.x * 0.5592 + xz.y * 0.8290) + 0.96 : xz) / side;
}
static float stoneHeight(float2 xz, bool second, texture2d<float> stones, float lod, float2 tile) {
    return stones.sample(repeatSampler, stonesAt(xz, second, tile.x), level(lod)).a * tile.y;
}

/// `amount` 0 leaves only sand, 1 a bed of stones. `tile` is the side of the square and the height of its highest stone, in metres.
static Shingle shingle(float2 xz, float amount, float3 v, float range, constant Frame &f, texture2d<float> stones, texture2d<float> relief, float2 tile) {
    bool second = noise(xz * 0.31 + 7) > 0.5;
    float lod = max(0.0f, log2(max(length(fwidth(xz)), 0.0001f) / tile.x * float(stones.get_width())) - 0.4), tall = tile.y / 0.1;
    float sand = mix(0.088, -0.004, saturate(amount)) * tall;
    float2 at = xz;
    float h = stoneHeight(at, second, stones, lod, tile);
    if (range < 18 && !mirrored) {
        // Down along the view until it meets a stone or the sand between them.
        float2 slant = v.xz / max(v.y, 0.22);
        float up = 0.056 * tall, before = up, over = up;
        const int steps = 7;
        for (int i = 0; i <= steps; i++) {
            float now = up * (1 - float(i) / float(steps));
            float gap = sand + now - stoneHeight(xz + slant * now, second, stones, lod, tile);
            if (gap <= 0 || i == steps) {
                float k = gap <= 0 ? over / max(over - gap, 1e-5) : 1, hit = mix(before, now, k);
                at = xz + slant * hit;
                break;
            }
            before = now;
            over = gap;
        }
        h = stoneHeight(at, second, stones, lod, tile);
    }
    Shingle s;
    float2 uv = stonesAt(at, second, tile.x);
    float4 color = stones.sample(repeatSampler, uv, level(lod)), form = relief.sample(repeatSampler, uv, level(lod));
    s.cover = smoothstep(sand - 0.001 * tall, sand + 0.0045 * tall, h);
    float2 lean = form.xy * 2 - 1;
    if (second) lean = float2(lean.x * 0.8290 + lean.y * 0.5592, lean.y * 0.8290 - lean.x * 0.5592);
    s.normal = normalize(float3(lean.x, max(0.25, sqrt(saturate(1 - dot(lean, lean)))), lean.y));
    s.albedo = color.rgb;
    // Close to a stone the sand is darker too.
    s.open = mix(1.0, form.z, max(s.cover, saturate(amount * 1.4 - 0.2)));
    s.lit = 1;
    if (range < 26 && !mirrored) {
        float2 away = f.sun.xz / max(f.sun.y, 0.2);
        float base = max(h, sand);
        for (int i = 1; i <= 4; i++) {
            float rise = 0.0115 * tall * float(i);
            s.lit = min(s.lit, 1 - saturate((stoneHeight(at + away * rise, second, stones, lod, tile) - base - rise) / (0.009 * tall)));
        }
        s.lit = mix(s.lit, 1.0, smoothstep(17.0, 26.0, range));
    }
    return s;
}

// MARK: Photographed materials (ios/Materiais)

/// Metres across which each photograph was taken, and how strong its relief is, in the order of `Matter`.
constant float matterSpan[12] = { 2.0, 2.4, 3.0, 3.0, 2.4, 1.2, 2.4, 2.0, 3.0, 0.6, 1.2, 1.2 };
constant float matterRelief[12] = { 1.25, 0.8, 1.0, 1.1, 1.15, 1.0, 1.0, 1.0, 1.0, 0.8, 1.3, 1.0 };

struct Matter {
    float3 color;
    float height;
    float3 relief;
    float roughness, open;
};

/// `dx` and `dy` say how far the neighbours in the picture are: the materials are chosen in branches, where the card does not know it.
static Matter matterAt(texture2d_array<float> colors, texture2d_array<float> forms, float2 uv, uint layer, float2 dx, float2 dy) {
    float2 at = float2(uv.x, -uv.y) / matterSpan[layer];
    gradient2d slope = gradient2d(float2(dx.x, -dx.y) / matterSpan[layer], float2(dy.x, -dy.y) / matterSpan[layer]);
    float4 c = colors.sample(repeatSampler, at, layer, slope), g = forms.sample(repeatSampler, at, layer, slope);
    Matter m;
    m.color = c.rgb;
    m.height = c.a;
    m.relief = float3((g.xy * 2 - 1) * matterRelief[layer], 0);
    m.relief.z = sqrt(max(1 - dot(m.relief.xy, m.relief.xy), 0.05));
    m.roughness = g.z;
    m.open = g.w;
    return m;
}

/// The normal of a surface that rises by `height` metres, whatever its place on a picture.
static float3 raised(float3 n, float3 world, float height) {
    float3 dx = near(dfdx(world)), dy = near(dfdy(world)), a = cross(dy, n), b = cross(n, dx);
    float turn = dot(dx, a);
    float2 rise = near(float2(dfdx(height), dfdy(height)));
    float3 slope = (rise.x * a + rise.y * b) * (turn < 0 ? -1.0 : 1.0);
    return normalize((abs(turn) + 1e-12f) * n - slope);
}

/// The ground under the feet, with its normal in the world. The picture is laid twice, turned, so that the square does not repeat in sight.
static float2 askew(float2 p) { return float2(p.x * 0.8290f - p.y * 0.5592f, p.x * 0.5592f + p.y * 0.8290f) * 0.91f; }
static Matter groundAt(texture2d_array<float> colors, texture2d_array<float> forms, float2 xz, uint layer, float2 dx, float2 dy) {
    const float2 up = float2(1, -1);
    Matter a = matterAt(colors, forms, xz * up, layer, dx * up, dy * up);
    Matter b = matterAt(colors, forms, askew(xz) * up + 0.96f, layer, askew(dx) * up, askew(dy) * up);
    float k = smoothstep(0.38f, 0.62f, noise(xz * 0.31f + 7) + (b.height - a.height) * 0.3f);
    float2 first = float2(a.relief.x, -a.relief.y), second = float2(b.relief.x, -b.relief.y);
    second = float2(second.x * 0.8290f + second.y * 0.5592f, second.y * 0.8290f - second.x * 0.5592f);
    float2 lean = mix(first, second, k);
    Matter m;
    m.color = mix(a.color, b.color, k);
    m.height = mix(a.height, b.height, k);
    m.relief = float3(lean.x, mix(a.relief.z, b.relief.z, k), lean.y);
    m.roughness = mix(a.roughness, b.roughness, k);
    m.open = mix(a.open, b.open, k);
    return m;
}

/// The towns whose streets were paved: middle and reach.
constant float3 pavedTowns[2] = { float3(-5744.5, 6014.1, 420), float3(-2692.5, 11959.6, 620) };

static float between(float2 at, texture2d<float> heights) {
    float2 cell = clamp(floor(at), 0.0f, float(heights.get_width()) - 2), k = saturate(at - cell);
    uint2 i = uint2(cell);
    return mix(mix(heights.read(i).g, heights.read(i + uint2(1, 0)).g, k.x), mix(heights.read(i + uint2(0, 1)).g, heights.read(i + uint2(1, 1)).g, k.x), k.y);
}

/// Side of the region and of the wider land, in metres, and of the squares in which both are drawn near the eye.
constant float regionSide = 30720, widerSide = 61440, drawnSquare = 12;

/// Height and metres to the water of one post (GTACore/Galilee/ReliefTexels.swift).
static float2 postAt(uint2 i, texture2d<float> region) {
    float v = region.read(i).r, high = floor(v / 256);
    return float2(high * 0.025 - 60, (v - high * 256) * 1.6);
}

/// The four posts around a place, and where it lies between them.
struct Posts { float2 a, b, c, d, k; float squares; };

/// Beyond its edge the wider land goes on as its own mirror, as `fold` in GTACore/Galilee/WiderField.swift.
static Posts postsAround(float2 p, bool beyond, texture2d<float> region) {
    float side = beyond ? widerSide : regionSide, last = float(region.get_width()) - 1;
    if (beyond && !all(abs(p) <= widerSide * 0.5)) {
        float2 t = p + widerSide * 0.5;
        t -= 2 * widerSide * floor(t / (2 * widerSide));
        p = min(t, 2 * widerSide - t) - widerSide * 0.5;
    }
    float2 at = (p / side + 0.5) * last, cell = clamp(floor(at), 0.0f, last - 1);
    uint2 i = uint2(cell) + uint2(0, beyond ? region.get_width() : 0);
    Posts o;
    o.a = postAt(i, region); o.b = postAt(i + uint2(1, 0), region); o.c = postAt(i + uint2(0, 1), region); o.d = postAt(i + uint2(1, 1), region);
    o.k = saturate(at - cell);
    o.squares = round(side / last / drawnSquare);
    return o;
}
static float2 blend(Posts o, float2 k) { return mix(mix(o.a, o.b, k.x), mix(o.c, o.d, k.x), k.y); }

/// Whether the wider land rules here, below the region in the same picture.
static bool isBeyond(float2 p, texture2d<float> region) { return region.get_height() > region.get_width() && !all(abs(p) <= regionSide * 0.5); }

/// Metres to the water of the lake (GTACore/Shore/Inland.swift).
static float inlandAt(float2 p, constant Frame &f, texture2d<float> heights, texture2d<float> region) {
    float edge = f.skyLight.w * 0.5 - max(abs(p.x), abs(p.y)), near = 400, far = 400;
    if (edge > 0) near = between((p / f.skyLight.w + 0.5) * (f.groundLight.w - 1), heights);
    if (edge < 36 && f.origin.w > 0) {
        Posts o = postsAround(p, isBeyond(p, region), region);
        far = blend(o, o.k).y;
    }
    return f.origin.w > 0 ? mix(far, near, smoothstep(0.0, 36.0, edge)) : near;
}

/// How green the ground is, from bare earth to the grass of the spring: "sobre a erva verde", Marcos 6:39, near the time of the passover.
/// It grows in patches, thinner on steep and stony ground, and not where people walk. `steep` is 0 on level ground.
static float meadowAt(float2 xz, float height, float inland, float steep, float trodden) {
    float drift = noise(xz * 0.0137 + 7) * 0.48 + noise(xz * 0.057 + 41) * 0.32 + noise(xz * 0.26 + 13) * 0.2;
    float grown = smoothstep(0.27, 0.56, drift + 0.05 * smoothstep(2.0, 30.0, height));
    return grown * smoothstep(13.0, 34.0, inland + (drift - 0.5) * 22) * (1 - smoothstep(0.05, 0.24, steep)) * (1 - smoothstep(0.03, 0.5, trodden));
}

/// Green in the hollows and yellow where the sun has already dried it.
static float3 grassTone(float2 xz) {
    float dry = smoothstep(0.42, 0.8, noise(xz * 0.031 + 91) * 0.62 + noise(xz * 0.41 + 17) * 0.38);
    return mix(mix(float3(0.058, 0.092, 0.020), float3(0.128, 0.152, 0.040), noise(xz * 0.19 + 3)), float3(0.292, 0.248, 0.104), dry * 0.8);
}

/// The prints of feet near the eye: `PrintField` of GTACore/Shore/Footprints.swift.
struct Print {
    float4 at;      // x, z, sine and cosine of the heading
    float4 form;    // length beside a man's, depth, side (-1 left, 1 right, 0 a hoof), how far the edges have crumbled
};
constant float printSquares = 48;
struct PrintField {
    float4 window;  // corner, squares per metre, how many prints
    packed_uchar4 squares[2304];
    Print prints[255];
};

/// What the feet did to the ground here.
struct Trodden {
    float2 slope;   // how the ground rises to the east and to the south, for a print one metre deep
    float in, rim, shade;
};

static float4 ramp(float4 x, float a, float b) { float4 t = saturate((x - a) / (b - a)); return t * t * (3 - 2 * t); }

/// At four places at once, so that the slope needs no neighbours in the picture and stays the same while the eye moves. `soft` is how wide the wall of a print
/// is, in metres, and `to` where the sun stands: the wall on that side throws its shadow into the print. In `dry` hard
/// earth a foot leaves two shallow hollows, of heel and ball: a wall all around with a line of shade beside it looks like the drawing of a sole.
static Trodden troddenAt(float2 xz, float soft, float dry, float pixel, float2 to, const device PrintField &field) {
    Trodden o;
    o.slope = 0;
    o.in = o.rim = o.shade = 0;
    float2 square = floor((xz - field.window.xy) * field.window.z);
    if (field.window.w < 1 || min(square.x, square.y) < 0 || max(square.x, square.y) >= printSquares) return o;
    packed_uchar4 here = field.squares[int(square.y * printSquares + square.x)];
    const float e = 0.003f;
    // No edge in loose ground is a clean line, and nowhere is as much thrown up as beside it: the rim comes and goes, and grains slide back in.
    float2 grain = float2(noise(xz * 43), noise(xz * 43 + 17.3f)) - 0.5f, clod = float2(noise(xz * 19 + 5.1f), noise(xz * 19 + 31.7f)) - 0.5f;
    xz += (0.45f * grain + 0.7f * clod) * soft;
    float thrown = smoothstep(0.34f, 0.78f, noise(xz * 27 + 11.9f)), slid = noise(xz * 61 + 3.3f);
    float4 east = xz.x + float4(0, e, 0, to.x * 0.017f), south = xz.y + float4(0, 0, e, to.y * 0.017f), pressed = 0, risen = 0;
    for (int k = 0; k < 4; k++) {
        int number = here[k];
        if (number == 0) break;
        Print p = field.prints[number - 1];
        float4 dx = east - p.at.x, dz = south - p.at.y;
        // To the outside of the foot and to its toes.
        float side = p.form.z, size = max(p.form.x, 0.4f);
        float4 out = (dx * p.at.w + dz * p.at.z) / size, ahead = (dx * p.at.z - dz * p.at.w) / size, d;
        float w = max(soft * (1.35f + 1.6f * p.form.w), pixel);
        if (side == 0) {
            // A small hoof, open behind.
            d = sqrt(out * out + ahead * ahead * 0.78f) - 0.037f + 0.016f * saturate(-ahead * 40) * (1 - ramp(abs(out), 0, 0.016f));
        } else {
            out *= side;
            // The sandal: narrow at the heel, wide at the ball, hollow at the inside of the arch.
            float4 along = saturate((ahead + 0.098f) / 0.186f), bow = 4 * along * (1 - along);
            out += 0.010f * bow - 0.004f;
            d = sqrt(out * out + (ahead + 0.098f - 0.186f * along) * (ahead + 0.098f - 0.186f * along)) - 0.034f - 0.015f * along + 0.017f * bow * saturate(0.5f - out * 40);
        }
        float4 in = (1 - ramp(d, -w, 0.35f * w)) * p.form.y;
        // Heel and ball carry him.
        if (side != 0) in *= mix(0.52f, 0.4f, dry) + mix(0.48f, 0.6f, dry) * ramp(abs(ahead + 0.022f), 0.02f, 0.085f);
        in *= 1 - 0.3f * slid;
        float4 rim = saturate(1 - abs(d - 0.8f * w) / (1.1f * w));
        rim = rim * rim * (3 - 2 * rim) * p.form.y * (0.12f + 0.88f * thrown);
        risen = max(risen * (1 - in), rim * (1 - pressed));
        pressed = max(pressed, in);
    }
    float4 high = mix(0.34f, 0.3f, dry) * risen - pressed;
    o.slope = float2(high.y - high.x, high.z - high.x) / e;
    o.in = pressed.x;
    o.rim = risen.x;
    o.shade = saturate(high.w - high.x) * (1 - dry * (1 - smoothstep(0.3f, 0.7f, noise(xz * 31 + 7.7f))));
    return o;
}

/// The materials `ground-r16` of src/ground-surface.ts and `galilee-land-r17` of src/galilee-land-surface.ts: gravel far away, worn
/// soil in the village, sand at the lake, fields and rock on the hills, and the same roads over all of it.
fragment float4 landFragment(LandVaryings in [[stage_in]], constant Frame &f [[buffer(1)]], const device PrintField &prints [[buffer(2)]],
                             texture2d_array<float> albedoMap [[texture(0)]], texture2d_array<float> detailMap [[texture(1)]],
                             depth2d_array<float> shadowMap [[texture(2)]], texture2d<float> soilMap [[texture(3)]],
                             texture2d<float> gravelMap [[texture(4)]], texture2d<float> gravelNormalMap [[texture(5)]],
                             texture2d<float> gravelRoughnessMap [[texture(6)]], texture2d<float> roadPages [[texture(7)]],
                             texture2d<float> roadMap [[texture(8)]], texture2d<float> stones [[texture(9)]],
                             texture2d<float> stoneRelief [[texture(10)]], texture2d<float> waves [[texture(11)]],
                             texture2d<float> sky [[texture(12)]], texture2d<float> mirror [[texture(13)]],
                             texture2d_array<float> matters [[texture(14)]], texture2d_array<float> forms [[texture(15)]],
                             texture2d<float> heights [[texture(16)]], texture2d<float> region [[texture(17)]]) {
    if (mirrored && in.world.y < f.sky.w - 0.01) discard_fragment();
    float3 n = normalize(in.normal), v = normalize(f.eye.xyz - in.world);
    // The maps of the original start at the south; the rows of the files, at the north. So v is z here.
    float2 xz = in.world.xz;
    float2 wear = soilMap.sample(smoothClampSampler, (xz - f.soil.xy) / f.soil.zw).rg;
    float macro = saturate(luminance(gravelMap.sample(repeatSampler, xz / 27).rgb) * 2.2);
    float uneven = sin(dot(xz, float2(0.117, 0.083))) * 0.16 + sin(dot(xz, float2(0.47, -0.31)) + 1.7) * 0.095 + (macro - 0.5) * 0.35;
    float edge = 3.6 - wear.r * 4.8, path = 1 - smoothstep(-0.7, 0.25, edge + uneven), soil = saturate(wear.r * 255.0 / 127.0);
    float radius = max(abs(xz.x), abs(xz.y)), outside = smoothstep(0.0, 115.0, radius - f.skyLight.w * 0.5);
    // The towns around the lake have streets and yards of the same worn soil.
    float2 ways = roadAt(xz, f, roadPages, roadMap);
    float town = saturate(ways.y * 1.25 + uneven * 0.5 * (1 - ways.y)) * step(0.004, ways.y) * outside;
    edge = mix(edge, 1.2 - 1.9 * ways.x, town);
    path = max(path * (1 - outside), town * smoothstep(0.1, 0.8, ways.x + uneven * 0.4));
    soil = max(soil * (1 - outside), town);
    float height = in.world.y + uneven * 0.12;
    // The plain behind the beach is hardly higher than the beach.
    float inland = inlandAt(xz, f, heights, region), strand = 1 - smoothstep(8.0, 19.0, inland + uneven * 11);
    float sand = (1 - smoothstep(0.15, 1.25, height)) * strand, wet = (1 - smoothstep(-0.08, 0.25, height)) * (1 - smoothstep(3.0, 9.0, inland + uneven * 4));

    float2 warp = float2(sin(dot(xz, float2(0.96, 0.37))), -sin(dot(xz, float2(-0.46, 0.79)))) * 0.096;
    float2 near_ = (xz + warp) / 2, stony = xz / 3.6;
    float4 dirtDetail = detailMap.sample(repeatSampler, near_, 0), sandDetail = detailMap.sample(repeatSampler, near_, 1);
    float3 dirt = albedoMap.sample(repeatSampler, near_, 0).rgb, beach = albedoMap.sample(repeatSampler, near_, 1).rgb;
    float3 photographed = gravelMap.sample(repeatSampler, stony).rgb, gravelNormal = gravelNormalMap.sample(repeatSampler, stony).rgb;
    float rough = gravelRoughnessMap.sample(repeatSampler, stony).r;
    float3 gravel = mix(float3(luminance(photographed)), photographed, 0.38);

    float shelter = wear.g, dust = smoothstep(0.055, 0.46, macro + uneven * 0.22);
    // The 8 x 8 level removes the colour that would repeat every two metres.
    float3 mean = albedoMap.sample(repeatSampler, near_, 0, level(log2(float(albedoMap.get_width()) / 8))).rgb;
    float3 clay = max(dirt + (float3(0.124, 0.084, 0.047) - mean) * 0.86, 0);
    // Dry earth between the stones: pale, as summer leaves it.
    float3 loam = clay * float3(2.5, 2.24, 1.92) * (dust * 0.42 + 0.72);
    float3 dry = mix(gravel * float3(1.45, 1.42, 1.37) * in.color, loam, 0.5 + 0.34 * dust);
    beach *= smoothstep(0.018, 0.19, luminance(gravel)) * 0.17 + 0.944;
    float contact = shelter * (1 - sand);
    float3 albedo = mix(dry, beach, sand) * mix(1.0, 0.72, wet) * (macro * 0.12 + 0.94) * (1 - contact * 0.23);

    float3 relief = mix(gravelNormal, mix(sandDetail.rgb, gravelNormal, (1 - wet) * 0.21), sand) * 2 - 1;
    relief.xy *= mix(mix(0.65, 0.36, sand), 0.12, wet);
    float3 east = normalize(float3(1, 0, 0) - n * n.x), north = cross(n, east);
    float3 bent = normalize(east * relief.x + north * relief.y + n * relief.z);
    float sandRough = clamp(sandDetail.a, 0.72, 0.98), roughness = mix(mix(rough * 0.2 + 0.8, sandRough, sand), mix(sandRough, 0.5, 0.55), wet);

    float away = distance(in.world, f.eye.xyz), bar = in.world.y, open = 1, lit = 1, gloss = 0;
    // The street: earth that feet have packed, with the rubble swept to the walls. Only the richest towns paved theirs.
    float street = soil * (1 - sand), bare = 1;
    // Thousands of steps leave it uneven.
    float trampled = (noise(xz * 2.3) * 0.6 + noise(xz * 5.1 + 3) * 0.4) * 0.03 * (1 - smoothstep(12.0, 30.0, away));
    float3 trodden = raised(n, in.world, trampled) - n;
    float2 dx = dfdx(xz), dy = dfdy(xz);
    if (street > 0.004) {
        Matter m = groundAt(matters, forms, xz, 2, dx, dy);
        float drift = noise(xz * 0.21 + 31) * 0.6 + noise(xz * 0.74 + 5) * 0.4;
        m.color *= mix(0.86, 1.1, smoothstep(0.2, 0.8, drift + 0.25 * path)) * (0.9 + 0.24 * macro);
        float loose = -0.08 + 0.55 * smoothstep(0.1, 0.8, shelter) + 0.26 * (1 - path) + (drift - 0.5) * 0.7;
        if (loose > 0.02) {
            Matter p = groundAt(matters, forms, xz + 4.1, 6, dx, dy);
            float k = smoothstep(-0.05, 0.07, p.height - (0.98 - 0.62 * loose));
            // The same dust lies on them.
            m.color = mix(m.color, mix(p.color * float3(1.04, 1.0, 0.94), m.color, 0.42), k);
            m.relief = mix(m.relief, p.relief, k);
            m.roughness = mix(m.roughness, p.roughness, k);
            m.open = min(mix(m.open, p.open, k), 1 - 0.4 * smoothstep(-0.22, -0.03, p.height - (0.98 - 0.62 * loose)) * (1 - k));
            bare -= 0.8 * k * street;
        }
        for (int i = 0; i < 2; i++) {
            float laid = town * path * (1 - smoothstep(pavedTowns[i].z * 0.9, pavedTowns[i].z, distance(xz, pavedTowns[i].xy)));
            if (laid < 0.01) continue;
            Matter p = groundAt(matters, forms, xz, 8, dx, dy);
            float k = smoothstep(-0.06, 0.06, laid * 1.3 - 0.3 + (p.height - 0.5) * 0.4 - drift * 0.35);
            m.color = mix(m.color, p.color, k);
            m.relief = mix(m.relief, p.relief, k);
            m.roughness = mix(m.roughness, p.roughness, k);
            m.open = mix(m.open, p.open, k);
            bare *= 1 - k;
        }
        albedo = mix(albedo, m.color * (1 - contact * 0.2), street);
        bent = normalize(mix(bent, normalize(m.relief + float3(n.x, 0, n.z)) + trodden, street));
        roughness = mix(roughness, m.roughness, street);
        open = mix(1.0, m.open, street * 0.85);
    }

    // The beach: shingle above the swash, single stones in the wet sand, more of them under the water.
    float moist = 0;
    if (sand > 0.02 && away < 260) {
        float drift = noise(xz * 0.17) * 0.62 + noise(xz * 0.53 + 19) * 0.38;
        float amount = mix(0.74, 1.12, smoothstep(0.022, 0.06, bar + (drift - 0.5) * 0.05)) - 0.8 * smoothstep(0.58, 0.8, drift);
        amount = mix(amount, 0.9 - 0.6 * smoothstep(0.56, 0.78, drift), 1 - smoothstep(-0.07, 0.0, bar));
        amount *= (1 - 0.72 * path * soil) * (1 - smoothstep(0.55, 1.1, bar + uneven * 0.3));
        Shingle s = shingle(xz, amount, v, away, f, stones, stoneRelief, float2(2.6, 0.1));
        float damp = 1 - smoothstep(0.006, 0.034, bar + (drift - 0.5) * 0.018), part = smoothstep(0.02, 0.3, sand);
        float3 pebble = s.albedo * mix(1.0, 0.5, damp) * (0.86 + 0.28 * macro);
        float3 grit = beach * float3(1.06, 0.97, 0.86) * mix(1.12, 0.56, damp);
        albedo = mix(albedo, mix(grit, pebble, s.cover), part);
        bent = normalize(mix(bent, mix(normalize(float3(bent.x, bent.y + 0.3 * damp, bent.z)), normalize(s.normal + float3(n.x, 0, n.z)), s.cover), part));
        roughness = mix(roughness, mix(mix(0.93, 0.44 + 0.3 * noise(xz * 7.3 + 11), damp), mix(0.74, 0.3, damp), s.cover), part);
        open = mix(open, s.open, part);
        lit = mix(lit, s.lit, part);
        gloss = damp * part * (1 - s.cover * 0.65) * smoothstep(-0.03, -0.004, bar);
        bare *= 1 - s.cover * part;
        moist = damp * part;
    }
    float below = max(-bar, 0.0);
    if (below > 0) {
        // Under the water the red goes first, and the ripples gather the sun in moving lines.
        float2 uv = float2(xz.x, -xz.y);
        float3 a = waves.sample(repeatSampler, uv / 2.9 + float2(f.eye.w * 0.031, f.eye.w * 0.012)).xyz * 2 - 1;
        float3 b = waves.sample(repeatSampler, float2(uv.x * 0.61 + uv.y * 0.7924, uv.y * 0.61 - uv.x * 0.7924) / 2.1 + float2(f.eye.w * -0.024, f.eye.w * 0.027)).xyz * 2 - 1;
        float line = 1 - smoothstep(0.0, 0.16, abs(a.x + b.y));
        // Nothing shines down there: the light has already come through the surface.
        roughness = mix(roughness, 0.96, smoothstep(0.0, 0.04, below));
        albedo *= exp(-below * float3(2.1, 0.45, 0.4)) * (1 + 1.5 * line * smoothstep(0.02, 0.12, below) * (1 - smoothstep(0.7, 2.2, below)) * (1 - smoothstep(16.0, 60.0, away)));
    }

    // Beyond the village: fields between the rocks, and the colour of the slope as the distance grows.
    float range = distance(xz, f.eye.xz);
    float3 earth = max(dirt + (float3(0.124, 0.084, 0.047) - mean) * 0.87, 0);
    float mottling = clamp(gravelMap.sample(repeatSampler, float2(dot(xz, float2(0.88, 0.475)), dot(xz, float2(-0.475, 0.88))) / 34).r * 1.75 + 0.63, 0.65, 1.24);
    // Some of the height goes into the picture, so that it is not stretched on steep slopes; those along that direction use another one.
    float2 broad = xz - in.world.y * float2(3.02, 3.36);
    float singular = (1 - smoothstep(0.16, 0.77, abs(dot(n, float3(3.02, 1, 3.36))))) * outside;
    float pattern = mix(gravelMap.sample(repeatSampler, broad / 227).r, gravelMap.sample(repeatSampler, (xz + in.world.y * float2(1.51, 1.68)) / 173).r, singular);
    float wide = clamp(gravelMap.sample(repeatSampler, broad / 1480).r * 1.2 + 0.8, 0.74, 1.22);
    float3 slope = in.hill.rgb * clamp(pattern * 2.95 + 0.42, 0.48, 1.32);
    float far = smoothstep(151.97, 390.0, range), field = in.hill.a * outside * (1 - town);
    float3 base = mix(albedo, slope, far * in.hill.a * 0.75);
    float soft = (1 - smoothstep(0.12, 0.28, length(n.xz)) * 0.58) * 0.67;
    float3 fertile = mix(albedo, earth * float3(2.75, 2.6, 2.35), soft) * (in.hill.rgb * 2.25 + float3(0.74, 0.8, 0.82));
    fertile = mix(fertile, slope * 1.35, smoothstep(14.0, 132.0, range) * 0.57) * mottling;
    float3 remote = mix(base, in.hill.rgb * wide, smoothstep(480.0, 2700.0, range) * 0.72);
    albedo = mix(base, mix(fertile, remote, far), field);
    float3 clods = dirtDetail.rgb * 2 - 1;
    bent = normalize(mix(bent, normalize(east * clods.x * 0.78 + north * clods.y * 0.78 + n * clods.z), soft * field));
    roughness = mix(roughness, clamp(dirtDetail.a, 0.65, 0.97), soft * field);

    float covered = ways.x * (1 - town);
    float meadow = meadowAt(xz, in.world.y, inland, 1 - n.y, max(street, covered));
    if (meadow > 0.004) {
        // Near him the blades are real and this is the shade between them; far away it is all there is.
        float close = 1 - smoothstep(6.0, 46.0, range), tufts = noise(xz * 7.7) * 0.55 + noise(xz * 21.3 + 5) * 0.45;
        float3 grass = grassTone(xz) * mix(1.0, 0.34 + 0.62 * tufts, close) * mix(1.0, 0.62 + 0.56 * mottling, 0.8);
        float thin = smoothstep(0.1, 0.62, meadow + (tufts - 0.5) * 0.5 * close);
        albedo = mix(albedo, grass, thin * mix(0.86, 0.74, smoothstep(300.0, 2600.0, range)));
        roughness = mix(roughness, 0.95, thin);
    }
    float worn_ = saturate(covered + (mottling - 0.89) * covered * (1 - covered) * 1.8) * (1 - smoothstep(450.0, 990.0, range)) * smoothstep(0.25, 1.15, in.world.y);
    albedo = mix(albedo, earth * float3(2.5, 2.4, 2.22) * (mottling * 0.52 + 0.48), worn_ * 0.92);
    roughness = mix(roughness, 0.86, worn_);
    if (!mirrored && away < 14 && below <= 0.02) {
        // Feet sink into the sand and leave the dust of the street smooth. Under the dry sand it is damp, and near the swash water stays in the print.
        float pixel = 0.6 * max(length(dx), length(dy)), loose = bare * (1 - smoothstep(0.15, 0.5, meadow)) * (1 - smoothstep(0.0, 0.02, below)) * (1 - smoothstep(0.02, 0.05, pixel));
        if (loose > 0.01) {
            float3 l = f.sun.xyz;
            float firm = max(moist, 0.7 * f.weather.y * (1 - sand)), dry = (1 - sand) * (1 - firm);
            Trodden t = troddenAt(xz, mix(0.017f, 0.009f, firm), dry, pixel, normalize(l.xz + 1e-4), prints);
            float some = max(t.in, t.rim);
            if (some > 0.002) {
                float deep = loose * mix(0.017f, mix(0.018f, 0.012f, moist), sand) * (1 + 0.25f * firm * (1 - sand));
                bent = normalize(mix(bent, n, mix(0.8f, 1.0f, dry) * t.in * loose) - float3(t.slope.x, 0, t.slope.y) * deep);
                lit *= 1 - mix(0.75f, 0.4f, dry) * loose * t.shade * saturate(deep * 60 * length(l.xz) / max(l.y, 0.15));
                open *= 1 - loose * t.in * saturate(deep * 30);
                float under = sand * (1 - smoothstep(0.05, 0.24, bar));
                albedo *= 1 - loose * t.in * mix(mix(0.21f, 0.38f, dry), 0.46f - 0.2f * moist, under);
                albedo *= 1 + 0.13 * loose * t.rim * (1 - moist);
                float full = loose * t.in * sand * (1 - smoothstep(0.004, 0.02, bar));
                roughness = mix(roughness, 0.16, full);
                gloss = max(gloss, 0.9 * full);
            }
        }
    }
    // The air between the hills. The haze of the village would hide them.
    float air = smoothstep(1100.0, 10800.0, range) * outside * 0.72 * f.origin.w;
    albedo = mix(albedo, float3(0.075, 0.124, 0.168) * wide, air);
    float haze = distance(in.world, f.eye.xyz) * (1 - 0.78 * smoothstep(0.0, 1550.0, radius - f.skyLight.w * 0.5));

    // Water stays where the ground is hollow and trodden.
    float pools = 0;
    if (f.weather.y > 0.3 && !mirrored && range < 70 && below <= 0) {
        float hollow = noise(xz * 0.31 + 3.7) * 0.56 + noise(xz * 1.07 + 9.1) * 0.32 + noise(xz * 3.9) * 0.12;
        pools = smoothstep(0.55, 0.585, hollow - 0.16 * (1 - f.weather.y)) * smoothstep(0.982, 0.996, n.y) * smoothstep(0.3, 0.9, f.weather.y)
              * (1 - smoothstep(0.1, 0.4, meadow)) * (1 - smoothstep(42.0, 70.0, range)) * smoothstep(0.35, 0.7, open);
        float2 rings = drops(xz, f.eye.w) * f.air.w * (1 - smoothstep(6.0, 20.0, range));
        bent = normalize(mix(bent, normalize(float3(rings.x * 0.5, 1, rings.y * 0.5)), pools * 0.96));
        roughness = mix(roughness, 0.09, pools);
        albedo *= 1 - 0.3 * pools;
        gloss = max(gloss, pools);
    }

    float light = evened(dot(n, f.sun.xyz) > 0 ? sunlight(in.world, n, in.position.xy, f, shadowMap, mirrored) : 0, in.position.xy, f) * lit;
    float3 color = shade(albedo, roughness, bent, v, light, f, (1 - contact * 0.78) * open) + hearth(albedo, bent, in.world, f);
    if (sand > 0.02) {
        // The low sun gilds the wet sand without burning a hole in the picture.
        float shine = luminance(color), strong = max(shine - 0.85f, 0.0f);
        color *= mix(1.0f, (0.85f + strong / (1 + strong * 1.1f)) / max(shine, 0.85f), sand);
    }
    if (!mirrored && gloss > 0.01) {
        // The film of water on the sand shows the sky and who stands there.
        float3 smooth = normalize(float3(bent.x * (0.12 + 0.3 * pools), 1, bent.z * (0.12 + 0.3 * pools))), bounce = reflect(-v, smooth);
        float3 seenThere = skyColor(float3(bounce.x, abs(bounce.y), bounce.z), f, sky, 3, false);
        // The mirror is that of the lake, 1, or that of the streets in the rain, 2 to 3: walls, awnings and people stand in the puddles.
        if (f.fog.w > 0.5 && (f.fog.w > 1.5) == (pools >= 0.01)) {
            // The street slopes. What stands behind a puddle at another height than the mirror is shifted by twice the difference.
            float lower = f.fog.w > 1.5 ? f.sky.w - in.world.y : -in.world.y;
            float3 at = f.fog.w > 1.5 ? in.world - v * 1.6 + float3(0, 2 * lower, 0) : float3(in.world.x, 0, in.world.z);
            float4 q = seen(at, f);
            float3 there = mirror.sample(clampSampler, float2(q.x, -q.y) / q.w * 0.5 + 0.5 + smooth.xz * 0.12).rgb;
            // Falling drops tilt the water everywhere, so some of the sky is always in it. The part over 2 is how much of the street shows.
            if (f.fog.w > 1.5) there = mix(there, seenThere, max(0.3f * f.air.w, 1 - saturate(f.fog.w - 2) * (1 - smoothstep(1.2f, 2.0f, abs(lower)))));
            seenThere = there;
        }
        // Still water over dark mud gives back more than the film on the sand, also to somebody who looks down at it.
        float grazing = 1 - saturate(v.y);
        color = mix(color, seenThere * mix(float3(0.8, 0.76, 0.7), float3(0.9), pools), gloss * mix(0.03 + 0.8 * pow(grazing, 3.6), 0.34 + 0.6 * pow(grazing, 2.0), pools));
    }
    return float4(throughAir(color, in.world, smoothstep(400.0, 16000.0, haze), f), 1);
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
    uint4 kind;              // material, 1 for a cloth on a rope and 2 for one that lets light through, first vertex (the simulator leaves the base vertex out of `vertex_id`), hours in which it burns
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
    uint material [[flat]];  // the highest bit says that light goes through it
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
    float t = f.air.y;
    if (piece.low.w > 0.0001) {
        // The gusts of src/grove.ts.
        float swell = sin(p.x * 0.27 + p.z * 0.31 + t * 1.34), wave = sin(p.x * 1.44 - p.z * 2.82 + t * 3.32);
        float gust = swell * 0.55 + wave * 0.29 + sin(p.x * 5.46 + p.z * 8.51 - t * 6.58) * 0.11 + 0.48;
        // A strong wind also holds them bent to its side.
        p += float3(gust + 0.8 * max(f.air.x - 1, 0.0f), wave * 0.13, gust * 0.5 + wave * 0.25 + 0.4 * max(f.air.x - 1, 0.0f)) * place.w * piece.low.w * f.air.x;
    }
    if (piece.kind.y & 1) {
        // A cloth on its rope: the push of the air on its face against its weight, about 250 g a square metre. The lower half is freer.
        float3 along = turned(float3(1, 0, 0), q), face = turned(float3(0, 0, 1), q), from = p - at;
        float side = dot(from, along), drop = from.y - along.y * side, hang = max(-drop, 0.0f), thick = dot(from, face), into = dot(float2(0.894, 0.447), face.xz);
        float breath = 0.66 + 0.26 * sin(t * 0.83 + at.x * 0.27 + at.z * 0.31) + 0.17 * sin(t * 2.1 + at.x * 1.7 - at.z * 1.1), speed = 1.26 * f.air.z * breath;
        float lean = atan(0.25 * into * speed * speed) * (0.8 + 0.2 * saturate(hang)), loose = hang * min(0.016f * speed * speed + 0.012f, 0.11f);
        float ripple = loose * (sin(hang * 5.2 - t * 5.4 + side * 1.9 + at.x * 3.1) + 0.45 * sin(hang * 2.3 - t * 3.3 - side * 5.1 + at.z * 2.3));
        float c = cos(lean), s = sin(lean);
        p = at + along * side + face * (thick * c + hang * s + ripple) + float3(0, thick * s - hang * c + max(drop, 0.0f), 0);
        normal = normalize(along * dot(normal, along) + face * (dot(normal, face) * c - normal.y * s) + float3(0, normal.y * c + dot(normal, face) * s, 0));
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
    out.material = piece.kind.x | (piece.kind.y & 2) << 30;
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

/// What a thin cloth or a leaf lets through when the sun is on its other side: its own colour, deeper, for the light has gone all the way through the dye.
/// Part of it goes straight on, so towards the sun it glows most. `behind` is how squarely the sun meets it.
static float3 sunThrough(float3 albedo, float behind, float3 v, constant Frame &f) {
    float on = saturate(dot(-v, f.sun.xyz));
    float3 dye = mix(albedo, albedo * albedo / max(luminance(albedo), 0.03f), 0.6f);
    return dye * f.sunColor.rgb / M_PI_F * (behind * (0.4f + 0.5f * on * on * on)) * f.dust.z;
}

fragment float4 sceneryFragment(SceneryVaryings in [[stage_in]], bool front [[front_facing]], constant Frame &f [[buffer(1)]],
                                const device SceneryMaterial *materials [[buffer(5)]], texture2d<float> colorMap [[texture(0)]],
                                texture2d<float> normalMap [[texture(1)]], depth2d_array<float> shadowMap [[texture(2)]],
                                texture2d<float> roughnessMap [[texture(3)]], texture2d<float> around [[texture(4), function_constant(reflecting)]]) {
    if (mirrored && in.world.y < f.sky.w - 0.01) discard_fragment();
    SceneryMaterial m = materials[in.material & 0xffff];
    uint flags = m.flags.x;
    bool thin = in.material >> 31 != 0 && f.dust.z > 0;
    float4 texel = surfaceSample(colorMap, in.uv, flags);
    float alpha = texel.a * m.color.a;
    if (cutout) {
        // One soft pixel at the edge of a leaf, shared among the samples of the pixel.
        alpha = saturate((texel.a - m.emissive.w) / max(fwidth(texel.a), 0.0001) + 0.5);
        if (alpha < 0.02) discard_fragment();
    }
    float3 albedo = texel.rgb * in.color * m.color.rgb;
    if (!(flags & 1)) return float4(withFog(albedo, in.world, f), alpha);
    if (flags & 2) {
        // The trees of a dry land: olive leaves are a dull green above and silver below.
        float grey = dot(albedo, float3(0.2126, 0.7152, 0.0722));
        albedo = front ? mix(grey * float3(1.03, 1.0, 0.84), albedo, 0.58) * 0.9 : mix(grey * float3(1.0, 1.0, 0.93), albedo, 0.4) * 1.12;
    }
    float3 n = normalize(in.normal) * (front ? 1.0 : -1.0), v = normalize(f.eye.xyz - in.world);
    if (mirrored) {
        float light = dot(n, f.sun.xyz) > 0 ? sunlight(in.world, n, in.position.xy, f, shadowMap, true) : 0;
        return float4(withFog(shadeIn(in.world, albedo * (1 - m.surface.y), m.surface.x, n, v, light, f) + m.emissive.rgb, in.world, f), alpha);
    }
    float3 relief = (surfaceSample(normalMap, in.uv, flags).xyz * 2 - 1) * float3(m.surface.z, -m.surface.w, 1);
    float3 bent = bend(n, in.world, in.uv, relief);
    float roughness = clamp(surfaceSample(roughnessMap, in.uv, flags).g * m.surface.x, 0.05, 1.0);
    float facing = dot(n, f.sun.xyz);
    // A leaf with the sun behind it asks for its light from that side.
    float sunny = evened(facing > 0 || flags & 2 || thin ? sunlight(in.world, facing > 0 ? n : -n, in.position.xy, f, shadowMap) : 0, in.position.xy, f), light = facing > 0 ? sunny : 0;
    if (reflecting) return float4(withFog(shadeCourt(albedo, m.surface.y, roughness, bent, v, light, f, around) + m.emissive.rgb, in.world, f), alpha);
    float3 color = shadeIn(in.world, albedo * (1 - m.surface.y), roughness, bent, v, light, f) + m.emissive.rgb + hearth(albedo, bent, in.world, f);
    if (flags & 2) {
        // Daylight through the leaves.
        color += albedo * (max(-n.y, 0.0) * 0.17 + 0.045);
        if (facing <= 0) color += albedo * f.sunColor.rgb * 0.07 * -facing * sunny;
        // Against the sun a leaf is a lamp: what comes through it is yellower than what it throws back.
        if (facing <= 0) color += sunThrough(albedo * float3(1.25f, 1.2f, 0.5f), 0.3f - 0.7f * facing, v, f) * (0.7f * sunny);
    } else if (thin && facing <= 0) {
        color += sunThrough(albedo, -facing, v, f) * sunny;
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

// MARK: Soft things with a skeleton (GTACore/Soft)

struct SoftVertex {
    SceneryVertex skin;      // its wind is not used
    packed_uchar4 joints;
    packed_uchar4 weights;   // together 255
};

static float3 softPlace(SoftVertex v, const device float4x4 *joints, SceneryInstance i, SceneryPiece piece, thread float3 &normal) {
    float4 w = float4(v.weights[0], v.weights[1], v.weights[2], v.weights[3]) / 255;
    float4x4 m = joints[v.joints[0]] * w.x + joints[v.joints[1]] * w.y + joints[v.joints[2]] * w.z + joints[v.joints[3]] * w.w;
    float3 rest = piece.low.xyz + piece.size.xyz * (float4(ushort4(v.skin.place)).xyz / 65535);
    float3 bent = (m * float4(octahedral(max(float2(short2(v.skin.normal)) / 32767, -1)), 0)).xyz;
    float4 q = normalize(float4(short4(i.rotation)));
    float3 scale = float3(half3(i.scale));
    normal = turned(bent / scale, q);
    return turned((m * float4(rest, 1)).xyz * scale, q) + float3(i.position);
}

vertex SceneryVaryings softVertex(uint id [[vertex_id]], uint instance [[instance_id]], const device SoftVertex *v [[buffer(0)]],
                                  constant Frame &f [[buffer(1)]], const device SceneryInstance *instances [[buffer(2)]],
                                  const device SceneryPiece *pieces [[buffer(3)]], const device float4x4 *joints [[buffer(7)]],
                                  constant uint &bones [[buffer(8)]]) {
    SceneryPiece piece = pieces[0];
    SceneryVaryings out;
    out.world = softPlace(v[id], joints + instance * bones, instances[instance], piece, out.normal);
    out.position = seen(out.world, f);
    out.uv = float2(v[id].skin.uv);
    out.color = decoded(v[id].skin.color) * piece.size.w * decoded(instances[instance].color) * piece.range.z;
    out.material = piece.kind.x | (piece.kind.y & 2) << 30;
    return out;
}

vertex SceneryShadow softShadow(uint id [[vertex_id]], uint instance [[instance_id]], const device SoftVertex *v [[buffer(0)]],
                                constant Frame &f [[buffer(1)]], const device SceneryInstance *instances [[buffer(2)]],
                                const device SceneryPiece *pieces [[buffer(3)]], constant uint &cascade [[buffer(6)]],
                                const device float4x4 *joints [[buffer(7)]], constant uint &bones [[buffer(8)]]) {
    SceneryPiece piece = pieces[0];
    SceneryShadow out;
    float3 normal;
    out.position = sunSide(softPlace(v[id], joints + instance * bones, instances[instance], piece, normal), cascade, f);
    out.uv = float2(v[id].skin.uv);
    out.material = piece.kind.x;
    return out;
}

// MARK: Houses (GTACore/Homes)

struct HouseCorner {
    packed_ushort4 place;    // inside the box of the mesh; material | cover << 4 | sky << 8
    packed_short2 normal;    // octahedral
    packed_uchar4 tint;      // square root; how much is covered
    packed_float2 uv;        // metres
};

struct HousePiece {
    float4 low;
    float4 size;             // size of the box, brightest tint
};

struct HouseVaryings {
    float4 position [[position]];
    float3 world;
    float3 normal;
    float2 uv;
    float3 tint;
    float2 open;             // sky that the place sees, and how much is covered
    uint matter [[flat]];    // material | cover << 4 | 256 for a hull
};

vertex HouseVaryings houseVertex(uint id [[vertex_id]], const device HouseCorner *v [[buffer(0)]], constant Frame &f [[buffer(1)]],
                                 constant HousePiece &piece [[buffer(3)]]) {
    HouseVaryings out;
    ushort4 place = ushort4(v[id].place);
    out.world = piece.low.xyz + piece.size.xyz * (float3(place.xyz) / 65535);
    out.position = seen(out.world, f);
    out.normal = octahedral(max(float2(short2(v[id].normal)) / 32767, -1));
    out.uv = float2(v[id].uv);
    out.tint = decoded(v[id].tint) * piece.size.w;
    out.open = float2(float(place.w >> 8) / 255, float(v[id].tint[3]) / 255);
    out.matter = uint(place.w) & 255;
    return out;
}

/// The hull of a boat (GTACore/Boats/Shipwright.swift), in the pose that it has on the water.
static float3 hullPlace(HouseCorner v, constant HousePiece &piece, SceneryInstance i, thread float4 &turn) {
    turn = normalize(float4(short4(i.rotation)));
    float3 own = piece.low.xyz + piece.size.xyz * (float3(ushort4(v.place).xyz) / 65535);
    return turned(own * float3(half3(i.scale)), turn) + float3(i.position);
}

vertex HouseVaryings hullVertex(uint id [[vertex_id]], uint instance [[instance_id]], const device HouseCorner *v [[buffer(0)]], constant Frame &f [[buffer(1)]],
                                const device SceneryInstance *instances [[buffer(2)]], constant HousePiece &piece [[buffer(3)]]) {
    HouseVaryings out;
    float4 turn;
    ushort4 place = ushort4(v[id].place);
    out.world = hullPlace(v[id], piece, instances[instance], turn);
    out.position = seen(out.world, f);
    out.normal = turned(octahedral(max(float2(short2(v[id].normal)) / 32767, -1)), turn);
    // Every boat has its own planks of the photograph.
    out.uv = float2(v[id].uv) + float2(float(instance) * 0.61f, 0);
    out.tint = decoded(v[id].tint) * piece.size.w * decoded(instances[instance].color);
    out.open = float2(float(place.w >> 8) / 255, 0);
    out.matter = (uint(place.w) & 255) | 256;
    return out;
}

vertex float4 hullShadow(uint id [[vertex_id]], uint instance [[instance_id]], const device HouseCorner *v [[buffer(0)]], constant Frame &f [[buffer(1)]],
                         const device SceneryInstance *instances [[buffer(2)]], constant HousePiece &piece [[buffer(3)]], constant uint &cascade [[buffer(6)]]) {
    float4 turn;
    return sunSide(hullPlace(v[id], piece, instances[instance], turn), cascade, f);
}

vertex float4 houseShadow(uint id [[vertex_id]], const device HouseCorner *v [[buffer(0)]], constant Frame &f [[buffer(1)]],
                          constant HousePiece &piece [[buffer(3)]], constant uint &cascade [[buffer(6)]]) {
    return sunSide(piece.low.xyz + piece.size.xyz * (float3(ushort4(v[id].place).xyz) / 65535), cascade, f);
}

fragment float4 houseFragment(HouseVaryings in [[stage_in]], constant Frame &f [[buffer(1)]], texture2d_array<float> colors [[texture(0)]],
                              texture2d_array<float> forms [[texture(1)]], depth2d_array<float> shadowMap [[texture(2)]]) {
    if (mirrored && in.world.y < f.sky.w - 0.01) discard_fragment();
    uint under = in.matter & 15, over = in.matter >> 4 & 15;
    float3 n = normalize(in.normal), v = normalize(f.eye.xyz - in.world);
    float away = distance(in.world, f.eye.xyz), upright = 1 - abs(n.y);
    float2 dx = near(dfdx(in.uv)), dy = near(dfdy(in.uv));
    Matter m = matterAt(colors, forms, in.uv, under, dx, dy);
    // Broad patches, so that no two walls and no two courses weather alike.
    float broad = noise(in.uv * 0.43f + 7.3f), patch = noise(in.uv * 0.95f), fine = noise(in.uv * 3.1f + 3.7f);
    float3 tint = in.tint, bent = n;
    float lip = 0;
    if (over != under && in.open.y > 0.004f) {
        Matter o = matterAt(colors, forms, in.uv, over, dx, dy);
        // Mud holds in the hollows between the stones and falls first where the rain splashes.
        float worn = over == 1 ? 0.5f * (1 - smoothstep(0.02f, 0.8f, in.uv.y + (fine - 0.5f) * 0.5f)) : 0.0f;
        float held = in.open.y - worn - ((patch - 0.5f) * 1.25f + (fine - 0.5f) * 0.42f + 0.5f) + (0.45f - m.height) * 0.3f + (o.height - 0.5f) * 0.08f;
        float soft = max(fwidth(held) * 0.7f, 0.018f), k = smoothstep(-soft, soft, held);
        lip = smoothstep(-0.03f, 0.09f, held) * (over == 1 ? 0.014f : 0.006f);
        float3 plaster = over == 1 ? mix(float3(1), min(tint, 1.5f), 0.35f) : float3(0.95f);
        m.color *= 1 - 0.45f * smoothstep(-0.16f, 0.0f, held) * (1 - k);
        m.color = mix(m.color * tint, o.color * plaster, k);
        m.relief = mix(m.relief, o.relief, k);
        m.roughness = mix(m.roughness, o.roughness, k);
        m.open = mix(m.open, o.open, k);
        tint = 1;
    }
    float3 albedo = m.color * tint * (0.8f + 0.4f * broad);
    if (in.matter & 256) {
        // Wet up to where the ripples reach.
        float wet = 1 - smoothstep(0.06f, 0.2f, in.world.y + (fine - 0.5f) * 0.1f);
        albedo *= 1 - 0.42f * wet;
        m.roughness *= 1 - 0.62f * wet;
    } else if (upright > 0.4f && in.uv.y > -2.0f && in.uv.y < 1.2f && in.open.x > 0.3f) {
        // Dust of the street on the foot of the wall.
        float dust = 0.62f * (1 - smoothstep(-0.05f, 0.62f, in.uv.y + (patch - 0.5f) * 0.4f)) * (0.55f + 0.45f * m.height);
        albedo = mix(albedo, float3(0.36f, 0.255f, 0.165f), dust);
    }
    if (mirrored) {
        float light = dot(n, f.sun.xyz) > 0 ? sunlight(in.world, n, in.position.xy, f, shadowMap, true) : 0;
        return float4(withFog(shade(albedo, m.roughness, n, v, light, f, in.open.x), in.world, f), 1);
    }
    bent = bend(n, in.world, float2(in.uv.x, -in.uv.y), m.relief);
    if (over != under && away < 40) bent = normalize(bent + raised(n, in.world, lip) - n);
    float light = evened(dot(n, f.sun.xyz) > 0 ? sunlight(in.world, n, in.position.xy, f, shadowMap) : 0, in.position.xy, f);
    // Beyond the shadow map the sun does not enter closed places either.
    light *= mix(1.0f, saturate(in.open.x * 1.7f - 0.15f), smoothstep(85.0f, 110.0f, away));
    float open = in.open.x * mix(1.0f, m.open, 0.85f);
    float3 color = shade(albedo, clamp(m.roughness, 0.2f, 1.0f), bent, v, light * mix(1.0f, m.open, 0.35f), f, open) + hearth(albedo, bent, in.world, f);
    return float4(withFog(color, in.world, f), 1);
}

// MARK: Net (GTACore/Crafts/Fishing.swift)

struct CordSegment {
    packed_float3 a;
    float radius;
    packed_float3 b;
    packed_uchar4 color;     // square root of the linear colour
};

/// Corner of the thin prism around a segment: three sides of two triangles, one of them straight up. The light goes around it as
/// around a round thing: a mat of reeds has no side that all of them turn to the sun.
static float3 cordPlace(uint id, CordSegment c, thread float3 &normal) {
    const uint2 corners[6] = { uint2(0, 0), uint2(1, 0), uint2(1, 1), uint2(0, 0), uint2(1, 1), uint2(0, 1) };
    float3 a = float3(c.a), b = float3(c.b), along = normalize(b - a);
    float3 side = normalize(cross(along, abs(along.y) > 0.92f ? float3(1, 0, 0) : float3(0, 1, 0))), up = cross(side, along);
    uint face = id / 6;
    uint2 corner = corners[id % 6];
    float turn = float(face + corner.x) * 2.0943951f + 0.5235988f;
    normal = side * cos(turn) + up * sin(turn);
    return mix(a, b, float(corner.y)) + normal * c.radius;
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

// MARK: Feet in the water (GTACore/Shore/FootSplash.swift)

/// Foam that lies on the lake: as it gets thinner its bubbles go first and the strands between them stay longest.
fragment float4 laceFragment(WakeVaryings in [[stage_in]], constant Frame &f [[buffer(1)]], constant float4 &light [[buffer(2)]],
                             texture2d<float> foam [[texture(0)]]) {
    float4 texel = foam.sample(repeatSampler, in.uv);
    float left = saturate(in.strength), alpha = smoothstep(0.76f - 0.7f * left, 1.1f - 0.42f * left, texel.a) * min(left * 2.0f, 0.78f);
    // Between the strands the stirred water stays milky.
    alpha = max(alpha, 0.3f * left * (0.45f + texel.a));
    if (alpha < 0.0039f) discard_fragment();
    return float4(withFog(texel.rgb * light.rgb, in.world, f), alpha);
}

struct WaterPuff {
    packed_float3 at;
    float size;
    packed_float3 way;       // metres a second
    float look;              // a number of its own, and behind the point how thick it still is
};

struct SprayVaryings {
    float4 position [[position]];
    float3 world;
    float2 uv;
    float thick, seed;
};

/// Drawn out along the way that it flies.
vertex SprayVaryings sprayVertex(uint id [[vertex_id]], uint instance [[instance_id]], const device WaterPuff *puffs [[buffer(0)]], constant Frame &f [[buffer(1)]]) {
    const float2 corners[6] = { float2(-1, -1), float2(1, -1), float2(-1, 1), float2(-1, 1), float2(1, -1), float2(1, 1) };
    float3 right = normalize(f.right.xyz), up = normalize(f.up.xyz), way = float3(puffs[instance].way);
    float2 q = corners[id], flat = float2(dot(way, right), dot(way, up));
    float fast = length(flat);
    float2 along = fast > 0.05f ? flat / fast : float2(0, 1), across = float2(along.y, -along.x);
    float2 o = (along * q.y * (1 + min(fast * 0.42f, 1.5f)) + across * q.x) * puffs[instance].size;
    SprayVaryings out;
    out.world = float3(puffs[instance].at) + right * o.x + up * o.y;
    out.position = seen(out.world, f);
    out.uv = q;
    out.thick = fract(puffs[instance].look);
    out.seed = floor(puffs[instance].look);
    return out;
}

/// Torn sheets of water that become mist, with single drops in it.
fragment float4 sprayFragment(SprayVaryings in [[stage_in]], constant Frame &f [[buffer(1)]], constant float4 &light [[buffer(2)]]) {
    float body = 1 - dot(in.uv, in.uv);
    if (body <= 0) discard_fragment();
    float2 p = float2(in.uv.x * 2.6f + in.seed * 7.31f, in.uv.y * 1.5f - in.seed * 3.17f);
    float torn = noise(p) * 0.5f + noise(p * 3.1f + 5.7f) * 0.3f + noise(p * 8.3f + 1.9f) * 0.2f;
    float mist = smoothstep(0.42f, 1.15f, torn + 0.45f * body - 0.4f * (1 - in.thick)) * body;
    float2 cell = float2(in.uv.x * 9 + in.seed, in.uv.y * 6), middle = floor(cell) + 0.5f;
    float pick = hash(middle + in.seed), drop = pick > 0.72f ? (1 - smoothstep(0.1f, 0.32f, length(cell - middle))) * body : 0.0f;
    // It has no edge where it goes under the lake, whose level is 0.
    float alpha = saturate(mist * 0.62f + drop * 0.5f) * saturate(in.thick * 1.6f) * smoothstep(-0.02f, 0.07f, in.world.y);
    if (alpha < 0.0039f) discard_fragment();
    return float4(withFog(light.rgb * float3(0.93f, 0.97f, 0.97f), in.world, f), alpha);
}

// MARK: Glow of the lamps (GTACore/Hearths.swift)

struct Halo {
    packed_float3 at;
    float pad;
    float size;
    float pad2[3];
    float4 look;             // 0 room, 1 pier, 2 a fire of wood; strength; time and a number of its own for the fire
};

struct HaloVaryings {
    float4 position [[position]];
    float2 uv;
    float4 look [[flat]];
};

vertex HaloVaryings haloVertex(uint id [[vertex_id]], uint instance [[instance_id]], constant Frame &f [[buffer(1)]], constant Halo *halos [[buffer(2)]]) {
    const float2 corners[6] = { float2(-1, -1), float2(1, -1), float2(-1, 1), float2(-1, 1), float2(1, -1), float2(1, 1) };
    HaloVaryings out;
    float2 q = corners[id] * halos[instance].size * 0.5;
    float3 up = halos[instance].look.x > 1.5 ? float3(0, 1, 0) : normalize(f.up.xyz);
    float3 at = float3(halos[instance].at) + normalize(f.right.xyz) * q.x + up * q.y;
    out.position = seen(at, f);
    out.uv = corners[id];
    out.look = halos[instance].look;
    return out;
}

/// Tongues that rise, bend and tear off, red at the edge and pale yellow only low in the middle, and some sparks. `p` is -1...1, with
/// the wood at the lower edge.
static float3 burning(float2 p, float t, float own) {
    float high = (p.y + 1) * 1.06f, side = p.x + (noise(float2(own, high * 1.6f - t * 1.3f)) - 0.5f) * 0.34f * high;
    float rise = noise(float2(side * 7 + own, high * 3.4f - t * 2.9f)) * 0.6f + noise(float2(side * 15 - own, high * 7.5f - t * 5.1f)) * 0.4f;
    float body = 1 - abs(side) / max(0.42f - 0.27f * high, 0.09f);
    float heat = saturate(body * 1.05f + (rise - 0.52f) * 1.7f - high * 0.9f - max(high - 0.95f, 0.0f) * 2.2f) * smoothstep(0.0f, 0.07f, high);
    float3 color = float3(1.5, 0.27, 0.03) * smoothstep(0.02f, 0.34f, heat) + float3(1.0, 0.72, 0.13) * smoothstep(0.26f, 0.72f, heat) + float3(0.35, 0.42, 0.3) * smoothstep(0.7f, 1.0f, heat);
    for (int i = 0; i < 6; i++) {
        float n = hash(float2(float(i), own)), life = fract(t * (0.24f + 0.2f * n) + n * 7), x = (n - 0.5f) * 0.3f + (noise(float2(life * 3 + n * 40, own)) - 0.5f) * 0.9f * life;
        float2 away = p - float2(x, life * 1.7f - 0.9f);
        color += float3(1.6, 0.6, 0.12) * exp(-dot(away, away) * 9000) * (1 - life);
    }
    return color;
}

fragment float4 haloFragment(HaloVaryings in [[stage_in]]) {
    if (in.look.x > 1.5) return float4(burning(in.uv, in.look.z, in.look.w), in.look.y);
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
    float t = f.air.y, swell = sin(world.x * 0.27 + world.z * 0.31 + t * 1.34), gust = sin(world.x * 1.44 - world.z * 2.82 + t * 3.32);
    float flex = swell * 0.55 + gust * 0.29 + 0.43;
    float3 wind = float3(flex, -0.13 * flex, flex * 0.49 + gust * 0.16) * f.air.x;
    float2 swath = hero - f.cover.xy;
    float along = saturate(-dot(delta, swath) / (dot(swath, swath) + 0.018));
    float2 side = delta + swath * along;
    float pressure = (1 - smoothstep(0.061 + 0.6 * f.noon.w, 0.36 + 0.6 * f.noon.w, length(side))) * (1 - along * 0.68);
    float2 brush = (side * 7.4 + swath * 0.94) * (1 - f.noon.w);
    world += (wind * (1 - pressure * 0.72) + float3(brush.x, 0, brush.y) * pressure) * place.w * piece.low.w;
    world.y -= max(p.y, 0.0) * mix(0.157, 0.96, f.noon.w) * pressure;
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
    float c = cos(i.heading), s = sin(i.heading), t = f.air.y;
    float2 slope = float2(i.slope);
    float3 x = size.x * float3(c, slope.x * c - slope.y * s, -s), y = float3(0, size.y, 0), z = size.z * float3(s, slope.x * s + slope.y * c, c);
    float3 n = octahedral(max(float2(short2(v.normal)) / 32767, -1));
    normal = normalize(cross(y, z) * n.x + cross(z, x) * n.y + cross(x, y) * n.z);
    float3 world = x * p.x + y * p.y + z * p.z + float3(i.at);
    if (piece.low.w > 0.0001) {
        float swell = sin(world.x * 0.27 + world.z * 0.31 + t * 1.34), wave = sin(world.x * 1.44 - world.z * 2.82 + t * 3.32);
        float gust = swell * 0.55 + wave * 0.29 + sin(world.x * 5.46 + world.z * 8.51 - t * 6.58) * 0.11 + 0.48;
        world += float3(gust + 0.8 * max(f.air.x - 1, 0.0f), wave * 0.13, gust * 0.5 + wave * 0.25 + 0.4 * max(f.air.x - 1, 0.0f)) * place.w * piece.low.w * f.air.x;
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
    float light = evened(dot(n, f.sun.xyz) > 0 ? sunlight(in.world, n, in.position.xy, f, shadowMap) : 0, in.position.xy, f);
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
    Worn w = worn(v, joints);
    float3 normal = (w.at * float4(float3(v.normal), 0)).xyz;
    float2 lie;
    float3 fold = folded(v, w, normal, lie);
    float4 world = model[0] * float4((w.at * float4(float3(v.position), 1)).xyz + fold, 1);
    out.position = seen(world.xyz, f);
    out.world = world.xyz;
    out.normal = (model[0] * float4(normal, 0)).xyz;
    out.uv = float2(v.uv);
    out.color = float3(w.hem, lie);
    out.surface = 0;
    return out;
}

vertex Varyings skinnedVertex(uint id [[vertex_id]], const device SkinnedVertex *v [[buffer(0)]], constant Frame &f [[buffer(1)]],
                              const device float4x4 *model [[buffer(2)]], const device float4x4 *joints [[buffer(4)]]) {
    Varyings out = skinned(v[id], f, model, joints);
    // Over the hem a face that looks to the middle of the body is the inner wall of the robe, or the leg in it. Animals and bare shins have none.
    float2 around = float2(v[id].position[0], v[id].position[2]), facing = float2(v[id].normal[0], v[id].normal[2]);
    float height = v[id].position[1] - out.color.x;
    float inner = smoothstep(0.1, 0.4, -dot(around, facing) / max(length(around), 0.02f)) * smoothstep(-0.024, -0.004, height) * (1 - smoothstep(0.216, 0.276, height));
    out.color.x = out.color.x > 0 ? inner : 0;
    return out;
}

/// `shown` is how much is left of somebody who stands in front of the lens.
fragment float4 heroFragment(Varyings in [[stage_in]], bool front [[front_facing]], constant Frame &f [[buffer(1)]],
                             constant float &shown [[buffer(6), function_constant(cutout)]], texture2d<float> baseColor [[texture(0)]],
                             texture2d<float> normalMap [[texture(1)]], depth2d_array<float> shadowMap [[texture(2)]],
                             texture2d<float> roughnessMap [[texture(3)]]) {
    if (mirrored && in.world.y < f.sky.w - 0.01) discard_fragment();
    float left = 1;
    if (cutout) {
        left = saturate(shown + (hash(floor(in.position.xy)) - 0.5) * 0.25);
        if (left < 0.02) discard_fragment();
    }
    float3 n = normalize(in.normal), v = normalize(f.eye.xyz - in.world);
    // The inside of a cloth. A scrap under the arm that turned over has its normal mended already (avesso.py).
    bool turned = !front && dot(n, v) < 0;
    if (turned) n = -n;
    float inside = turned ? 1 - in.color.x : in.color.x;
    // The corners of the mesh are too few for a fold: its light is found at every point.
    float depth = length(in.color.yz), open = 1;
    if (depth > 0.001) {
        float2 wave = waves(in.color.yz / depth);
        n = normalize(n - cross(n, float3(0, 1, 0)) * (wave.y * depth));
        // Between two folds the sky is a narrow strip.
        open = 1 - 0.42 * saturate(0.55 - 0.65 * wave.x) * saturate(depth * 10);
    }
    float3 albedo = baseColor.sample(repeatSampler, in.uv).rgb;
    float3 bent = bend(n, in.world, in.uv, normalMap.sample(repeatSampler, in.uv).xyz * 2 - 1);
    float roughness = max(roughnessMap.sample(repeatSampler, in.uv).g, 0.35);
    // Wool and linen let some of the sun through: under a robe it is dim, never black. Whether he stands in the sun is asked beside him.
    float light = evened(sunlight(in.world + f.sun.xyz * (0.8 * inside), n, in.position.xy, f, shadowMap), in.position.xy, f);
    float3 through = albedo / M_PI_F * f.sunColor.rgb * (0.32 * light * inside);
    return float4(withFog(shade(albedo, roughness, bent, v, light * (1 - inside), f, open) + through + bounced(albedo, bent, f) * open + hearth(albedo, bent, in.world, f), in.world, f), left);
}

/// Where the hair lies in the maps of his body, from above (cabelo.py).
constant float2 hairStrip = float2(0.3672f, 0.5547f);

/// His hair, on cards: how much of a place it covers stands where the roughness does, and the normal map says which way it runs.
fragment float4 hairFragment(Varyings in [[stage_in]], constant Frame &f [[buffer(1)]], constant float &shown [[buffer(6)]], texture2d<float> baseColor [[texture(0)]],
                             texture2d<float> normalMap [[texture(1)]], depth2d_array<float> shadowMap [[texture(2)]],
                             texture2d<float> roughnessMap [[texture(3)]]) {
    if (mirrored && in.world.y < f.sky.w - 0.01) discard_fragment();
    // A single hair is thinner than a pixel, and its place in the maps is then guessed far beside the card. The smallest pictures are all skin and
    // linen: neither they nor the clothes beside the strip may give it their colour.
    float2 size = float2(roughnessMap.get_width(), roughnessMap.get_height());
    float2 dx = dfdx(in.uv) * size, dy = dfdy(in.uv) * size;
    float smaller = clamp(0.5f * log2(max(max(dot(dx, dx), dot(dy, dy)), 1e-6f)), 0.0f, 4.0f), rim = 0.5f * exp2(smaller) / size.y;
    float2 uv = float2(in.uv.x, clamp(in.uv.y, hairStrip.x + rim, hairStrip.y - rim));
    // From far away one pixel holds many hairs: there it stays soft, and the small pictures get back what they lost.
    float there = roughnessMap.sample(repeatSampler, uv, level(smaller)).g * (1 + 0.18f * smaller);
    float left = mix(saturate((there - 0.5f) / max(fwidth(there), 0.02f) + 0.5f), saturate(there), saturate(smaller));
    left *= saturate(shown + (hash(floor(in.position.xy)) - 0.5f) * 0.25f * step(shown, 0.999f));
    // The picture in the water has one sample for a pixel and cannot be half hair: there it is hair or it is not.
    if (left < (mirrored ? 0.5f : 0.03f)) discard_fragment();

    float3 n = normalize(in.normal), v = normalize(f.eye.xyz - in.world), l = f.sun.xyz;
    float2 way = normalMap.sample(repeatSampler, uv, level(smaller)).xy * 2 - 1;
    // The piece of card alone would shine in patches: the way hair falls is even, and only the single hair leans out of it.
    float3 falls = normalize(n * n.y - float3(1e-4f, 1, 0)), card = bend(n, in.world, in.uv, float3(1, 0, 0.01f));
    float3 strand = normalize(mix(card, falls, 0.85f * saturate(dot(card, falls) * 2)) + bend(n, in.world, in.uv, float3(0, -way.x, 0.01f)) * abs(way.x) + falls * 0.02f);
    float3 albedo = baseColor.sample(repeatSampler, uv, level(smaller)).rgb;
    // What the next strand does to this one is painted: the sun is asked a little way out.
    float light = evened(sunlight(in.world + l * 0.05f, n, in.position.xy, f, shadowMap), in.position.xy, f);
    // Two bands across the strands: a sharp one towards the roots, and a wide one that has gone through them and took their colour.
    float3 h = normalize(l + v);
    float a = dot(normalize(strand - n * (0.12f - 0.10f * way.y)), h), b = dot(normalize(strand + n * (0.10f + 0.14f * way.y)), h);
    float facing = saturate(dot(n, l) * 2 + 0.3f) * light;
    // Each hair has its own share of it, or the smooth crown would shine like a cap.
    float own = 0.35f + 0.65f * saturate(0.5f + 0.5f * way.y);
    float3 shine = f.sunColor.rgb * facing * own * (0.0022f * pow(max(1 - a * a, 1e-4f), 45.0f) + albedo * 0.11f * pow(max(1 - b * b, 1e-4f), 8.0f));
    // Light goes on a little way into it where a solid ball would already be dark.
    float3 round = normalize(n + l * 0.25f);
    return float4(withFog(shade(albedo, 0.85f, round, v, light, f, 1, float2(0.008f, 0.25f)) + shine + bounced(albedo, n, f) + hearth(albedo, n, in.world, f), in.world, f), left);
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
    if (mirrored && in.world.y < f.sky.w - 0.01) discard_fragment();
    float3 n = normalize(in.normal) * (front ? 1.0 : -1.0), v = normalize(f.eye.xyz - in.world);
    float3 albedo = picture.sample(repeatSampler, in.uv).rgb * in.color;
    float light = evened(dot(n, f.sun.xyz) > 0 ? sunlight(in.world, n, in.position.xy, f, shadowMap, mirrored) : 0, in.position.xy, f);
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
    float light = evened(dot(n, f.sun.xyz) > 0 ? sunlight(in.world, n, in.position.xy, f, shadowMap) : 0, in.position.xy, f);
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
    float3 cloth;            // to the side and up, in body heights, and how much of this can only be cloth, or below 0 only skin
    float4 gain [[flat]];    // ClothLook of GTACore/Fair/Cloth.swift
    float4 band [[flat]];
    float4 mean [[flat]];
    float4 veil [[flat]];
    float4 body [[flat]];    // ClothLook.skin, .grey, .limb and .lift
    float4 marks [[flat]];   // BodyMarks: a cold shade, the dust of the ground, patches of the skin, torn cloth
    float depth;             // to the front, in body heights
    float roughness [[flat]];
    float fade [[flat]];
};

/// Where the picture shows skin: warm, and neither black nor pale.
static float bare(float3 texel, PersonVaryings in) {
    float sum = max(texel.r + texel.g + texel.b, 0.0008f), light = luminance(texel), side = abs(in.cloth.x), up = in.cloth.y;
    float skin = smoothstep(0.37, 0.43, texel.r / sum) * (1 - smoothstep(0.36, 0.42, texel.g / sum)) * smoothstep(0.02, 0.06, light);
    // On the body only the arms, the neck and the legs have any. A face is skin from below the hair on.
    float place = max(max(smoothstep(0.1, 0.13, side) * step(0.3, up), smoothstep(0.03, 0.05, up) * (1 - smoothstep(0.26, 0.31, up))), smoothstep(0.8, 0.83, up)) * (1 - in.cloth.z);
    return in.mean.w > 0 ? skin * place : skin;
}

/// What suffering has left on him (GTACore/Episodes/Stage/BodyMarks.swift): the dust of the ground in the cloth and on the skin, pale
/// patches with a red edge, and for who is tormented a colour that the sun does not warm.
static float3 worn(float3 albedo, float3 texel, PersonVaryings in) {
    float3 p = float3(in.cloth.xy, in.depth);
    float up = p.y, coarse = noise(p.xy * 21 + p.z * 13), fine = noise(p.xy * 74 + p.z * 47), light = luminance(albedo);
    if (in.marks.z > 0.01) {
        float grown = noise(p.xy * 58 + p.z * 41 + 3.7) * 0.68 + noise(p.xy * 133 + p.z * 90) * 0.32, skin = bare(texel, in) * in.marks.z;
        float patch = smoothstep(0.5, 0.56, grown), edge = patch * (1 - smoothstep(0.58, 0.66, grown));
        albedo = mix(albedo, float3(0.62, 0.47, 0.38) * (0.35 + 1.5 * light), patch * skin * 0.84);
        albedo = mix(albedo, albedo * float3(1.1, 0.52, 0.42), edge * skin * 0.9);
    }
    if (in.marks.y > 0.01) {
        // From below it is thickest, and wherever somebody lies or sits on the ground.
        float low = 1 - smoothstep(0.04, 0.6, up), behind = smoothstep(0.0, 0.06, -p.z) * (1 - smoothstep(0.6, 0.8, up));
        float dust = saturate((0.34 + 0.62 * low + 0.24 * behind) * in.marks.y * smoothstep(0.16, 0.78, coarse * 0.62 + fine * 0.38 + 0.2 * low));
        albedo = mix(albedo, float3(0.205, 0.148, 0.095) * (0.62 + 1.1 * min(light, 0.6f)), dust * 0.86);
        // Old stains in the cloth, without an edge.
        albedo *= 1 - 0.3 * in.marks.y * in.cloth.z * smoothstep(0.45, 0.8, noise(p.xy * 8.5 + p.z * 6 + 2.1));
    }
    if (in.marks.x > 0.01) albedo = mix(albedo, luminance(albedo) * float3(0.74, 0.86, 1.0) * 0.72, 0.62 * in.marks.x);
    return albedo;
}

/// Strips that are missing at the lower edge of the clothes, longer and wider ones between short ones.
static bool isTornAway(PersonVaryings in) {
    if (in.marks.w < 0.02 || in.mean.w <= 0 || in.cloth.z < 0.35 || in.cloth.y > 0.42) return false;
    float turn = atan2(in.cloth.x, in.depth + 0.0001f) * 4.3 + 0.7 * noise(float2(in.cloth.y * 33, in.cloth.x * 9)), cell = floor(turn), across = abs(turn - cell - 0.5) * 2;
    float top = 0.2 + 0.15 * hash(float2(cell, 7.3)) * in.marks.w, open = saturate((top - in.cloth.y) / 0.09);
    return hash(float2(cell, 2.9)) < 0.72 * in.marks.w && across < open * (0.32 + 0.55 * hash(float2(cell, 5.1)));
}

/// The skin and the hair of this person, from the texture that many share.
static float3 own(float3 texel, PersonVaryings in) {
    float sum = max(texel.r + texel.g + texel.b, 0.0008f), light = dot(texel, float3(0.2126, 0.7152, 0.0722));
    float3 hue = texel / sum;
    // Skin is warm and neither black nor pale, so eyes, teeth, hair and white beards stay.
    float skin = smoothstep(0.37, 0.43, hue.r) * (1 - smoothstep(0.36, 0.42, hue.g)) * smoothstep(0.02, 0.06, light);
    if (in.mean.w > 0) {
        // On the body: bare arms, and the legs above the straps of the sandals.
        float side = abs(in.cloth.x), up = in.cloth.y;
        float place = max(smoothstep(0.1, 0.13, side) * step(0.3, up), smoothstep(0.03, 0.05, up) * (1 - smoothstep(0.26, 0.31, up))) * (1 - saturate(in.cloth.z));
        float limb = place * smoothstep(0.42, 0.47, hue.r) * smoothstep(0.004, 0.012, light);
        // The darkest parts rise more, so that no black patch stays.
        texel *= mix(1.0f, in.body.w * pow(clamp(light / max(in.body.z, 0.0001f), 0.15f, 3.0f), -0.38f), limb);
        skin = max(skin, limb);
    }
    float3 out = texel * mix(float3(1), pow(float3(in.body.x), float3(0.86, 1.0, 1.14)), skin);
    // Hair, brows and beard are the dark parts of the head.
    float hair = step(0.8, in.cloth.y) * (1 - smoothstep(0.022, 0.07, light)) * (1 - 0.7 * skin);
    return mix(out, float3(1.0, 0.95, 0.88) * (light * 2.6 + 0.045), hair * in.body.y);
}

/// The texture with the colour of his clothes. Cloth is told from leather, skin and hair by its place and by its colour in the texture.
static float3 dressed(float3 texel, PersonVaryings in) {
    // At his outline the step to the next pixel may be without end, or no number: min and max let neither through, clamp does.
    float width = min(max(fwidth(in.cloth.x), 0.00001f), 1.0f), sum = max(texel.r + texel.g + texel.b, 0.0008f), up = in.cloth.y;
    if (in.mean.w <= 0) return own(texel, in);
    float light = dot(texel, float3(0.2126, 0.7152, 0.0722)), ratio = light / in.mean.w;
    float3 hue = texel / sum;
    float alike = 1 - smoothstep(0.13, 0.24, length(hue - in.mean.rgb)), pale = 1 - smoothstep(2.3, 4.2, ratio);
    // The hems and the shoulders of dark clothes, where the place alone does not tell.
    float dark = (1 - smoothstep(0.06, 0.1, in.mean.w)) * step(0.06, up) * (1 - smoothstep(0.81, 0.835, up)) * smoothstep(0.1, 0.25, ratio) * (1 - smoothstep(1.7, 2.6, ratio)) * saturate(1 + in.cloth.z);
    // The red wool of the old man has the hue of his own skin: past the sleeve and below the hem only the place tells them apart.
    dark *= 1 - smoothstep(0.55, 0.62, in.mean.r) * (1 - smoothstep(0.02, 0.2, in.cloth.z)) * max(smoothstep(0.118, 0.138, abs(in.cloth.x) + 0.06 * (0.62 - up)), 1 - smoothstep(0.21, 0.25, up));
    float amount = max(in.cloth.z, dark) * alike * pale;
    float edge = 0.0075, line = in.band.w * smoothstep(0.75, 1.0, in.cloth.z) * (1 - smoothstep(edge - width, edge + width, abs(abs(in.cloth.x) - 0.047)));
    // Folds are deeper in the dark textures than light wool shows them.
    float3 gain = mix(in.gain.rgb, in.band.rgb, line * 0.92f) * pow(max(ratio, 0.12f), -0.32f);
    // A deep dye has almost none of one colour: multiplied up to light wool, the little there is in a worn hem would glow.
    float3 dye = in.mean.rgb;
    float deep = smoothstep(0.6, 0.85, 1 - min(dye.r, min(dye.g, dye.b)) / max(dye.r, max(dye.g, dye.b)));
    float3 wool = mix(texel, light * dye / dot(dye, float3(0.2126, 0.7152, 0.0722)), deep);
    float3 out = mix(own(texel, in), wool * gain, amount);
    // The red scarf of one figure has another colour on each woman.
    float scarf = in.veil.w > 0 ? smoothstep(0.64, 0.76, hue.r) * smoothstep(0.004, 0.012, light) : 0;
    return mix(out, in.veil.rgb * pow(light / max(in.veil.w, 0.001f), 0.72f), scarf);
}

/// `joints` holds the 31 of the skeleton, then the place in the world, then the colours of the clothes, how much of him is seen, and one over his height.
/// The wind on the skirt of somebody of the streets: it lifts the side away from the wind and presses the other against the legs.
static float3 inTheWind(float3 at, float3 normal, float up, float cloth, constant Frame &f) {
    float free = saturate((0.56 - up) * 3.0) * saturate(cloth);
    if (free <= 0.001) return at;
    float2 wind = float2(0.894, 0.447);
    float t = f.air.y, breath = 0.66 + 0.26 * sin(t * 0.83 + at.x * 0.27 + at.z * 0.31) + 0.17 * sin(t * 2.1 + at.x * 1.7 - at.z * 1.1);
    float speed = 1.26 * f.air.z * breath, lee = dot(normalize(normal).xz, wind), push = min(0.0042f * speed * speed, 0.11f);
    float wave = sin(up * 19 + t * 6.1 + at.x * 2.3 - at.z * 1.9) + 0.5 * sin(up * 31 + t * 9.7 - at.x * 4.1);
    float away = free * free * push * (lee > 0 ? 0.45 + 0.55 * lee : 0.45 + 0.35 * lee) + free * push * 0.16 * wave * saturate(lee + 0.4);
    return at + float3(wind.x * away, abs(away) * 0.18, wind.y * away);
}

vertex PersonVaryings personVertex(uint id [[vertex_id]], uint instance [[instance_id]], const device SkinnedVertex *v [[buffer(0)]], constant Frame &f [[buffer(1)]],
                                   const device float4x4 *joints [[buffer(4)]], const device float *strength [[buffer(5)]],
                                   constant float2 &part [[buffer(6)]]) {
    PersonVaryings out;
    joints += instance * personStride;
    float4x4 m = joints[31] * skin(v[id], joints);
    out.world = (m * float4(float3(v[id].position), 1)).xyz;
    out.normal = (m * float4(float3(v[id].normal), 0)).xyz;
    if (part.y > 0) out.world = inTheWind(out.world, out.normal, v[id].position[1] * joints[33][0].x, strength[id], f);
    out.position = seen(out.world, f);
    out.uv = float2(v[id].uv[0], 1 - v[id].uv[1]);
    float4x4 look = joints[32];
    out.cloth = float3(v[id].position[0] * joints[33][0].x, v[id].position[1] * joints[33][0].x, part.y > 0 ? strength[id] : 0);
    out.gain = look[0];
    out.band = look[1];
    out.mean = part.y > 0 ? look[2] : float4(0);
    out.veil = look[3];
    out.body = joints[33][1];
    out.marks = joints[33][2];
    out.depth = v[id].position[2] * joints[33][0].x;
    out.roughness = part.x;
    out.fade = look[0].w;
    return out;
}

fragment float4 personFragment(PersonVaryings in [[stage_in]], bool front [[front_facing]], constant Frame &f [[buffer(1)]],
                               texture2d<float> colorMap [[texture(0)]], texture2d<float> normalMap [[texture(1)]],
                               depth2d_array<float> shadowMap [[texture(2)]], texture2d<float> surfaceMap [[texture(3)]]) {
    if (mirrored && in.world.y < f.sky.w - 0.01) discard_fragment();
    // Far away he comes into view grain by grain, shared among the samples of the pixel.
    float seen = 1;
    if (cutout) {
        if (in.fade < 1) seen = saturate(in.fade + (hash(floor(in.position.xy)) - 0.5) * 0.25);
        if (seen < 0.02 || isTornAway(in)) discard_fragment();
    }
    float3 n = normalize(in.normal) * (front ? 1.0 : -1.0), v = normalize(f.eye.xyz - in.world);
    float3 texel = colorMap.sample(repeatSampler, in.uv).rgb, albedo = dressed(texel, in);
    float light = evened(dot(n, f.sun.xyz) > 0 ? sunlight(in.world, n, in.position.xy, f, shadowMap, mirrored) : 0, in.position.xy, f);
    if (dot(in.marks, float4(1)) > 0) {
        albedo = worn(albedo, texel, in);
        // The shade goes over him like that of a cloud which no wind drives away.
        light *= 1 - in.marks.x * (0.5 + 0.4 * noise(in.world.xy * 2.3 + in.world.z * 1.7 + float2(f.eye.w * 0.31, f.eye.w * -0.47)));
    }
    if (mirrored) return float4(withFog(shade(albedo, in.roughness, n, v, light, f), in.world, f), 1);
    float3 relief = (normalMap.sample(repeatSampler, in.uv).xyz * 2 - 1) * float3(0.34, -0.34, 1);
    float2 surface = surfaceMap.sample(repeatSampler, in.uv).rg;
    float3 bent = bend(n, in.world, in.uv, relief);
    return float4(withFog(shadeIn(in.world, albedo, in.roughness * surface.g, bent, v, light, f, 1 + 0.42 * (surface.r - 1)) + bounced(albedo, bent, f) * surface.r + hearth(albedo, bent, in.world, f), in.world, f), seen);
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
    if (mirrored && in.world.y < f.sky.w - 0.01) discard_fragment();
    float3 n = normalize(in.normal) * (front ? 1.0 : -1.0), v = normalize(f.eye.xyz - in.world);
    float light = evened(dot(n, f.sun.xyz) > 0 ? sunlight(in.world, n, in.position.xy, f, shadowMap, mirrored) : 0, in.position.xy, f);
    return float4(withFog(shadeIn(in.world, in.color, 0.91, n, v, light, f), in.world, f), 1);
}

/// Ropes, staffs and the reeds of a mat. They are thinner than a point of the shadow map: asked at their own surface, every reed
/// would lie in the shade of the next one. So the sun is asked a little way towards it.
fragment float4 cordFragment(Varyings in [[stage_in]], bool front [[front_facing]], constant Frame &f [[buffer(1)]],
                             depth2d_array<float> shadowMap [[texture(2)]]) {
    if (mirrored && in.world.y < f.sky.w - 0.01) discard_fragment();
    float3 n = normalize(in.normal) * (front ? 1.0 : -1.0), v = normalize(f.eye.xyz - in.world);
    float light = evened(dot(n, f.sun.xyz) > 0 ? sunlight(in.world + f.sun.xyz * 0.045f, float3(0, 1, 0), in.position.xy, f, shadowMap, mirrored) : 0, in.position.xy, f);
    return float4(withFog(shadeIn(in.world, in.color, 0.91, n, v, light, f), in.world, f), 1);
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

/// On the same two triangles of each square that are drawn, so that the water ends where the ground comes out of it.
static float triangleAt(float2 at, texture2d<float> heights) {
    float2 cell = min(floor(at), float(heights.get_width()) - 2), k = at - cell;
    uint2 i = uint2(cell);
    float b = heights.read(i + uint2(1, 0)).r, c = heights.read(i + uint2(0, 1)).r;
    if (k.x + k.y <= 1) { float a = heights.read(i).r; return a + k.x * (b - a) + k.y * (c - a); }
    float d = heights.read(i + uint2(1, 1)).r;
    return d - (1 - k.x) * (d - c) - (1 - k.y) * (d - b);
}

/// Between the posts, on the two triangles of each square of 12 m that is drawn.
static float landAt(Posts o) {
    float2 square = min(floor(o.k * o.squares), o.squares - 1), k = o.k * o.squares - square;
    float2 low = square / o.squares, high = (square + 1) / o.squares;
    float b = blend(o, float2(high.x, low.y)).x, c = blend(o, float2(low.x, high.y)).x;
    if (k.x + k.y <= 1) { float a = blend(o, low).x; return a + k.x * (b - a) + k.y * (c - a); }
    float d = blend(o, high).x;
    return d - (1 - k.x) * (d - c) - (1 - k.y) * (d - b);
}

/// Metres of the ground above the lake: the village every 12 m, the region every 24 m around it, then the wider land every 48 m.
static float groundAt(float2 p, constant Frame &f, texture2d<float> heights, texture2d<float> region) {
    if (all(abs(p) < f.skyLight.w * 0.5)) return triangleAt((p / f.skyLight.w + 0.5) * (f.groundLight.w - 1), heights);
    bool beyond = isBeyond(p, region);
    if (f.origin.w <= 0 || (!beyond && !all(abs(p) < regionSide * 0.5))) return -6;
    float y = landAt(postsAround(p, beyond, region));
    // The first 48 m bend to the edge of the region, which has twice as many posts.
    float2 q = clamp(p, -regionSide * 0.5, regionSide * 0.5), away = abs(p - q) / 48;
    if (beyond && all(away < 1)) {
        Posts near = postsAround(q, false, region), far = postsAround(q, true, region);
        y += (blend(near, near.k).x - blend(far, far.k).x) * (1 - away.x) * (1 - away.y);
    }
    return y;
}

// The grass of the spring around the eye. The processor only names the beds of eight by eight tufts that are in view: each square of a
// bed grows its own tuft from its place, always the same one. Blades are solid triangles, which a phone draws faster than leaves cut out of a picture.
struct Meadow {
    float4 field;        // metres between tufts, tufts on a side of a bed, where the grass ends and how wide a blade is at the root
    float4 shape;        // blades of a tuft, least height, more height, where the nearer grass takes over
};

struct MeadowVaryings {
    float4 position [[position]];
    float3 world;
    float3 normal;
    float3 color;
    float open;
    float2 grain;        // along an ear of wheat or of reed, over 0, and across it
};

/// The place of one tuft, the same for the grass and for the flowers.
struct Tuft {
    float2 at, off, seed, grade;
    float3 up;
    float range, height, green;
    bool grows;
};

static Tuft tuftAt(uint tuft, constant Meadow &m, constant float2 *beds, constant Frame &f, texture2d<float> heights, texture2d<float> soilMap, texture2d<float> roadPages,
                   texture2d<float> roadMap, texture2d<float> region) {
    Tuft o;
    o.grows = false;
    o.up = float3(0, 1, 0); o.grade = 0; o.height = 0; o.green = 0;
    uint side = uint(m.field.y), place = tuft % (side * side);
    float2 cell = beds[tuft / (side * side)] + float2(float(place % side), float(place / side));
    o.seed = fract(cell / 4096) * 4096;
    o.at = (cell + float2(hash(o.seed + 0.37), hash(o.seed + 5.11))) * m.field.x;
    o.off = o.at - f.eye.xz;
    o.range = length(o.off);
    // Behind him, beyond the end of the grass or under the nearer kind there is nothing to grow.
    if (o.range > m.field.z || o.range < m.shape.w || (o.range > 3 && dot(o.off, f.forward.xz) < -0.35 * o.range)) return o;
    o.height = groundAt(o.at, f, heights, region);
    float inland = inlandAt(o.at, f, heights, region);
    if (inland < 9) return o;
    o.grade = float2(groundAt(o.at + float2(1.5, 0), f, heights, region) - o.height, groundAt(o.at + float2(0, 1.5), f, heights, region) - o.height) / 1.5;
    o.up = normalize(float3(-o.grade.x, 1, -o.grade.y));
    float outside = smoothstep(0.0, 115.0, max(abs(o.at.x), abs(o.at.y)) - f.skyLight.w * 0.5);
    float soil = saturate(soilMap.sample(smoothClampSampler, (o.at - f.soil.xy) / f.soil.zw, level(0)).r * 255.0 / 127.0) * (1 - outside);
    float2 ways = roadAt(o.at, f, roadPages, roadMap);
    o.green = meadowAt(o.at, o.height, inland, 1 - o.up.y, max(soil, max(ways.x, ways.y * 1.25f)));
    o.grows = o.green >= 0.12 + 0.5 * hash(o.seed + 11.7);
    return o;
}

/// The wind comes over the field in waves; who walks through it bends the plants away, and who sits on it has it flat under his robe.
static float2 leaning(float2 root, float a, constant Frame &f, thread float &pressed) {
    float t = f.air.y, gust = noise(root * 0.13 - float2(t * 0.62, t * 0.27)), quiver = sin(t * 3.1 + root.x * 2.3 + root.y * 1.7 + a * 6);
    float2 from = root - float2(f.right.w, f.up.w);
    float near = length(from);
    pressed = 1 - smoothstep(0.16 + 0.5 * f.noon.w, 0.62 + 0.42 * f.noon.w, near);
    return float2(0.84, 0.36) * (gust * 0.44 + quiver * 0.055) * min(f.air.x, 2.2f) + from / max(near, 0.05f) * pressed * 1.5;
}

static MeadowVaryings nothing() {
    MeadowVaryings out;
    out.grain = 0;
    out.position = float4(0, 0, -1, 1);
    out.world = 0; out.normal = float3(0, 1, 0); out.color = 0; out.open = 1;
    return out;
}

vertex MeadowVaryings meadowVertex(uint id [[vertex_id]], uint tuft [[instance_id]], constant Meadow &m [[buffer(0)]], constant Frame &f [[buffer(1)]], constant float2 *beds [[buffer(2)]],
                                   texture2d<float> heights [[texture(0)]], texture2d<float> soilMap [[texture(1)]], texture2d<float> roadPages [[texture(2)]],
                                   texture2d<float> roadMap [[texture(3)]], texture2d<float> region [[texture(5)]]) {
    Tuft o = tuftAt(tuft, m, beds, f, heights, soilMap, roadPages, roadMap, region);
    uint blade = id / 9, corner = id % 9;
    if (!o.grows || float(blade) >= m.shape.x) return nothing();
    float a = hash(o.seed + float(blade) * 1.71 + 2.3), b = hash(o.seed.yx + float(blade) * 2.93 + 8.1), turn = 6.2832 * hash(o.seed + float(blade) * 0.77);
    float fade = (1 - smoothstep(0.7, 1.0, o.range / m.field.z)) * smoothstep(0.1, 0.5, o.green), pressed = 0;
    float2 root = o.at + float2(cos(turn), sin(turn)) * m.field.x * 0.42 * b;
    float2 lean = float2(cos(turn * 1.9), sin(turn * 1.9)) * (0.2 + 0.62 * b) + leaning(root, a, f, pressed);
    float tall = (m.shape.y + m.shape.z * a * a) * fade * (0.7 + 0.6 * noise(o.at * 0.23 + 60)) * (1 - mix(0.55, 0.98, f.noon.w) * pressed);

    // Three triangles: two for the lower half and one for the tip.
    const float rise[9] = { 0, 0, 0.55, 0, 0.55, 0.55, 0.55, 0.55, 1 }, wide[9] = { -1, 1, -0.78, 1, 0.78, -0.78, -0.78, 0.78, 0 };
    float k = rise[corner], w = max(m.field.w * (0.7f + 0.6f * b), o.range * 0.00125f);
    float2 across = normalize(float2(-o.off.y, o.off.x) + float2(cos(turn), sin(turn)) * o.range * 0.7);
    float3 blown = float3(lean.x, 0, lean.y);
    MeadowVaryings out;
    out.grain = 0;
    out.world = float3(root.x, o.height + dot(o.grade, root - o.at), root.y) + float3(across.x, 0, across.y) * wide[corner] * w
              + o.up * tall * k * (1 - 0.18 * k) + blown * tall * k * k;
    out.position = seen(out.world, f);
    out.normal = normalize(o.up + float3(across.y, 0, -across.x) * 0.38 + blown * 0.3);
    out.color = grassTone(root) * (0.8 + 0.5 * b) * mix(1.0, 2.05, k);
    out.open = mix(0.5, 1.0, k);
    return out;
}

/// The flowers among the grass: a stem and five petals around a dark heart. The red anemone covers those hills in spring; yellow and white
/// ones grow between them.
vertex MeadowVaryings flowerVertex(uint id [[vertex_id]], uint tuft [[instance_id]], constant Meadow &m [[buffer(0)]], constant Frame &f [[buffer(1)]], constant float2 *beds [[buffer(2)]],
                                   texture2d<float> heights [[texture(0)]], texture2d<float> soilMap [[texture(1)]], texture2d<float> roadPages [[texture(2)]],
                                   texture2d<float> roadMap [[texture(3)]], texture2d<float> region [[texture(5)]]) {
    Tuft o = tuftAt(tuft, m, beds, f, heights, soilMap, roadPages, roadMap, region);
    if (!o.grows) return nothing();
    float drift = smoothstep(0.5, 0.74, noise(o.at * 0.071 + 23)), kind = hash(o.seed + 77.7);
    if (kind > 0.05 + 0.8 * drift) return nothing();
    float a = hash(o.seed + 2.3), b = hash(o.seed.yx + 8.1), turn = 6.2832 * hash(o.seed + 0.77), pressed = 0;
    float fade = 1 - smoothstep(0.75, 1.0, o.range / m.field.z);
    float2 lean = leaning(o.at, a, f, pressed) + float2(cos(turn), sin(turn)) * 0.2;
    float tall = (m.shape.y + m.shape.z * a) * (1 - mix(0.6, 0.98, f.noon.w) * pressed);
    float3 root = float3(o.at.x, o.height, o.at.y), top = root + o.up * tall + float3(lean.x, 0, lean.y) * tall * 0.4;
    bool red = kind < 0.62 * drift;
    float3 petal = red ? float3(0.56, 0.017, 0.010) : a > 0.45 ? float3(0.74, 0.47, 0.030) : float3(0.66, 0.62, 0.54);
    MeadowVaryings out;
    out.grain = 0;
    if (id < 3) {
        float2 across = normalize(float2(-o.off.y, o.off.x)) * max(0.0022f, o.range * 0.0005f);
        out.world = id == 2 ? top : root + float3(across.x, 0, across.y) * (id == 0 ? -1.0 : 1.0);
        out.normal = o.up;
        out.color = float3(0.10, 0.15, 0.035);
        out.open = id == 2 ? 0.9 : 0.4;
    } else {
        // The cup opens towards the sun and shows its inside to who looks down on it.
        float3 axis = normalize(float3(lean.x, 0, lean.y) * 0.5 + f.sun.xyz * 0.55 + float3(0, 1, 0));
        float3 side = normalize(cross(axis, float3(cos(turn), 0.1, sin(turn)))), other = cross(side, axis);
        uint leaf = (id - 3) / 6, corner = (id - 3) % 6;
        const float2 shape[6] = { float2(0, 0), float2(0.66, -0.52), float2(1, 0), float2(0, 0), float2(1, 0), float2(0.66, 0.52) };
        float2 q = shape[corner];
        float around = turn + float(leaf) * 1.25664, size = (red ? 0.026 : 0.017) * (0.8 + 0.5 * b) * fade * (1 + min(o.range, 30.0f) * 0.035f);
        float3 outward = side * cos(around) + other * sin(around), sideways = other * cos(around) - side * sin(around);
        out.world = top + (outward * q.x + sideways * q.y + axis * (q.x * q.x * 0.42)) * size;
        out.normal = normalize(axis - outward * q.x * 0.5);
        out.color = q.x == 0 ? (red ? float3(0.02, 0.012, 0.018) : float3(0.42, 0.24, 0.02)) : petal;
        out.open = 1;
    }
    out.position = seen(out.world, f);
    return out;
}

/// What people planted, and the reeds (App/PlantView.swift): a place and a size for each plant, from which its leaves grow.
struct Planted {
    float4 form;         // leaves, least length, more length, half of the width
    float4 body;         // how far from the middle they start, how high they may start, the least of that, and where the last plant stands
    float4 bend;         // lean, how much they hang, what the wind does, and 1 for broad leaves that lie flat
    float4 root, tip, head;
    float4 crown;        // how round it is on top, how many of the pieces are blossoms, their size, and how many stems carry them
    float4 bloom;        // colour of a blossom, and how long the leaves without one are
};

static MeadowVaryings planted(uint id, float4 plant, constant Planted &m, constant Frame &f) {
    uint leaf = id / 9, corner = id % 9;
    float2 seed = floor(fract(plant.xz * 0.0137) * 4096), off = plant.xz - f.eye.xz;
    float range = length(off);
    if (range > m.body.w || float(leaf) >= m.form.x) return nothing();
    // The last pieces are blossoms, each at the end of one of the first stems.
    uint piece = leaf;
    bool blooms = float(piece) >= m.form.x - m.crown.y;
    if (blooms) leaf = (piece - uint(m.form.x - m.crown.y)) % uint(max(m.crown.w, 1.0f));
    bool stem = float(leaf) < m.crown.w;
    float a = hash(seed + float(leaf) * 1.71 + 2.3), b = hash(seed.yx + float(leaf) * 2.93 + 8.1), c = hash(seed + float(leaf) * 0.77 + 5.7), pressed = 0;
    float turn = 6.2832 * c, size = plant.w * (1 - smoothstep(0.86, 1.0, range / m.body.w));
    bool ear = b < m.root.w, flat = m.bend.w > 0.5;
    float2 way = float2(cos(turn), sin(turn)), foot = plant.xz + way * m.body.x * sqrt(a) * plant.w;
    float2 wind = leaning(foot, a, f, pressed) * m.bend.z;

    // A leaf: two triangles for the lower part and one for the tip. A stalk: one thin triangle, and two for the spindle of its head.
    const float level[9] = { 0, 0, 1, 0, 1, 1, 1, 1, 2 }, leafSide[9] = { -1, 1, -1, 1, 1, -1, -1, 1, 0 };
    const float stalk[9] = { 0, 0, 0.84, 0.80, 0.88, 0.88, 0.88, 0.88, 1.05 }, stalkSide[9] = { -1, 1, 0, 0, 1, -1, -1, 1, 0 };
    float k = blooms ? 1.0f : ear ? stalk[corner] : level[corner] * 0.5, side = ear ? stalkSide[corner] : leafSide[corner];
    float girth = ear ? (corner > 2 ? m.head.w : 0.6f) : flat ? (level[corner] < 0.5 ? 0.22 : 1.0) : level[corner] < 0.5 ? 1.0 : 0.8;
    float wide = max(m.form.w * (0.72f + 0.56f * a) * plant.w, range * 0.0011f) * girth;
    // Beside the flowering stems the leaves at the foot are short and broad.
    bool foliage = m.crown.w > 0 && !stem;
    if (foliage && m.bloom.w < 1) wide *= 1.6f + 2 * k;
    float tall = (ear ? (m.form.y + m.form.z) * (0.94f + 0.16f * a) : m.form.y + m.form.z * (stem ? 0.5f + 0.5f * a : a)) * size * (foliage ? m.bloom.w : 1.0f) * (1 - mix(0.6, 0.98, f.noon.w) * pressed);
    // The cushion of a shrub is lower towards its edge.
    float dome = sqrt(max(0.0f, 1 - m.crown.x * a));
    float start = mix(m.body.z, m.body.y, c * 0.93 + 0.07 * a) * size * dome, lean = m.bend.x * (ear ? 0.35 : 0.55 + 0.9 * b), hang = m.bend.y * (ear ? 0.4 : 0.6 + 0.8 * a);
    float3 out3 = float3(way.x, 0, way.y), at = float3(foot.x, plant.y + start, foot.y);
    at += (out3 * (lean * k + hang * k * k * 0.85) + float3(0, k - hang * k * k * 0.72, 0)) * tall;
    // The wind takes the whole plant by its height over the ground.
    float high = at.y - plant.y, whole = m.body.y * size + tall;
    at += float3(wind.x, 0, wind.y) * high * high / max(whole, 0.05f);
    if (blooms) {
        // A blossom at the end of its stem: three petals around a point, some a little further down.
        float down = hash(seed + float(piece) * 1.37), angle = 6.2832 * hash(seed.yx + float(piece) * 2.11);
        at += float3(cos(angle), 0, sin(angle)) * m.crown.z * (0.5f + 1.6f * down) - float3(0, 1, 0) * down * down * 0.15f * tall;
        float spin = 2.0944f * float(corner / 3) + angle, edge = float(corner % 3);
        float2 q = edge < 0.5f ? float2(0) : float2(cos(spin + (edge - 1.5f) * 1.3f), sin(spin + (edge - 1.5f) * 1.3f));
        float petal = max(m.crown.z * (0.75f + 0.5f * b), range * 0.0013f) * smoothstep(0.0, 0.3, size);
        float3 open = normalize(float3(-off.x, 0.9f * range + 0.4f, -off.y) / max(range, 0.4f) + float3(cos(angle), 0.4f, sin(angle)) * 0.7f);
        float3 u3 = normalize(float3(open.z, 0, -open.x) + 0.0001f);
        MeadowVaryings flower;
        flower.grain = 0;
        flower.world = at + (u3 * q.x + cross(open, u3) * q.y + open * 0.3f * step(0.5f, edge)) * petal;
        flower.normal = open;
        flower.color = m.bloom.rgb * (0.7f + 0.5f * down) * (edge < 0.5f ? 0.72f : 1.0f);
        flower.open = 0.95;
        flower.position = seen(flower.world, f);
        return flower;
    }
    float3 rising = normalize(out3 * (lean + hang * k * 1.7) + float3(0, 1 - hang * k * 1.44, 0));
    float2 facing = normalize(float2(-off.y, off.x) + way * range * 0.7);
    float3 across = flat ? float3(-way.y, 0, way.x) : float3(facing.x, 0, facing.y);

    MeadowVaryings out;
    out.grain = 0;
    out.world = at + across * side * wide;
    float3 n = flat ? cross(rising, across) : float3(0, 1, 0) + float3(across.z, 0, -across.x) * 0.38 + rising * 0.2;
    out.normal = normalize(n.y < 0 ? -n : n);
    float dry = step(1 - m.tip.w, hash(seed + float(leaf) * 3.3 + 1.1)), patchy = 0.82 + 0.36 * noise(plant.xz * 0.41 + 9);
    float3 color = mix(m.root.rgb, m.tip.rgb, k) * mix(float3(1), float3(1.9, 1.35, 0.72), dry);
    if (ear && corner > 2) { color = m.head.rgb; out.grain = float2(0.02f + (k - 0.80f) / 0.25f, side); }
    out.color = color * (0.78 + 0.44 * b) * patchy;
    out.open = mix(0.34, 1.0, saturate(high / max(whole * 0.72f, 0.05f)));
    out.position = seen(out.world, f);
    return out;
}

vertex MeadowVaryings plantedVertex(uint id [[vertex_id]], uint plant [[instance_id]], constant Planted &m [[buffer(0)]], constant Frame &f [[buffer(1)]],
                                    const device float4 *plants [[buffer(2)]]) {
    return planted(id, plants[plant], m, f);
}

vertex float4 plantedShadow(uint id [[vertex_id]], uint plant [[instance_id]], constant Planted &m [[buffer(0)]], constant Frame &f [[buffer(1)]],
                            const device float4 *plants [[buffer(2)]], constant uint &cascade [[buffer(6)]]) {
    MeadowVaryings p = planted(id, plants[plant], m, f);
    return p.position.z < 0 ? float4(0, 0, -1, 1) : sunSide(p.world, cascade, f);
}

/// The shrubs of the region stand where its grove grows them (App/RegionView.swift): burnet, and mustard where the ground is richer.
static float4 wildPlace(CoverInstance i, thread bool &rich) {
    float3 at = float3(i.at), size = float3(i.size);
    rich = noise(at.xz * 0.043f + 137) > 0.6f;
    return float4(at, size.x * (rich ? 1.0f : 1.25f));
}
vertex MeadowVaryings wildVertex(uint id [[vertex_id]], uint plant [[instance_id]], constant Planted *kinds [[buffer(0)]], constant Frame &f [[buffer(1)]],
                                 const device CoverInstance *plants [[buffer(2)]]) {
    bool rich;
    float4 place = wildPlace(plants[plant], rich);
    return planted(id, place, kinds[rich ? 1 : 0], f);
}
vertex float4 wildShadow(uint id [[vertex_id]], uint plant [[instance_id]], constant Planted *kinds [[buffer(0)]], constant Frame &f [[buffer(1)]],
                         const device CoverInstance *plants [[buffer(2)]], constant uint &cascade [[buffer(6)]]) {
    bool rich;
    float4 place = wildPlace(plants[plant], rich);
    MeadowVaryings p = planted(id, place, kinds[rich ? 1 : 0], f);
    return p.position.z < 0 ? float4(0, 0, -1, 1) : sunSide(p.world, cascade, f);
}

fragment float4 meadowFragment(MeadowVaryings in [[stage_in]], constant Frame &f [[buffer(1)]], depth2d_array<float> shadowMap [[texture(2)]]) {
    if (mirrored && in.world.y < f.sky.w) discard_fragment();
    float3 n = normalize(in.normal), v = normalize(f.eye.xyz - in.world);
    float light = evened(sunlight(in.world + float3(0, 0.04, 0), float3(0, 1, 0), in.position.xy, f, shadowMap), in.position.xy, f);
    // Thin blades let the sun through: against the light the field glows.
    float through = pow(saturate(dot(-v, f.sun.xyz)), 3.0) * 0.9 + 0.16;
    // The grains of an ear lie in two rows, one above the other, and end in thin bristles.
    if (in.grain.x > 0) {
        float row = fract(in.grain.x * 13 + abs(in.grain.y) * 0.7), grains = 1 - smoothstep(0.55, 0.8, in.grain.x), near = 1 - saturate(fwidth(in.grain.x) * 13);
        in.color *= mix(1.0, (0.5 + 0.75 * smoothstep(0.0, 0.45, row) * (1 - 0.5 * smoothstep(0.7, 1.0, row))) * (0.72 + 0.4 * smoothstep(0.02, 0.3, abs(in.grain.y))), near * grains);
        n = normalize(n + float3(0, 0.5 - row, 0) * near * grains * 0.8);
    }
    float3 color = shadeDry(in.color * (1 - 0.26 * f.weather.y), 0.86, n, v, light, f, in.open) + in.color * f.sunColor.rgb * light * through * in.open * 0.32;
    return float4(throughAir(color, in.world, 0, f), 1);
}

/// Short steep seas with narrow crests that run before the wind, as in GTACore: their height, and its slope to the east and to the south.
static float3 shortSea(float2 p, float t) {
    float run = 0.894 * p.x + 0.447 * p.y, across = 0.894 * p.y - 0.447 * p.x, bow = 0.23 * across + 0.11 * t;
    float phase = 0.98 * run + 0.9 * sin(bow) - 2.1 * t, rise = sin(phase), crest = 0.72 + 0.28 * sin(0.37 * across - 0.16 * run + 0.3 * t);
    float steep = 0.019 * cos(phase) * (1 + 0.8 * rise) * crest, bend = 0.207 * cos(bow);
    return float3(0.019 * (rise + 0.4 * rise * rise - 0.2) * crest, steep * (0.98 * 0.894 - 0.447 * bend), steep * (0.98 * 0.447 + 0.894 * bend));
}

/// Same swell as lakeSurface() in GTACore, so a swimmer rides the drawn surface.
static float lakeSurface(float2 p, float t, float depth, float chop) {
    float swell = chop * (0.028 * sin(0.54 * p.x + 0.21 * p.y - 1.1 * t) + 0.017 * sin(-0.29 * p.x + 0.41 * p.y - 0.77 * t));
    swell *= 0.39 + 0.61 * smoothstep(0.0, 1.0, (depth + 0.08) / 0.163);
    if (chop > 4.2) swell += (chop - 4.2) * shortSea(p, t).x;
    return swell * (0.3 + 0.7 * smoothstep(0.03, 1.1, depth));
}

vertex LakeVaryings lakeVertex(uint id [[vertex_id]], const device float2 *grid [[buffer(0)]], constant Frame &f [[buffer(1)]],
                               texture2d<float> heights [[texture(0)]], texture2d<float> region [[texture(5)]]) {
    LakeVaryings out;
    float2 p = floor(f.eye.xz) + grid[id];
    out.world = float3(p.x, lakeSurface(p, f.eye.w, -groundAt(p, f, heights, region), f.air.z), p.y);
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

    // Seen from a roof or a hill the square of ripples would show as a net. There a second laying, wider and turned, takes its place in patches.
    float aloft = smoothstep(9.0, 34.0, range), patch = smoothstep(0.36, 0.64, noise(uv * 0.043 + 5.3)) * aloft;
    // The rows also bend, by an amount that belongs to the place, so that nothing swims as he walks.
    float2 bent = uv + (float2(noise(p * 0.029 + 3.1), noise(p * 0.029 + 17.7)) - 0.5) * 15 + (float2(noise(p * 0.09 + 8.4), noise(p * 0.09 + 1.9)) - 0.5) * 3.4;
    float2 turned = float2(bent.x * 0.7986 - bent.y * 0.6018, bent.x * 0.6018 + bent.y * 0.7986);
    float3 a = waves.sample(repeatSampler, bent / 18 + float2(t * 0.005, t * 0.0018)).xyz * 2 - 1;
    float3 a2 = waves.sample(repeatSampler, turned / 31.3 + float2(t * -0.0021, t * 0.0034) + 0.37).xyz * 2 - 1;
    a.xy = mix(a.xy, float2(a2.x * 0.7986 + a2.y * 0.6018, a2.y * 0.7986 - a2.x * 0.6018), patch);
    float2 fine = float2(uv.x * 0.61 + uv.y * 0.7924, uv.y * 0.61 - uv.x * 0.7924);
    float2 fineBent = float2(bent.x * 0.61 + bent.y * 0.7924, bent.y * 0.61 - bent.x * 0.7924);
    float3 b = waves.sample(repeatSampler, fineBent / 4.6 + float2(t * -0.008, t * 0.0031)).xyz * 2 - 1;
    float3 b2 = waves.sample(repeatSampler, turned / 7.9 + float2(t * 0.0047, t * -0.0052) + 0.61).xyz * 2 - 1;
    b.xy = mix(b.xy, b2.yx, patch);
    float2 crossed = float2(b.x * 0.61 - b.y * 0.7924, b.x * 0.7924 + b.y * 0.61), pulse = 0;
    float chop = a.x * 0.046 + b.y * 0.017, froth = 0;
    for (int i = 0; i < 4; i++) {
        float2 offset = p - f.rings[i].xy;
        float age = max(t - f.rings[i].z, 0.0), d = max(length(offset), 0.001), edge = d - (age * 1.29 + 0.06) + chop;
        float weight = (1 - smoothstep(0.0, 0.46, abs(edge))) * (1 - smoothstep(0.0, 1.16, age)) * f.rings[i].w, slope = cos(edge * 19) * weight;
        pulse += float2(offset.x, -offset.y) / d * slope * 0.48;
        froth += weight * abs(slope);
    }
    // A wind that raises the lake shows the sides of its waves, roughens them, and breaks the highest.
    float rough = saturate((f.air.z - 1) / 3), caps = 0, storm = 0;
    if (rough > 0.01) {
        float s1 = cos(0.54 * p.x + 0.21 * p.y - 1.1 * t), s2 = cos(-0.29 * p.x + 0.41 * p.y - 0.77 * t);
        float2 side = f.air.z * (0.028 * s1 * float2(0.54, 0.21) + 0.017 * s2 * float2(-0.29, 0.41)) * smoothstep(0.03, 1.1, depth);
        // Shorter seas run before the wind.
        float2 run = float2(dot(p, float2(0.894, 0.447)), dot(p, float2(-0.447, 0.894)));
        float bend = noise(p * 0.16 + 2.2) * 5, phase = run.x * 1.9 + bend + noise(p * 0.55) * 1.6 - f.air.y * 2.3, steep = cos(phase) * rough * smoothstep(0.2, 1.4, depth);
        side += float2(0.894, 0.447) * steep * 0.27;
        pulse += float2(-side.x, side.y);
        float crest = smoothstep(0.3, 1.0, sin(phase)) * noise(run * float2(0.5, 0.16) - float2(f.air.y * 0.5, 0) + 6.1);
        caps = smoothstep(0.3, 0.9, rough) * smoothstep(0.42, 0.66, crest) * smoothstep(0.30, 0.62, noise(p * 5.3 - f.air.y * 0.9) * 0.6 + noise(p * 13.0) * 0.4) * smoothstep(0.5, 1.6, depth);
        // In a storm the short seas break along their crests, and the wind draws the foam out into long streaks.
        storm = saturate((f.air.z - 4.2) / 4) * smoothstep(0.5, 1.6, depth);
        if (storm > 0.01) {
            float3 sea = shortSea(p, t);
            pulse += float2(-sea.y, sea.z) * (f.air.z - 4.2);
            float lace = noise(p * 4.1 - float2(t * 1.1, t * 0.6)) * 0.55 + noise(p * 11.0 + t * 0.7) * 0.45;
            float broken = smoothstep(0.008, 0.018, sea.x) * smoothstep(0.40, 0.62, noise(run * float2(0.21, 0.34) - float2(t * 0.42, 0) + 3.7)) * smoothstep(0.34, 0.66, lace);
            float drawn = smoothstep(0.52, 0.78, noise(run * float2(0.17, 2.3) - float2(t * 0.2, 0) + 11.0)) * smoothstep(0.25, 0.70, noise(p * 6.7 + 2.0)) * 0.42;
            caps = mix(caps, max(caps * 0.7, max(broken, drawn * (1 - aloft))), storm);
        }
    }
    if (f.air.w > 0.01) pulse += drops(p, t) * (0.34 * f.air.w * (1 - smoothstep(5.0, 24.0, range)));

    // From far away the ripples repeat in rows: there only their light stays, and the wind draws its own wide patches.
    float distant = smoothstep(38.0, 210.0, range);
    float gust = 1 - aloft * (0.62 - 0.9 * noise(p * 0.019 + t * 0.03));
    float3 local = normalize(float3((a.xy * 0.59 + crossed * 0.4) * (1 - 0.86 * distant) * gust * (1 + 0.55 * rough) + pulse, 1)), n = float3(local.x, local.z, -local.y);

    float fresnel = 0.02 + 0.98 * pow(1 - angle, 5);
    const float3 shallow = float3(0.150, 0.372, 0.352), middle = float3(0.058, 0.222, 0.262), deep = float3(0.0210, 0.0860, 0.1300);
    float3 body = mix(mix(shallow, middle, smoothstep(0.2, 1.9, depth)), deep, smoothstep(1.9, 7.0, depth));
    // Light goes through the thin top of a high sea, and not into the trough before it.
    if (storm > 0.01) body = mix(body, mix(deep * 0.55, shallow * 0.8, smoothstep(-0.45, 0.65, in.world.y)), 0.8 * storm);
    float4 detail = waves.sample(repeatSampler, fine / 3.4 + float2(t * 0.022, t * -0.057));
    float2 grain = detail.xy * 2 - 1;
    float cloud = detail.a - 0.5, surge = sin(uv.x * 1.18 + uv.y * 0.37 + t * 0.97 + cloud * 0.71);
    float swash = depth + surge * 0.014 + cloud * 0.059 + grain.y * 0.009;
    float lace = smoothstep(-0.13, 0.94, sin(swash * 113 - t * 1.53 + cloud * 3));
    float foam = smoothstep(-0.006, 0.012, swash) * (1 - smoothstep(0.019, 0.087, swash)) * (lace + 0.26)
               * smoothstep(0.26, 0.66, detail.a + grain.y * 0.37 + b.x * 0.18);
    // The beach falls one metre in sixty: foam that is white to the last drop would end on it in a straight line metres long. It thins out
    // before that, in tongues as wide as a step.
    if (foam > 0.001) foam *= smoothstep(0.0, 0.008, depth - 0.021 * (noise(p * 1.3 + 4.2) * 0.62 + noise(p * 4.7 - t * 0.06) * 0.38));
    float trail = saturate(froth * 0.31 * smoothstep(0.0, 0.054, depth) + foam * 0.58 + caps * 0.8);
    float lens = (1 - smoothstep(0.01, 0.13, abs(a.y + b.x + grain.y * 0.33))) * (1 - smoothstep(0.13, 1.4, depth)) * 0.28 * (1 - distant);
    float breeze = noise(p * float2(0.011, 0.023) + t * 0.021) * 0.6 + noise(p * 0.057 - t * 0.043) * 0.4 - 0.5;
    float3 albedo = mix(body * (lens + 1 + breeze * 0.34 * distant), float3(0.6867, 0.7682, 0.6795), trail);
    float roughness = mix(0.11, 0.255, mix(abs(b.x), 0.45, distant)) + trail * 0.46 + 0.07 * rough + 0.08 * f.air.w;
    // Light crosses more water at a grazing angle, at most 1.51 times the depth.
    float loss = 1 - exp2(max(depth, 0.0) * -2 / sqrt(angle * angle * 0.5625 + 0.4375));
    float opacity = saturate(mix(mix(0.03, 0.945, max(loss * 0.82, smoothstep(0.02, 1.36, depth))), 0.97, fresnel) * smoothstep(-0.008, 0.045, depth) + trail);

    float amount = (fresnel * 0.78 + 0.087) * (1 - trail);
    float3 bounce = reflect(-v, n);
    bounce.y = abs(bounce.y);
    float3 reflected = skyColor(bounce, f, sky, 2, false);
    if (f.fog.w > 0.5 && f.fog.w < 1.5) {
        float2 at = float2(in.screen.x, -in.screen.y) / in.screen.w * 0.5 + 0.5 + local.xy * float2(0.042, -0.069) / (range * 0.031 + 1);
        // Broken water gives back the sky, not the shape of what floats on it.
        reflected = mix(mirror.sample(clampSampler, at).rgb, reflected, 0.8 * rough);
    }
    // Far away the mirror gives way to the colour that the lake has at this hour.
    reflected = mix(reflected * float3(0.53, 0.65, 0.76), f.water.rgb, f.water.w * smoothstep(47.0, 144.0, range));
    float light = evened(sunlight(in.world, float3(0, 1, 0), in.position.xy, f, shadowMap), in.position.xy, f);
    float3 color = shadeDry(albedo * (1 - amount), roughness, n, v, light, f, 1, float2(0.0204 * 0.64, 0.64)) + reflected * amount;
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

fragment float4 courtSkyFragment(ScreenVaryings in [[stage_in]], constant Frame &f [[buffer(1)]], texture2d<float> sky [[texture(0)]]) {
    float2 p = float2(in.uv.x * 2 - 1, 1 - in.uv.y * 2);
    return float4(beforeFilm(aroundCourt(normalize(f.forward.xyz + f.right.xyz * p.x + f.up.xyz * p.y), f, sky, 0)), 1);
}

// MARK: Rain

struct RainVaryings {
    float4 position [[position]];
    float2 uv;
    float3 color;
    float alpha [[flat]];
};

constant float2 rainCorners[6] = { float2(-1, 0), float2(1, 0), float2(-1, 1), float2(-1, 1), float2(1, 0), float2(1, 1) };

/// A drop is a short line along its fall, as the eye sees it. The box of drops goes with the eye, each drop stays where it is in the world.
vertex RainVaryings rainVertex(uint id [[vertex_id]], uint instance [[instance_id]], constant Frame &f [[buffer(1)]]) {
    RainVaryings out;
    float2 q = rainCorners[id], seed = float2(float(instance % 97), float(instance / 97));
    float a = hash(seed + 0.31), b = hash(seed + 5.77), c = hash(seed + 11.93), deep = hash(seed + 17.1);
    float3 box = float3(15, 10, 15) * (0.45 + 1.15 * deep);
    float fall = 7.6 + 1.6 * b, across = 3.1;
    float3 gone = float3(0.894 * across * f.air.y, -fall * f.eye.w, 0.447 * across * f.air.y);
    float3 at = f.eye.xyz + (fract(float3(a, b, c) + (gone - f.eye.xyz) / box) - 0.5) * box;
    float blow = across * clamp(0.55 + 0.45 * f.air.z, 0.6, 1.9);
    float3 way = normalize(float3(0.894 * blow, -fall, 0.447 * blow)), ray = at - f.eye.xyz;
    float range = length(ray);
    float3 side = normalize(cross(way, ray / max(range, 0.01f)));
    at += way * (q.y - 0.5) * (0.17 + 0.09 * a) + side * q.x * (0.0011 + range * 0.00058);
    bool hidden = range < 0.9 || underRoof(at, f);
    out.position = hidden ? float4(0, 0, -1, 1) : seen(at, f);
    out.uv = q;
    out.color = f.skyLight.rgb / M_PI_F * 0.95 + f.sunColor.rgb * 0.03;
    out.alpha = 0.27 * smoothstep(0.9, 3.4, range) * (1 - smoothstep(6.0, 13.0, range) * 0.6);
    return out;
}

fragment float4 rainFragment(RainVaryings in [[stage_in]]) {
    return float4(in.color, in.alpha * (1 - in.uv.x * in.uv.x) * smoothstep(0.0, 0.25, in.uv.y) * (1 - smoothstep(0.75, 1.0, in.uv.y)));
}

/// The small crown of a drop that strikes the ground around him.
vertex RainVaryings splashVertex(uint id [[vertex_id]], uint instance [[instance_id]], constant Frame &f [[buffer(1)]], texture2d<float> heights [[texture(0)]],
                                 texture2d<float> region [[texture(5)]]) {
    RainVaryings out;
    float2 q = rainCorners[id], seed = float2(float(instance % 89), float(instance / 89)), hero = float2(f.right.w, f.up.w);
    float clock = f.eye.w / 0.24 + hash(seed) * 31, turn = floor(clock), age = clock - turn;
    float2 spot = float2(hash(seed + turn * 0.071 + 3.3), hash(seed + turn * 0.113 + 8.9)), at = hero + (fract(spot - hero / 17) - 0.5) * 17;
    float ground = max(groundAt(at, f, heights, region), 0.0f);
    // The floor of the court, and the terrace for who is up there.
    if (f.yard.z > 0 && within(at, f.yard, f)) ground = f.eye.y > f.eaves.w && within(at, f.roof, f) ? f.eaves.w : max(ground, f.eaves.z);
    float range = distance(float3(at.x, ground, at.y), f.eye.xyz), size = 0.018 + 0.05 * age;
    float3 across = normalize(cross(float3(0, 1, 0), f.forward.xyz)), world = float3(at.x, ground + 0.004, at.y) + across * q.x * size + float3(0, q.y * size * 1.1 * (1 - 0.5 * age), 0);
    out.position = underRoof(world, f) ? float4(0, 0, -1, 1) : seen(world, f);
    out.uv = float2(q.x, q.y);
    out.color = f.skyLight.rgb / M_PI_F * 1.1 + f.sunColor.rgb * 0.05;
    out.alpha = 0.5 * (1 - age) * (1 - smoothstep(7.0, 12.0, range));
    return out;
}

fragment float4 splashFragment(RainVaryings in [[stage_in]]) {
    float bowl = in.uv.x * in.uv.x, edge = abs(in.uv.y - bowl * 0.85);
    return float4(in.color, in.alpha * (1 - smoothstep(0.02, 0.24, edge)) * (1 - smoothstep(0.8, 1.0, abs(in.uv.x))));
}

/// Dry earth that a strong wind lifts from the streets: low veils that run with it and thin out.
vertex RainVaryings dustVertex(uint id [[vertex_id]], uint instance [[instance_id]], constant Frame &f [[buffer(1)]], texture2d<float> heights [[texture(0)]],
                               texture2d<float> soilMap [[texture(3)]], texture2d<float> region [[texture(5)]]) {
    RainVaryings out;
    float2 q = rainCorners[id], seed = float2(float(instance % 31), float(instance / 31)), wind = float2(0.894, 0.447), hero = float2(f.right.w, f.up.w);
    float clock = f.eye.w / (2.6 + 2.2 * hash(seed + 2.7)) + hash(seed + 0.9) * 13, turn = floor(clock), age = clock - turn;
    float2 at = float2(hash(seed + turn * 0.093 + 4.1), hash(seed + turn * 0.127 + 7.7));
    at = hero + (fract(at - hero / 30) - 0.5) * 30 + wind * (age - 0.5) * (2.6 + 2.0 * hash(seed + 6.3)) * min(f.air.z, 3.0f);
    // Only where feet keep the ground bare: 0.5 in the yards of the village, up to 1 in the middle of a way, 0 in the grass. The beach is stones.
    float worn = soilMap.sample(smoothClampSampler, (at - f.soil.xy) / f.soil.zw, level(0)).r;
    float ground = groundAt(at, f, heights, region), bare = smoothstep(0.3, 0.49, worn) * (0.6 + 0.4 * smoothstep(0.5, 0.8, worn)) * smoothstep(0.7, 2.0, ground), range = distance(float3(at.x, ground, at.y), f.eye.xyz), wide = (0.55 + 0.7 * hash(seed + 9.1)) * (0.6 + 0.9 * age);
    float3 across = normalize(cross(float3(0, 1, 0), float3(at.x, ground, at.y) - f.eye.xyz + float3(0.001, 0, 0)));
    float3 world = float3(at.x, ground - 0.03, at.y) + across * q.x * wide + float3(0, q.y * wide * (0.42 + 0.3 * age), 0);
    float much = saturate((f.air.z - 1.35) * 0.7) * saturate(1 - f.weather.y * 4) * bare;
    out.position = much < 0.01 || ground < 0.2 || range < 1.6 || (f.yard.z > 0 && within(at, f.yard, f)) ? float4(0, 0, -1, 1) : seen(world, f);
    out.uv = q;
    out.color = float3(0.47, 0.37, 0.26) * (f.skyLight.rgb + f.sunColor.rgb * 0.45) / M_PI_F;
    out.alpha = 0.55 * much * sin(age * M_PI_F) * smoothstep(1.6, 4.0, range) * (1 - smoothstep(13.0, 19.0, range));
    return out;
}

fragment float4 dustFragment(RainVaryings in [[stage_in]]) {
    float2 p = float2(in.uv.x, in.uv.y * 2 - 0.7);
    // Torn by the wind, not a round ball.
    float torn = noise(float2(in.uv.x * 2.6, in.uv.y * 3.4) + in.color.xy * 40 + in.position.xy * 0.004);
    float cloud = (1 - smoothstep(0.1, 1.0, length(p * float2(1.0, 0.8)) + (torn - 0.5) * 0.7)) * (0.55 + 0.75 * torn);
    return float4(in.color, in.alpha * cloud * smoothstep(0.0, 0.3, in.uv.y));
}

// MARK: The dust of steps, and motes in the sun

struct Puff {
    float4 at;     // its middle, half its width
    float4 look;   // how thick it is, a number of its own, the height of its ground, how old it is from 0 to 1
};

/// Whether the sun reaches a place, in the near map. For a vertex, which has no neighbours.
static float sunAt(float3 at, constant Frame &f, depth2d_array<float> map) {
    float4 p = sunSide(at, 0, f);
    if (max(abs(p.x), abs(p.y)) > 0.97f) return 0;
    return map.sample_compare(shadowSampler, float2(p.x * 0.5f + 0.5f, 0.5f - p.y * 0.5f), 0, p.z - 0.0003f, level(0));
}

struct PuffVaryings {
    float4 position [[position]];
    float2 uv;
    float3 shade, sun;       // what it has of the light around, and what the sun adds
    float high;              // over its ground
    float4 look [[flat]];
};

constant float2 puffCorners[6] = { float2(-1, -1), float2(1, -1), float2(-1, 1), float2(-1, 1), float2(1, -1), float2(1, 1) };

/// Dust that a foot lifted (GTACore/Shore/StepDust.swift). The map of the worn soil says where there is any: not in the grass, on the stones of the
/// beach or on the paving of a rich town, and nowhere as long as the ground is wet.
vertex PuffVaryings puffVertex(uint id [[vertex_id]], uint instance [[instance_id]], constant Frame &f [[buffer(1)]], constant Puff *puffs [[buffer(2)]],
                               depth2d_array<float> shadowMap [[texture(2)]], texture2d<float> soilMap [[texture(3)]]) {
    PuffVaryings out;
    Puff p = puffs[instance];
    float2 q = puffCorners[id], map = (p.at.xz - f.soil.xy) / f.soil.zw;
    float worn = soilMap.sample(smoothClampSampler, map, level(0)).r;
    // Outside of the village the ways between the towns are of earth as well.
    float dry = max(abs(map.x - 0.5f), abs(map.y - 0.5f)) > 0.5f ? 0.7f : smoothstep(0.24f, 0.45f, worn);
    dry *= smoothstep(0.7f, 2.0f, p.look.z) * saturate(1 - f.weather.y * 4);
    for (int i = 0; i < 2; i++) dry *= smoothstep(pavedTowns[i].z * 0.8f, pavedTowns[i].z, distance(p.at.xz, pavedTowns[i].xy));
    float3 away = p.at.xyz - f.eye.xyz;
    float range = max(length(away), 0.01f);
    float3 ahead = away / range, across = normalize(cross(ahead, float3(0.001f, 1, 0))), high = cross(across, ahead);
    float3 world = p.at.xyz + (across * q.x + high * q.y * 0.8f) * p.at.w;
    float thick = p.look.x * dry * smoothstep(0.7f, 1.8f, range) * (1 - smoothstep(10.0f, 14.0f, range));
    bool hidden = thick < 0.004f || underRoof(p.at.xyz, f);
    out.position = hidden ? float4(0, 0, -1, 1) : seen(world, f);
    out.uv = q;
    out.high = world.y - p.look.z;
    // The light changes slowly through it: cut sharply, the shadow of a pole would stand in the air like a board.
    float lit = hidden ? 0.0f : 0.5f * sunAt(p.at.xyz, f, shadowMap) + 0.5f * sunAt(p.at.xyz + (across * q.x + high * abs(q.y)) * (0.7f * p.at.w), f, shadowMap);
    lit *= max(1 + 0.4f * dot(q, float2(dot(across, f.sun.xyz), dot(high, f.sun.xyz))), 0.0f);
    float3 dust = float3(0.60f, 0.49f, 0.36f) / M_PI_F;
    out.shade = dust * mix(f.groundLight.rgb, f.skyLight.rgb, 0.7f);
    // Fine dust throws the light onwards: against the sun it is brightest.
    out.sun = dust * f.sunColor.rgb * lit * (0.5f + 0.9f * pow(saturate(dot(ahead, f.sun.xyz)), 4.0f));
    out.look = float4(thick, p.look.yzw);
    return out;
}

fragment float4 puffFragment(PuffVaryings in [[stage_in]]) {
    // It opens as it spreads: the same cloud, seen larger, until only shreds of it are left.
    float2 at = in.uv * (1.0f + 0.5f * in.look.w) + in.look.y;
    float torn = noise(at * 2.3f) * 0.5f + noise(at * 5.3f + 7) * 0.32f + noise(at * 11.7f + 3) * 0.18f;
    float r = length(in.uv), cloud = smoothstep(0.04f + 0.2f * in.look.w, 0.8f, 1 - r + (torn - 0.5f) * 1.1f) * (1 - smoothstep(0.7f, 1.0f, r));
    // Where it meets the ground there is no edge.
    cloud *= smoothstep(0.0f, 0.08f, in.high);
    if (cloud < 0.004f) discard_fragment();
    return float4(in.shade + in.sun * (0.45f + 1.1f * torn), saturate(in.look.x * cloud));
}

/// Motes that hang in the air around the eye. Only those that the sun reaches while the air beside them is in the shade are seen: they show the shafts of
/// light between houses, under awnings and through a door, and nothing on an open square.
vertex PuffVaryings moteVertex(uint id [[vertex_id]], uint instance [[instance_id]], constant Frame &f [[buffer(1)]], constant float &much [[buffer(2)]], depth2d_array<float> shadowMap [[texture(2)]]) {
    PuffVaryings out;
    float2 seed = float2(float(instance % 19), float(instance / 19));
    float a = hash(seed + 0.71f), b = hash(seed + 3.13f), c = hash(seed + 8.97f), t = f.eye.w;
    float3 ahead = normalize(f.forward.xyz), box = float3(4.4f, 2.6f, 4.4f), middle = f.eye.xyz + ahead * 2.3f;
    // They sink and rise and go with what is left of the wind.
    float3 own = float3(a, b, c) * box + float3(0.05f * t + 0.22f * sin(t * 0.23f + a * 40), 0.16f * sin(t * 0.17f + b * 50) + 0.03f * sin(t * 0.9f + c * 60), 0.025f * t + 0.22f * sin(t * 0.19f + c * 40));
    float3 o = fract((own - middle) / box + 0.5f) - 0.5f, at = middle + o * box;
    float edge = max(max(abs(o.x), abs(o.y)), abs(o.z)), range = distance(at, f.eye.xyz);
    float shown = (1 - smoothstep(0.36f, 0.5f, edge)) * smoothstep(0.6f, 1.3f, range);
    if (shown > 0.01f) shown *= sunAt(at, f, shadowMap);
    if (shown > 0.01f) {
        float3 side = normalize(cross(ahead, float3(0.001f, 1, 0))) * 0.8f;
        float around = sunAt(at + side, f, shadowMap) + sunAt(at - side, f, shadowMap) + sunAt(at + float3(0, 0.8f, 0), f, shadowMap);
        shown *= smoothstep(0.2f, 1.4f, 3 - around);
    }
    // One smaller than a point of the picture would flicker: it stays that size and is fainter instead.
    // In a room the dust shows at any hour, as its shafts do.
    bool inside = underRoof(at, f);
    float wide = (0.0013f + 0.0022f * a * c) * (inside ? 1.4f : 1.0f) * (1 + 0.3f * sin(t * (0.6f + b) + c * 30)), least = range * 0.00125f, half_ = max(wide, least);
    float2 q = puffCorners[id];
    float3 across = normalize(cross(at - f.eye.xyz, float3(0.001f, 1, 0))), high = normalize(cross(across, at - f.eye.xyz));
    out.high = 0;
    out.position = shown < 0.01f ? float4(0, 0, -1, 1) : seen(at + (across * q.x + high * q.y) * half_ * 1.6f, f);
    out.uv = q;
    out.shade = 0;
    float back = 1.25f - dot(normalize(at - f.eye.xyz), f.sun.xyz);
    out.sun = f.sunColor.rgb * (mix(0.13f, 0.11f / (back * sqrt(back)), 0.7f) * (inside ? 3.0f : 1.0f));
    out.look = float4(shown * min(much * (inside ? f.dust.y : 1.0f), 1.0f) * (wide * wide) / (half_ * half_), 0, 0, 0);
    return out;
}

fragment float4 moteFragment(PuffVaryings in [[stage_in]]) {
    float r = length(in.uv);
    return float4(in.sun, in.look.x * (1 - smoothstep(0.15f, 1.0f, r)));
}

// MARK: The shade around who is tormented (GTACore/Episodes/Stage/BodyMarks.swift)

struct Gloom {
    float4 at;      // his feet, and how strong it is
    float4 ground;  // how the ground rises to the east and to the south, a number of his own, his height
};

struct GloomVaryings {
    float4 position [[position]];
    float2 uv;
    float3 color;
    float4 look [[flat]];  // how much of it is seen, a number of its own, seconds
    float3 sun, world;     // what the sun adds to the dust where it shines
};

constant float2 gloomCorners[6] = { float2(-1, -1), float2(1, -1), float2(-1, 1), float2(-1, 1), float2(1, -1), float2(1, 1) };

static float3 gloomGround(Gloom g, float2 away) { return g.at.xyz + float3(away.x, dot(away, g.ground.xy), away.y); }

/// A cold shade on the ground about him, which crawls and never lies still.
vertex GloomVaryings gloomVertex(uint id [[vertex_id]], uint instance [[instance_id]], constant Frame &f [[buffer(1)]], constant Gloom *glooms [[buffer(2)]]) {
    GloomVaryings out;
    Gloom g = glooms[instance];
    float2 q = gloomCorners[id];
    float3 world = gloomGround(g, q * 1.75) + float3(0, 0.035, 0);
    out.position = seen(world, f);
    out.uv = q;
    out.color = float3(0.016, 0.022, 0.033) * f.skyLight.rgb / M_PI_F;
    out.look = float4(g.at.w * (1 - smoothstep(55.0, 80.0, distance(world, f.eye.xyz))), g.ground.z, f.eye.w, 0);
    out.sun = 0;
    out.world = world;
    return out;
}

fragment float4 gloomFragment(GloomVaryings in [[stage_in]]) {
    float r = length(in.uv), turn = atan2(in.uv.y, in.uv.x), t = in.look.z, own = in.look.y;
    float2 drift = float2(cos(turn + t * 0.23 + r * 2.1), sin(turn + t * 0.23 + r * 2.1)) * r;
    float torn = noise(drift * 3.1 + own + t * 0.11) * 0.62 + noise(drift * 7.7 - own - t * 0.19) * 0.38;
    float deep = 1 - smoothstep(0.3, 0.96, r + (torn - 0.5) * 0.7);
    return float4(in.color, in.look.x * 0.86 * deep * (1 - 0.45 * torn));
}

/// Dust that goes round his feet although no wind blows. It rises in low veils and falls apart again.
vertex GloomVaryings swirlVertex(uint id [[vertex_id]], uint instance [[instance_id]], constant Frame &f [[buffer(1)]], constant Gloom *glooms [[buffer(2)]]) {
    GloomVaryings out;
    Gloom g = glooms[instance / 16];
    float k = float(instance % 16), own = g.ground.z + k * 3.1;
    float2 q = gloomCorners[id];
    float clock = f.eye.w / (1.9 + 1.5 * hash(float2(own, 1.7))) + hash(float2(own, 4.3)) * 9, turn = floor(clock), age = clock - turn;
    float way = hash(float2(own, turn * 0.37)) * 2 * M_PI_F + age * (1.9 + 1.2 * hash(float2(own, 8.1))), out1 = 0.34 + 0.52 * hash(float2(own + turn, 2.2)) + 0.16 * age;
    float high = (0.06 + 0.62 * age * hash(float2(own, turn + 6.6))) * min(g.ground.w, 1.8f) / 1.7, wide = (0.24 + 0.24 * hash(float2(own, 9.4))) * (0.65 + 0.8 * age);
    float3 middle = gloomGround(g, float2(cos(way), sin(way)) * out1) + float3(0, high, 0);
    float3 across = normalize(cross(float3(0, 1, 0), middle - f.eye.xyz + float3(0.001, 0, 0)));
    float3 world = middle + across * q.x * wide + float3(0, q.y * wide * 0.46, 0);
    float range = distance(world, f.eye.xyz);
    out.position = seen(world, f);
    out.uv = q;
    // Less of the sun than any other dust has, and in a room only what comes in by the windows.
    float3 dust = float3(0.34, 0.30, 0.26) / M_PI_F;
    out.color = dust * f.skyLight.rgb * 0.8;
    out.sun = dust * f.sunColor.rgb * 0.2;
    out.world = world;
    out.look = float4(g.at.w * 0.8 * sin(age * M_PI_F) * smoothstep(0.9, 2.2, range) * (1 - smoothstep(38.0, 60.0, range)), own, f.eye.w, 0);
    return out;
}

fragment float4 swirlFragment(GloomVaryings in [[stage_in]], constant Frame &f [[buffer(1)]], depth2d_array<float> shadowMap [[texture(2)]]) {
    float2 p = in.uv;
    float torn = noise(p * float2(2.3, 3.6) + in.look.y * 5.3 + float2(in.look.z * 0.8, 0)) * 0.6 + noise(p * float2(5.9, 8.3) - in.look.y) * 0.4;
    float cloud = (1 - smoothstep(0.05, 1.0, length(p * float2(1.0, 1.12)) + (torn - 0.5) * 0.9)) * (0.4 + 0.9 * torn);
    return float4(in.color + in.sun * sunlight(in.world, f.sun.xyz, in.position.xy, f, shadowMap, true), in.look.x * cloud);
}

// MARK: Contact shade

/// The depth of the first sample of each pixel, where the card cannot leave it by itself (the simulator).
struct SettledDepth { float depth [[depth(any)]]; };
fragment SettledDepth settleFragment(ScreenVaryings in [[stage_in]], depth2d_ms<float> scene [[texture(0)]]) {
    SettledDepth out;
    out.depth = scene.read(uint2(in.position.xy), 0);
    return out;
}

/// Place before the camera of a pixel: x to the right, y up, z backwards. `lens`: half width and half height at one metre, nearest plane.
static float3 beforeCamera(float2 pixel, float2 size, constant float4 &lens, depth2d<float> depth) {
    float2 p = clamp(floor(pixel), float2(0.0), size - 1);
    float z = lens.z / max(depth.read(uint2(p)), 0.000004f);
    float2 at = (p + 0.5) / size * 2 - 1;
    return float3(at.x * lens.x * z, -at.y * lens.y * z, -z);
}

/// So far the sun is looked for in the dust of the air, and so far off a shaft is half as strong, in metres.
constant float airReach = 38, airFade = 12;

/// The sun in the dust of the air on the way to a place, in metres of lit air: between houses, under awnings and through an open door it draws shafts.
/// Every square of four by four sets out at sixteen depths, which `gatherFragment` brings together.
static float litAir(float2 pixel, float2 uv, float z, constant Frame &f, depth2d_array<float> map) {
    int looks = int(f.dust.x);
    if (looks < 1) return 0;
    float3 way = f.forward.xyz + f.right.xyz * (uv.x * 2 - 1) + f.up.xyz * (1 - uv.y * 2);
    uint x = uint(pixel.x) & 3, y = uint(pixel.y) & 3, turn = x ^ y;
    float start = (float((turn & 1) << 3 | (y & 1) << 2 | (turn & 2) | y >> 1) + 0.5f) / 16, end = min(z, airReach), sum = 0, all = 0;
    float2 drift = float2(0.894f, 0.447f) * f.air.y * 0.22f;
    for (int i = 0; i < looks; i++) {
        // Close to the eye a shaft is wide in the picture, so most looks are there.
        float s = (float(i) + start) / float(looks);
        float3 at = f.eye.xyz + way * (s * s * end);
        float4 p = sunSide(at, 0, f);
        uint c = max(abs(p.x), abs(p.y)) < 0.97f ? 0 : 1;
        if (c == 1) p = sunSide(at, 1, f);
        // Thick at the ground, thin over the roofs, and nowhere quite even.
        float thick = exp(-max(at.y - f.dust.w, 0.0f) * 0.2f) * (0.5f + noise((at.xz + at.y * float2(0.6f, -0.4f)) * 0.55f - drift));
        // Beyond the farther map nobody knows what stands before the sun.
        if (c == 1) thick *= 1 - smoothstep(0.82f, 0.97f, max(abs(p.x), abs(p.y)));
        // Under a roof no wind clears the air. Outside, what is close to the eye keeps its black: a veil over it would only wash it out.
        float d = s * s * end;
        thick *= f.roof.z > 0 && at.y < f.eaves.x && within(at.xz, f.roof, f) ? f.dust.y : mix(0.35f, 1.0f, smoothstep(2.0f, 10.0f, d));
        // Farther off the shafts run into each other and are only haze.
        thick /= 1 + d * d / (airFade * airFade);
        sum += map.sample_compare(shadowSampler, float2(p.x * 0.5f + 0.5f, 0.5f - p.y * 0.5f), c, p.z - 0.0002f) * thick * s;
        all += thick * s;
    }
    // Air that lies in the sun from end to end is the haze of `throughAir` already: the first tenth of lit air shows most, and all of it hardly more. It never
    // gets less with more sun, or a column of shade would shine in bright air.
    sum /= 0.43f + 5.2f * sum / max(all, 0.0001f);
    // Dust throws the light mostly onwards, so against the sun it shows most.
    float far = length(way), back = 1.25f - dot(way, f.sun.xyz) / far;
    return sum * 2 / float(looks) * end * far * mix(1.0f, 0.75f / (back * sqrt(back)), 0.65f);
}

/// How much of the light from around reaches each place, seen from the depth alone: the horizons to both sides along two lines
/// (Jimenez and others, "Practical Realtime Strategies for Accurate Indirect Occlusion"). Half the size of the picture; metres in y, and
/// in z the sun in the air before it.
fragment float4 occlusionFragment(ScreenVaryings in [[stage_in]], constant float4 &lens [[buffer(0)]], constant Frame &f [[buffer(1)]], depth2d<float> depth [[texture(0)]],
                                  depth2d_array<float> shadowMap [[texture(1)]]) {
    float2 size = float2(float(depth.get_width()), float(depth.get_height())), pixel = clamp(floor(in.position.xy) * 2 + 1, float2(1.0), size - 2);
    float3 p = beforeCamera(pixel, size, lens, depth);
    float z = -p.z;
    float air = litAir(in.position.xy, pixel / size, z, f, shadowMap);
    if (z > 90) return float4(1, min(z, 60000.0f), air, 1);
    float3 left = p - beforeCamera(pixel - float2(1, 0), size, lens, depth), right = beforeCamera(pixel + float2(1, 0), size, lens, depth) - p;
    float3 above = p - beforeCamera(pixel - float2(0, 1), size, lens, depth), below = beforeCamera(pixel + float2(0, 1), size, lens, depth) - p;
    float3 across = abs(left.z) < abs(right.z) ? left : right, down = abs(above.z) < abs(below.z) ? above : below;
    float3 n = normalize(cross(down, across)), v = normalize(-p);
    // The same sixteen turns in every square of four by four, which the next pass brings together.
    float2 cell = fmod(floor(in.position.xy), float2(4.0));
    float turn = fmod(cell.x * 5 + cell.y * 9 + fmod(cell.x * cell.y, 2.0f) * 3, 16.0f) / 16, start = fmod(cell.x * 3 + cell.y * 2, 4.0f) / 4;
    const float reach = 0.95;
    float wide = min(reach / (z * lens.y) * size.y * 0.5, size.y * 0.09), sum = 0;
    if (wide < 2) return float4(1, z, air, 1);
    for (int k = 0; k < 2; k++) {
        float a = (float(k) + turn) * M_PI_F / 2;
        float2 way = float2(cos(a), sin(a));
        float3 line = float3(way.x, way.y, 0), axis = normalize(cross(line, v)), flat = n - axis * dot(n, axis), ortho = line - v * dot(line, v);
        float whole = max(length(flat), 0.0001f), c = clamp(dot(flat, v) / whole, -1.0, 1.0), bend = (dot(ortho, flat) < 0 ? -1.0f : 1.0f) * acos(c);
        float2 high = float2(-1.0);
        for (int j = 0; j < 3; j++) {
            float far = (float(j) + 0.35 + 0.65 * start) / 3, step = max(1.5f, far * far * wide);
            float3 one = beforeCamera(pixel + float2(way.x, -way.y) * step, size, lens, depth) - p, two = beforeCamera(pixel - float2(way.x, -way.y) * step, size, lens, depth) - p;
            float d1 = max(length(one), 0.0001f), d2 = max(length(two), 0.0001f);
            high.x = max(high.x, mix(-1.0f, dot(one, v) / d1, saturate(2 - 2 * d1 / reach)));
            high.y = max(high.y, mix(-1.0f, dot(two, v) / d2, saturate(2 - 2 * d2 / reach)));
        }
        float h1 = bend + min(acos(clamp(high.x, -1.0f, 1.0f)) - bend, M_PI_F / 2), h2 = bend + max(-acos(clamp(high.y, -1.0f, 1.0f)) - bend, -M_PI_F / 2);
        sum += whole * 0.25 * ((c - cos(2 * h1 - bend) + 2 * h1 * sin(bend)) + (c - cos(2 * h2 - bend) + 2 * h2 * sin(bend)));
    }
    float open = saturate(sum / 2);
    return float4(mix(open, 1.0f, smoothstep(45.0, 90.0, z)), z, air, 1);
}

/// How much of the air before a place at `there` metres is also the air before one at `here`.
static float sameAir(float here, float there) { return saturate(1.05f - abs(min(there, airReach) - min(here, airReach)) / (0.12f * min(here, airReach) + 0.15f)) + 0.0002f; }

/// Brings the sixteen turns together, without crossing from one thing to another behind it.
fragment float4 gatherFragment(ScreenVaryings in [[stage_in]], texture2d<float> open [[texture(0)]]) {
    float2 at = floor(in.position.xy), last = float2(float(open.get_width()), float(open.get_height())) - 1;
    float z = open.read(uint2(at)).y, sum = 0, all = 0, air = 0, whole = 0;
    for (int j = -2; j < 2; j++) {
        for (int i = -2; i < 2; i++) {
            float3 q = open.read(uint2(clamp(at + float2(float(i), float(j)), float2(0.0), last))).xyz;
            float w = saturate(1.04 - abs(q.y - z) / (0.03 * z + 0.04)) + 0.0001, same = sameAir(z, q.y);
            sum += q.x * w;
            all += w;
            air += q.z * same;
            whole += same;
        }
    }
    return float4(sum / all, z, air / whole, 1);
}

/// The four nearest values of the small picture that belong to the thing in this pixel: the light from around, and the sun in the air before it.
static float2 openAt(float2 uv, float2 pixel, constant float4 &lens, texture2d<float> open, depth2d<float> depth) {
    float2 size = float2(float(open.get_width()), float(open.get_height())), at = uv * size - 0.5, low = floor(at), part = at - low;
    float z = lens.z / max(depth.read(uint2(pixel)), 0.000004f), sum = 0, all = 0, air = 0, whole = 0;
    for (int j = 0; j < 2; j++) {
        for (int i = 0; i < 2; i++) {
            float2 o = float2(float(i), float(j));
            float3 q = open.read(uint2(clamp(low + o, float2(0.0), size - 1))).xyz;
            float near = (abs(1 - o.x - part.x) + 0.02) * (abs(1 - o.y - part.y) + 0.02), w = near * (saturate(1.02 - abs(q.y - z) / (0.04 * z + 0.05)) + 0.0002), same = near * sameAir(z, q.y);
            sum += q.x * w;
            all += w;
            air += q.z * same;
            whole += same;
        }
    }
    return float2(sum / all, air / whole);
}

// MARK: Screen

/// What eyes see that hardly see: soft light, and shapes that run upwards, so that people are tall and thin like trunks.
static float3 veiled(texture2d<float> scene, float2 uv, float haze, float3 clear) {
    float wide = float(scene.get_width()) / float(scene.get_height());
    float2 reach = float2(0.017f / wide, 0.05f) * haze;
    float3 sum = clear * 0.8f;
    float all = 0.8f;
    for (int i = 0; i < 84; i++) {
        float r = sqrt((float(i) + 0.5f) / 84.0f), a = float(i) * 2.3999632f, w = 1.0f - 0.55f * r;
        sum += scene.sample(clampSampler, uv + reach * float2(cos(a), sin(a)) * r).rgb * w;
        all += w;
    }
    float3 soft = sum / all;
    // A pale glare lies over it, and the colours are weak.
    float l = luminance(soft);
    soft = mix(soft, float3(l), 0.35f * haze);
    return mix(clear, soft * (1.0f - 0.2f * haze) + float3(0.055f, 0.053f, 0.05f) * haze, saturate(haze * 6.0f));
}

/// How bright the place is to the eye, as a power of two, from 96 points of the picture. Those in the middle count most.
/// `pace` holds how much of the way the eye goes in this frame when it opens for the dark, and when it closes for the light.
fragment float4 meterFragment(ScreenVaryings in [[stage_in]], constant float4 &pace [[buffer(0)]], texture2d<float> scene [[texture(0)]], texture2d<float> before [[texture(1)]]) {
    float sum = 0, all = 0;
    for (int i = 0; i < 96; i++) {
        float r = sqrt((float(i) + 0.5f) / 96.0f), a = float(i) * 2.3999632f, w = 1.0f - 0.6f * r;
        float bright = luminance(scene.sample(clampSampler, float2(0.5f) + float2(cos(a), sin(a)) * (0.48f * r)).rgb);
        if (!isNumber(bright)) continue;
        sum += log2(clamp(bright, 0.0005f, 4096.0f)) * w;
        all += w;
    }
    float now = sum / max(all, 0.0001f), was = before.sample(clampSampler, float2(0.5f)).x;
    // An eye that has just opened knows nothing yet: what the memory held before may be no number at all, and that would stay for ever.
    if (pace.x >= 1.0f || !isNumber(was)) return float4(now, 0, 0, 1);
    return float4(mix(was, now, now < was ? pace.x : pace.y), 0, 0, 1);
}

static float2 swirled(float2 p) { return float2(0.8f * p.x - 0.6f * p.y, 0.6f * p.x + 0.8f * p.y); }

/// The last cloud of the film, which the game goes on with: the camera falls through it, and its wisps run past the edges. `cloud` is 1 inside and 0 below.
static float3 throughCloud(float3 c, float2 uv, float wide, float cloud) {
    float2 q = (uv - 0.5f) * float2(wide, 1) * mix(0.8f, 3.4f, cloud);
    // Each size is turned against the one before and pushed about by a wider one: laid on one square net, the tears showed its squares.
    q = swirled(q) + float2(noise(q * 2.3f + 17.0f), noise(q * 2.3f + 41.0f)) * 0.55f;
    float2 r = swirled(q), s = swirled(r), u = swirled(s);
    float n = noise(q * 1.7f + 3.1f) * 0.46f + noise(r * 3.9f + 11.0f) * 0.27f + noise(s * 8.7f + 5.0f) * 0.16f + noise(u * 19.0f + 23.0f) * 0.11f;
    float3 vapour = mix(float3(0.86f, 0.855f, 0.86f), float3(0.74f, 0.75f, 0.77f), uv.y) * (0.94f + 0.1f * n);
    return mix(c, vapour, smoothstep(0.0f, 0.42f, cloud * 1.5f - n));
}

/// The movement of the camera between two pictures (`OpenShutter` of the core). `before` takes a place, as its point in the picture times how far it is, and
/// how far it is, into the picture before; `lake` gives its height over the water. `amount`: how much of the way the shutter is open, the longest way
/// as a share of the height, samples, rooms. `least`: so short a way is nothing; how much longer the shutter is open at the rim; how many times its size a
/// room fades out. `frame` holds all rooms. A room has three rows, each 1 at its walls: what is in there goes along with the camera.
struct Shutter {
    float4x4 before;
    float4 lake, amount, least, frame, rooms[18];
};

/// 1 at the walls of the nearest room, less inside.
static float roomAround(float4 at, constant Shutter &s) {
    float least = 9;
    for (int i = 0; i < int(s.amount.w); i++) {
        float3 q = abs(float3(dot(s.rooms[i * 3], at), dot(s.rooms[i * 3 + 1], at), dot(s.rooms[i * 3 + 2], at)));
        least = min(least, max(q.x, max(q.y, q.z)));
    }
    return least;
}

/// What runs past the camera is drawn out along its way. He and what goes with him are not, and never give their colour to what is behind them.
static float3 drawnOut(texture2d<float> scene, depth2d<float> depth, float2 uv, float2 pixel, constant float4 &lens, constant Shutter &s, float3 clear) {
    if (s.amount.x <= 0) return clear;
    float2 size = float2(float(scene.get_width()), float(scene.get_height())), p = float2(uv.x * 2 - 1, 1 - uv.y * 2);
    float z = lens.z / max(depth.read(uint2(pixel)), 0.000004f), high = dot(s.lake, float4(p * z, z, 1));
    // Under water the depth is that of the bottom. What runs past there is the face of the lake.
    if (high < 0 && s.lake.w > 0) z *= s.lake.w / (s.lake.w - high);
    float4 at = float4(p * z, z, 1), was = s.before * at;
    float2 way = (p - was.xy / max(was.w, 0.05f)) * float2(0.5f, -0.5f) * s.amount.x * (1 + s.least.y * dot(p, p)) * smoothstep(1.0f, s.least.z, roomAround(at, s));
    float far = length(way * size) / size.y, drawn = min(max(far - s.least.x, 0.0f), s.amount.y);
    if (drawn <= 0) return clear;
    way *= drawn / far;
    bool isNear = abs(p.x - s.frame.x) < s.frame.z && abs(p.y - s.frame.y) < s.frame.w;
    int samples = int(s.amount.z);
    float3 sum = 0;
    for (int i = 0; i < samples; i++) {
        float2 q = uv + way * ((float(i) + 0.5f) / float(samples) - 0.5f);
        float3 c = scene.sample(clampSampler, q).rgb;
        // One point without a number would go over into every line that passes it.
        if (!isNumber(c.r + c.g + c.b)) c = clear;
        if (isNear) {
            float2 there = clamp(floor(q * size), float2(0.0f), size - 1), n = float2(q.x * 2 - 1, 1 - q.y * 2);
            float d = lens.z / max(depth.read(uint2(there)), 0.000004f);
            if (d < z && roomAround(float4(n * d, d, 1), s) < 1.1f) c = clear;
        }
        sum += c;
    }
    return sum / float(samples);
}

/// ACES fit used by three.js, then the sRGB curve: the targets here are plain 8-bit.
fragment float4 toneFragment(ScreenVaryings in [[stage_in]], constant float4 &lens [[buffer(0), function_constant(shaded)]], constant float4 &grade [[buffer(1)]],
                             constant float4 &dust [[buffer(2), function_constant(shaded)]], constant Shutter &shutter [[buffer(3), function_constant(shaded)]],
                             texture2d<float> scene [[texture(0)]],
                             texture2d<float> open [[texture(1), function_constant(shaded)]], depth2d<float> depth [[texture(2), function_constant(shaded)]],
                             texture2d<float> meter [[texture(3)]]) {
    const float3x3 toFilm = float3x3(float3(0.59719, 0.07600, 0.02840), float3(0.35458, 0.90834, 0.13383), float3(0.04823, 0.01566, 0.83777));
    const float3x3 toScreen = float3x3(float3(1.60475, -0.10208, -0.00327), float3(-0.53108, 1.10813, -0.07276), float3(-0.07367, -0.00605, 1.07602));
    float3 light = scene.sample(clampSampler, in.uv).rgb;
    if (!isNumber(light.r + light.g + light.b)) light = 0;
    float haze = grade.z;
    if (haze > 0.002f) light = veiled(scene, in.uv, haze, light);
    else if (shaded) light = drawnOut(scene, depth, in.uv, in.position.xy, lens, shutter, light);
    if (shaded && haze < 0.4f) {
        // The sun is not held back by what stands close, so bright places keep most of theirs.
        float2 o = openAt(in.uv, in.position.xy, lens, open, depth);
        light *= pow(float3(mix(o.x, 1.0f, 0.42 * saturate(luminance(light) * 1.5))), float3(1.22, 1.3, 1.36));
        // Dust in the sun, which never shines like a lamp: the more of it, the less each metre adds.
        light += dust.rgb * (o.y / (1 + o.y * 0.2f)) * (1 - haze * 2.5f);
    }
    // A street by day measures -2.5, the lake in a storm -3.8, the hall of the synagogue -4.4 and a room at night -5.9.
    // In a dark place the eye opens. By the moon it opens less, so that the night stays night.
    float place = meter.sample(clampSampler, float2(0.5f)).x;
    light *= exp2(clamp((-3.0f - place) * 0.68f, 0.0f, mix(1.35f, 0.95f, grade.y)));
    float3 c = toFilm * (light * 1.16 / 0.6);
    c = (c * (c + 0.0245786) - 0.000090537) / (c * (0.983729 * c + 0.4329510) + 0.238081);
    c = saturate(toScreen * c);
    c = select(1.055 * pow(c, 1 / 2.4) - 0.055, c * 12.92, c <= 0.0031308);
    // The print: deeper shadows, warm lights and a darker frame.
    float grey = luminance(c);
    c = mix(c, c * c * (3 - 2 * c), 0.14);
    c += mix(float3(-0.002, 0.000, 0.004), float3(0.016, 0.006, -0.014), smoothstep(0.12, 0.78, grey));
    // The print of the day, measured on the film that is the model of the game: middle tones a fifth darker, shade without brown, muted dyes.
    float deep = grade.x, tone = max(luminance(c), 0.0f);
    c *= mix(1.0f, pow(max(tone, 0.13f), 0.27f), deep);
    tone = luminance(c);
    c = mix(float3(tone), c, mix(1.0f, mix(0.72f, 0.9f, smoothstep(0.08f, 0.5f, tone)), deep));
    c += float3(-0.007, 0.0, 0.010) * deep * (1 - smoothstep(0.04, 0.4, tone));
    // By the moon the eye loses colours, the dark ones first, and keeps those of a flame.
    float flame = smoothstep(0.02f, 0.2f, c.r - c.b);
    c = mix(c, tone * float3(0.86, 0.99, 1.24), grade.y * 0.52f * (1 - flame));
    float2 corner = in.uv - 0.5;
    c *= 1 - 0.2 * smoothstep(0.2, 0.9, dot(corner, corner) * 1.7);
    // The black of a print is never empty: the darkest twentieth of the model film lies at 23 to 27 of 255. What is dark keeps its colour, and by the moon the night stays black.
    tone = max(luminance(c), 0.0f);
    float low = min(1.0f - grade.x, 0.46f), lift = (11.0f + 26.0f * low * low) * (1.0f - grade.y) / 255.0f;
    c += lift * exp(-tone * 10.6f) * (max(c, 0.0f) + 0.03f) / (tone + 0.03f);
    if (grade.w > 0) c = throughCloud(c, in.uv, float(scene.get_width()) / float(scene.get_height()), grade.w);
    return float4(saturate(c) + (hash(in.position.xy) - 0.5) / 255, 1);
}

fragment float4 copyFragment(ScreenVaryings in [[stage_in]], texture2d<float> image [[texture(0)]]) {
    return float4(image.sample(clampSampler, in.uv).rgb, 1);
}
