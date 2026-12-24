#include <metal_stdlib>
using namespace metal;

// The scene is 874 x 404 points, seen from 1100 points away. Screens expect colours already encoded, and blend them that way.
constant float eye = 1100, nearest = 100, farthest = 3000;
static float4 project(float3 p) {
    float away = eye - p.z;
    return float4(p.x * eye / 437, p.y * eye / 202, farthest / (farthest - nearest) * (away - nearest), away);
}
static float3 encode(float3 c) { return select(1.055 * pow(max(c, 1e-6), 1 / 2.4) - .055, c * 12.92, c <= .0031308); }

// MARK: Pictures

struct Picture { float3 middle; float2 size; float opacity, dim; };
struct PictureSpot { float4 position [[position]]; float2 at; };

vertex PictureSpot pictureCorner(uint id [[vertex_id]], constant Picture &picture [[buffer(0)]]) {
    float2 c = float2(id & 1, id >> 1);
    return { project(picture.middle + float3((c.x - .5) * picture.size.x, (.5 - c.y) * picture.size.y, 0)), c };
}
fragment float4 pictureColor(PictureSpot in [[stage_in]], constant Picture &picture [[buffer(0)]], texture2d<float> image [[texture(0)]]) {
    constexpr sampler smooth(filter::linear, mip_filter::linear, address::clamp_to_edge);
    float4 c = image.sample(smooth, in.at) * picture.opacity;
    return float4(c.rgb * picture.dim, c.a);
}

// MARK: Shell

struct Corner { float4 place [[attribute(0)]]; float4 normal [[attribute(1)]]; float2 paint [[attribute(2)]]; };
struct Solid { float3x3 turn; float3 middle; float3 tint; float cracks, heat, glow, dim, sharpness; int surface; };
struct Spot { float4 position [[position]]; float3 place, normal; float2 paint; };
enum { painted, bare, flat };

vertex Spot shellCorner(Corner in [[stage_in]], constant Solid &solid [[buffer(1)]]) {
    float3 p = solid.middle + solid.turn * (in.place.xyz * (32767.0 / 16384));
    return { project(p), p, solid.turn * in.normal.xyz, in.paint * 2 };
}

static float gloss(float3 n, float3 v, float3 l, float rough) {
    float a = rough * rough, a2 = a * a; float3 h = normalize(l + v);
    float nl = saturate(dot(n, l)), nv = saturate(dot(n, v)), nh = saturate(dot(n, h)), vh = saturate(dot(v, h));
    float f = exp2((-5.55473 * vh - 6.98316) * vh), d = nh * nh * (a2 - 1) + 1;
    float seen = .5 / max(nl * sqrt(a2 + (1 - a2) * nv * nv) + nv * sqrt(a2 + (1 - a2) * nl * nl), 1e-6);
    return (.04 * (1 - f) + f) * seen * a2 / (M_PI_F * d * d);
}
static float reflected(float3 n, float3 v, float rough) {
    float4 r = rough * float4(-1, -.0275, -.572, .022) + float4(1, .0425, 1.04, -.04);
    float a = min(r.x * r.x, exp2(-9.28 * saturate(dot(n, v)))) * r.x + r.y;
    float2 fab = float2(-1.04, 1.04) * a + r.zw;
    return .04 * fab.x + fab.y;
}
/// The room around the egg: 0 is for matt surfaces, 1 for glaze, 2 for paint.
static float3 around(texture2d_array<float> room, float3 d, uint blur) {
    constexpr sampler s(filter::linear, s_address::repeat, t_address::clamp_to_edge);
    return room.sample(s, float2(atan2(d.x, d.z) / (2 * M_PI_F) + .5, acos(clamp(d.y, -1.0, 1.0)) / M_PI_F), blur).rgb * .62;
}

fragment float4 shellColor(Spot in [[stage_in]], bool front [[front_facing]], constant Solid &solid [[buffer(1)]],
                           texture2d<float> paint [[texture(0)]], texture2d<float> relief [[texture(1)]], texture2d<float> cracks [[texture(2)]], texture2d_array<float> room [[texture(3)]]) {
    constexpr sampler s(filter::linear, mip_filter::linear, s_address::repeat, t_address::clamp_to_edge, max_anisotropy(8));
    constexpr sampler exact(filter::linear, s_address::repeat, t_address::clamp_to_edge);
    float3 color = solid.tint, light = 0;
    if (solid.surface != flat) {
        float3 smooth = normalize(in.normal), n = smooth, v = normalize(float3(0, 0, eye) - in.place), l = normalize(float3(-3, 4, 5)), glow = solid.glow * float3(1, .456, .144);
        float3 sun = float3(1, .761, .527) * 1.9;
        float rough = .85;
        if (solid.surface == painted) {
            rough = .5;
            color *= paint.sample(s, in.paint).rgb;
            // Paint lies a little thicker than the bare shell.
            float2 dx = dfdx(in.paint), dy = dfdy(in.paint); float h = relief.sample(s, in.paint).r;
            float2 rise = float2(relief.sample(s, in.paint + dx).r - h, relief.sample(s, in.paint + dy).r - h) * 1.6 * solid.sharpness;
            float3 sx = normalize(dfdx(in.place)), sy = normalize(dfdy(in.place)), r1 = cross(sy, n), r2 = cross(n, sx); float det = dot(sx, r1);
            n = normalize(abs(det) * n - sign(det) * (rise.x * r1 + rise.y * r2));
            // Red is how close a crack runs, green when it opens, blue whether it is a hairline.
            float4 c = cracks.sample(exact, in.paint); float gone = (1 - c.r) * .03, open = step(c.g, solid.cracks) * step(.0001, solid.cracks);
            float wide = mix(mix(.0085, .0145, smoothstep(0, .5, solid.cracks - c.g)), .0085, c.b);
            float line = open * (1 - smoothstep(wide * .55, wide, gone)), edge = open * (1 - c.b) * (1 - smoothstep(wide, wide * 1.6, gone));
            color = mix(mix(color, float3(.86, .8, .72), edge * .5), float3(.045, .02, .03), line);
            glow += float3(1, .56, .2) * line * (1 - c.b * .5) * solid.heat;
        }
        float3 r = normalize(mix(reflect(-v, n), n, rough * rough));
        light = color / M_PI_F * saturate(dot(n, l)) * sun + color * around(room, n, 0) * .96;
        light += gloss(n, v, l, rough) * saturate(dot(n, l)) * sun + reflected(n, v, rough) * around(room, r, solid.surface == painted ? 2 : 0) + glow;
        if (solid.surface == painted) {
            float f = .04 + .96 * exp2((-5.55473 * saturate(dot(smooth, v)) - 6.98316) * saturate(dot(smooth, v)));
            float3 shine = gloss(smooth, v, l, .32) * saturate(dot(smooth, l)) * sun + reflected(smooth, v, .32) * around(room, normalize(mix(reflect(-v, smooth), smooth, .1024)), 1);
            light = light * (1 - .45 * f) + shine * .45;
        }
        color = light;
    }
    // Keeps strong colours from washing out where the light is bright (Khronos neutral).
    color *= .92;
    float low = min(color.r, min(color.g, color.b)); color -= low < .08 ? low - 6.25 * low * low : .04;
    float peak = max(color.r, max(color.g, color.b));
    if (peak >= .76) { float next = 1 - .0576 / (peak + .24 - .76); color *= next / peak; color = mix(color, float3(next), 1 - 1 / (.15 * (peak - next) + 1)); }
    return float4(encode(saturate(color)) * solid.dim, 1);
}
