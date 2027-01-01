#include <metal_stdlib>
using namespace metal;
#include <SceneKit/scn_metal>

// Jedna kontinuirana zemlja. Uzorak se uzima s nasumičnim pomakom i okretom,
// pa se ista slika ne slaže u rešetku. Isto vrijedi za gornju plohu i okomite bokove kopna.
// Pokrov 3×3 unutar ćelije miješa travu (trava i plodna) i obalu rijeke/mora. Ćelija ostaje jedinica gradnje.
// Pijesak je blago valovit. Kamen i željezna ruda koriste postojeće slike stijene i hrđe, ne ravne ploče.
// Trava ima duže nagnute vlati. Kamen i ruda imaju jači reljef na vrhu i na vidljivom boku.

struct EarthUniforms {
    float2 origin;
    float2 mapSize;
    float preview;
    float previewSize;
    float tileCount;
    float2 pad;
};

struct EarthNodeBuffer {
    float4x4 modelTransform;
    float4x4 modelViewProjectionTransform;
};

struct EarthVertexIn {
    float3 position [[attribute(SCNVertexSemanticPosition)]];
    float3 normal [[attribute(SCNVertexSemanticNormal)]];
};

struct EarthVertexOut {
    float4 position [[position]];
    float3 worldPos;
    float3 worldNormal;
    float3 localPos;
    float3 localNormal;
};

vertex EarthVertexOut feudalismEarthVertex(EarthVertexIn in [[stage_in]],
                                           constant SCNSceneBuffer& scn_frame [[buffer(0)]],
                                           constant EarthNodeBuffer& scn_node [[buffer(1)]]) {
    EarthVertexOut out;
    float4 world = scn_node.modelTransform * float4(in.position, 1.0);
    out.position = scn_frame.viewProjectionTransform * world;
    out.worldPos = world.xyz;
    out.worldNormal = normalize((scn_node.modelTransform * float4(in.normal, 0.0)).xyz);
    out.localPos = in.position;
    out.localNormal = in.normal;
    return out;
}

static float earthHash(float2 p) {
    return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453);
}

static float earthNoise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    float a = earthHash(i);
    float b = earthHash(i + float2(1.0, 0.0));
    float c = earthHash(i + float2(0.0, 1.0));
    float d = earthHash(i + float2(1.0, 1.0));
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

static float earthFbm(float2 p) {
    return earthNoise(p) * 0.55 + earthNoise(p * 2.13) * 0.3 + earthNoise(p * 4.27) * 0.15;
}

static float2 atlasUV(float2 uv, int index, float slices) {
    float n = max(slices, 1.0);
    float slice = 1.0 / n;
    // Unutar jednog reza atlasa, da rub ne povuče susjednu varijantu.
    float inset = 0.5 / 1024.0;
    float localX = inset + fract(uv.x) * (1.0 - 2.0 * inset);
    float localY = inset + fract(uv.y) * (1.0 - 2.0 * inset);
    return float2(localX * slice + float(index) * slice, localY);
}

static float3 sampleSoil(texture2d<float> atlas, float2 uv, int index, float slices) {
    constexpr sampler smp(filter::linear, address::clamp_to_edge);
    return atlas.sample(smp, atlasUV(uv, index, slices)).rgb;
}

static float2 earthHash2(float2 p) {
    return float2(earthHash(p), earthHash(p + float2(19.7, 7.3)));
}

/// Svaki vrh trokutaste mreže dobiva svoj pomak i okret, pa se isti uzorak ne slaže u rešetku.
static float3 sampleSoilAtCorner(texture2d<float> atlas, float2 uv, float2 corner, int index, float slices) {
    float2 h = earthHash2(corner);
    float angle = h.x * 6.2831853;
    float c = cos(angle);
    float s = sin(angle);
    float2 turned = float2(c * uv.x - s * uv.y, s * uv.x + c * uv.y);
    float2 offset = float2(h.y, earthHash(corner + float2(3.1, 11.4)));
    return sampleSoil(atlas, turned + offset, index, slices);
}

static float3 stochasticSoil(texture2d<float> atlas, float2 uv, int index, float slices) {
    float2 skewed = float2(uv.x + uv.y * 0.5, uv.y * 0.8660254);
    float2 cell = floor(skewed);
    float2 f = fract(skewed);
    float2 v1;
    float2 v2;
    float2 v3;
    float3 weights;
    if (f.x + f.y < 1.0) {
        v1 = cell;
        v2 = cell + float2(1.0, 0.0);
        v3 = cell + float2(0.0, 1.0);
        weights = float3(1.0 - f.x - f.y, f.x, f.y);
    } else {
        v1 = cell + float2(1.0, 1.0);
        v2 = cell + float2(1.0, 0.0);
        v3 = cell + float2(0.0, 1.0);
        weights = float3(f.x + f.y - 1.0, 1.0 - f.y, 1.0 - f.x);
    }
    weights = pow(max(weights, float3(0.0)), float3(3.0));
    weights /= max(weights.x + weights.y + weights.z, 1e-4);
    float3 c1 = sampleSoilAtCorner(atlas, uv, v1, index, slices);
    float3 c2 = sampleSoilAtCorner(atlas, uv, v2, index, slices);
    float3 c3 = sampleSoilAtCorner(atlas, uv, v3, index, slices);
    return c1 * weights.x + c2 * weights.y + c3 * weights.z;
}

static float grassHash(float2 p) {
    return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453);
}

/// Nijansa vlati: tamna baza, svjetliji vrh. Više zelenih nijansi, ne jedna boja.
static float3 grassShade(float salt, float along) {
    float pick = grassHash(float2(salt, 2.3));
    float3 deep = float3(0.11, 0.30, 0.08);
    float3 mid = float3(0.24, 0.50, 0.14);
    float3 bright = float3(0.38, 0.64, 0.18);
    float3 olive = float3(0.30, 0.42, 0.12);
    float3 body = pick < 0.33 ? deep : (pick < 0.66 ? mid : (pick < 0.88 ? bright : olive));
    body *= mix(0.82, 1.12, grassHash(float2(salt, 8.1)));
    float3 tip = mix(float3(0.50, 0.72, 0.22), float3(0.68, 0.80, 0.30), grassHash(float2(salt, 5.5)));
    return mix(body, tip, smoothstep(0.45, 1.0, along));
}

struct GrassSample {
    float3 color;
    float2 slope;
};

/// Trava na zelenoj plohi: duže nagnute vlati, greben i sjena uz rub da vlat čita kao 3D.
static GrassSample grassCover(float2 xz) {
    const float cell = 0.11;
    const int reach = 3;
    float2 origin = floor(xz / cell);
    float clump = earthFbm(xz * 0.55);
    float micro = grassHash(floor(xz * 41.0));
    float3 ground = mix(float3(0.12, 0.26, 0.08), float3(0.22, 0.40, 0.13), micro);
    ground = mix(ground, float3(0.18, 0.36, 0.11), clump);
    ground *= mix(0.72, 1.0, clump);

    float best = 0.0;
    float3 blade = ground;
    float2 slope = float2(0.0);
    float aa = max(fwidth(xz.x), fwidth(xz.y));

    for (int j = -reach; j <= reach; ++j) {
        for (int i = -reach; i <= reach; ++i) {
            float2 cellId = origin + float2(i, j);
            for (int which = 0; which < 2; ++which) {
                float salt = cellId.x * 13.1 + cellId.y * 7.7 + float(which) * 19.0;
                float2 jitter = float2(grassHash(cellId + float(which) * 3.0), grassHash(cellId + float2(4.2, float(which))));
                float2 base = (cellId + jitter) * cell;
                float ang = grassHash(float2(salt, 1.7)) * 6.2831853;
                float bend = (grassHash(float2(salt, 4.4)) - 0.5) * 1.15;
                float2 dir = float2(cos(ang), sin(ang));
                float2 perp = float2(-dir.y, dir.x);
                float len = mix(which == 0 ? 0.18 : 0.12, which == 0 ? 0.36 : 0.24, grassHash(float2(salt, 6.2)));
                float width = mix(0.016, 0.034, grassHash(float2(salt, 9.4)));

                float2 rel = xz - base;
                float along0 = dot(rel, dir);
                float t0 = along0 / len;
                float2 bent = rel - perp * bend * t0 * t0 * len;
                float along = dot(bent, dir);
                float signedSide = dot(bent, perp);
                float side = abs(signedSide);
                float t = along / len;
                if (t < -0.02 || t > 1.02) { continue; }

                float taper = 1.0 - smoothstep(0.0, 1.0, saturate(t));
                taper = taper * taper;
                float halfW = width * max(taper, 0.04);
                float cover = 1.0 - smoothstep(0.0, aa * 1.15 + 0.0012, side - halfW);
                if (cover <= best) { continue; }
                best = cover;
                float ridge = 1.0 - saturate(side / max(halfW, 1e-4));
                float volume = mix(0.52, 1.26, ridge * ridge);
                float leanShade = mix(0.82, 1.12, saturate(0.5 + signedSide * 10.0));
                blade = grassShade(salt, saturate(t)) * volume * leanShade;
                blade *= mix(0.78, 1.16, saturate(t) * ridge);
                slope = perp * signedSide * 16.0 + dir * (saturate(t) - 0.28) * 1.35;
            }
        }
    }
    GrassSample sample;
    sample.color = mix(ground, blade, best);
    // Tamnije podnožje, svjetliji vrh i sjena između vlati daju travi volumen.
    sample.color *= mix(0.64, 1.18, best);
    sample.slope = slope * best;
    return sample;
}

static float3 sampleRepeat(texture2d<float> tex, float2 uv) {
    constexpr sampler smp(filter::linear, address::repeat);
    return tex.sample(smp, uv).rgb;
}

static float sampleRepeatGray(texture2d<float> tex, float2 uv) {
    constexpr sampler smp(filter::linear, address::repeat);
    return tex.sample(smp, uv).r;
}

static float3 sampleTexAtCorner(texture2d<float> tex, float2 uv, float2 corner) {
    float2 h = earthHash2(corner);
    float angle = h.x * 6.2831853;
    float c = cos(angle);
    float s = sin(angle);
    float2 turned = float2(c * uv.x - s * uv.y, s * uv.x + c * uv.y);
    float2 offset = float2(h.y, earthHash(corner + float2(3.1, 11.4)));
    return sampleRepeat(tex, turned + offset);
}

static float sampleGrayAtCorner(texture2d<float> tex, float2 uv, float2 corner) {
    float2 h = earthHash2(corner);
    float angle = h.x * 6.2831853;
    float c = cos(angle);
    float s = sin(angle);
    float2 turned = float2(c * uv.x - s * uv.y, s * uv.x + c * uv.y);
    float2 offset = float2(h.y, earthHash(corner + float2(3.1, 11.4)));
    return sampleRepeatGray(tex, turned + offset);
}

static float3 stochasticTex(texture2d<float> tex, float2 uv) {
    float2 skewed = float2(uv.x + uv.y * 0.5, uv.y * 0.8660254);
    float2 cell = floor(skewed);
    float2 f = fract(skewed);
    float2 v1;
    float2 v2;
    float2 v3;
    float3 weights;
    if (f.x + f.y < 1.0) {
        v1 = cell;
        v2 = cell + float2(1.0, 0.0);
        v3 = cell + float2(0.0, 1.0);
        weights = float3(1.0 - f.x - f.y, f.x, f.y);
    } else {
        v1 = cell + float2(1.0, 1.0);
        v2 = cell + float2(1.0, 0.0);
        v3 = cell + float2(0.0, 1.0);
        weights = float3(f.x + f.y - 1.0, 1.0 - f.y, 1.0 - f.x);
    }
    weights = pow(max(weights, float3(0.0)), float3(3.0));
    weights /= max(weights.x + weights.y + weights.z, 1e-4);
    float3 c1 = sampleTexAtCorner(tex, uv, v1);
    float3 c2 = sampleTexAtCorner(tex, uv, v2);
    float3 c3 = sampleTexAtCorner(tex, uv, v3);
    return c1 * weights.x + c2 * weights.y + c3 * weights.z;
}

static float stochasticGray(texture2d<float> tex, float2 uv) {
    float2 skewed = float2(uv.x + uv.y * 0.5, uv.y * 0.8660254);
    float2 cell = floor(skewed);
    float2 f = fract(skewed);
    float2 v1;
    float2 v2;
    float2 v3;
    float3 weights;
    if (f.x + f.y < 1.0) {
        v1 = cell;
        v2 = cell + float2(1.0, 0.0);
        v3 = cell + float2(0.0, 1.0);
        weights = float3(1.0 - f.x - f.y, f.x, f.y);
    } else {
        v1 = cell + float2(1.0, 1.0);
        v2 = cell + float2(1.0, 0.0);
        v3 = cell + float2(0.0, 1.0);
        weights = float3(f.x + f.y - 1.0, 1.0 - f.y, 1.0 - f.x);
    }
    weights = pow(max(weights, float3(0.0)), float3(3.0));
    weights /= max(weights.x + weights.y + weights.z, 1e-4);
    return sampleGrayAtCorner(tex, uv, v1) * weights.x
        + sampleGrayAtCorner(tex, uv, v2) * weights.y
        + sampleGrayAtCorner(tex, uv, v3) * weights.z;
}

/// Blage dine: val dug oko 1.4 m i sitniji nabor. Visina mape se ne diže.
static float duneCrest(float2 xz) {
    float warp = earthFbm(xz * 0.18);
    float longWave = sin(xz.x * 4.35 + xz.y * 1.55 + warp * 3.6);
    float cross = sin(xz.x * 1.15 - xz.y * 3.70 + warp * 2.1);
    float grain = earthFbm(xz * 2.4);
    return longWave * 0.62 + cross * 0.24 + (grain - 0.5) * 0.28;
}

static float3 sandDune(float2 xz) {
    float crest = duneCrest(xz);
    float shade = crest * 0.5 + 0.5;
    float3 trough = float3(0.42, 0.31, 0.16);
    float3 ridge = float3(0.60, 0.46, 0.24);
    float3 sand = mix(trough, ridge, smoothstep(0.18, 0.86, shade));
    sand *= mix(0.88, 1.04, earthFbm(xz * 1.7));
    return sand;
}

/// Grbava gromada: visoko u sredini, nisko na spoju. Daje kamenu volumen, ne ravnu ploču.
static float rockLumpHeight(float2 xz) {
    const float cell = 0.38;
    float2 g = xz / cell;
    float2 origin = floor(g);
    float best = 8.0;
    float peak = 0.35;
    for (int j = -1; j <= 1; ++j) {
        for (int i = -1; i <= 1; ++i) {
            float2 id = origin + float2(i, j);
            float2 jitter = earthHash2(id);
            float2 center = id + 0.14 + jitter * 0.72;
            float d = length(g - center);
            if (d < best) {
                best = d;
                peak = 0.32 + earthHash(id + float2(5.1, 2.7)) * 0.68;
            }
        }
    }
    float dome = saturate(1.0 - best * 1.22);
    dome = dome * dome * (3.0 - 2.0 * dome);
    return peak * dome;
}

static float rockHeightField(texture2d<float> rockHeight, float2 xz, float scale) {
    float texH = stochasticGray(rockHeight, xz * scale);
    float lump = rockLumpHeight(xz);
    float grain = earthFbm(xz * 4.6);
    return saturate(texH * 0.48 + lump * 0.40 + grain * 0.12);
}

static float3 stoneRock(texture2d<float> rock, texture2d<float> rockHeight, float2 xz) {
    float3 color = stochasticTex(rock, xz * 0.42);
    float height = rockHeightField(rockHeight, xz, 0.42);
    float hx = rockHeightField(rockHeight, xz + float2(0.024, 0.0), 0.42);
    float hz = rockHeightField(rockHeight, xz + float2(0.0, 0.024), 0.42);
    float bump = saturate(0.50 + (height - hx) * 14.5 + (height - hz) * 12.8);
    float crack = smoothstep(0.46, 0.14, height);
    float ridge = smoothstep(0.42, 0.86, height);
    color *= mix(0.34, 1.48, height);
    color *= mix(0.52, 1.32, bump);
    color *= mix(0.78, 1.10, ridge);
    color = mix(color, float3(0.28, 0.27, 0.25), crack * 0.36);
    color = mix(color, float3(0.34, 0.33, 0.31), 0.10);
    return color;
}

static float3 ironOre(texture2d<float> rock, texture2d<float> rockHeight, texture2d<float> rust, float2 xz) {
    float3 stone = stochasticTex(rock, xz * 0.48);
    float3 rustC = stochasticTex(rust, xz * 0.37);
    float height = rockHeightField(rockHeight, xz, 0.48);
    float hx = rockHeightField(rockHeight, xz + float2(0.024, 0.0), 0.48);
    float hz = rockHeightField(rockHeight, xz + float2(0.0, 0.024), 0.48);
    float bump = saturate(0.50 + (height - hx) * 13.6 + (height - hz) * 12.0);
    float ridge = smoothstep(0.40, 0.84, height);
    float3 ore = mix(stone * float3(0.58, 0.46, 0.40), rustC, 0.58);
    ore = mix(ore, float3(0.28, 0.10, 0.08), saturate(rustC.r - rustC.g) * 0.35);
    ore *= mix(0.36, 1.42, height);
    ore *= mix(0.54, 1.30, bump);
    ore *= mix(0.80, 1.12, ridge);
    return ore;
}

static float3 reliefOnTop(float3 baseN, float h0, float hx, float hz, float strength) {
    return normalize(float3(baseN.x + (h0 - hx) * strength, baseN.y, baseN.z + (h0 - hz) * strength));
}

static float3 reliefOnSide(float3 baseN, float3 localNormal, float h0, float ha, float hb, float strength) {
    float3 tangent = abs(localNormal.x) >= abs(localNormal.y) ? float3(0.0, 0.0, -1.0) : float3(1.0, 0.0, 0.0);
    float3 up = float3(0.0, 1.0, 0.0);
    return normalize(baseN + tangent * (h0 - ha) * strength + up * (h0 - hb) * strength);
}

fragment float4 feudalismEarthFragment(EarthVertexOut in [[stage_in]],
                                       constant SCNSceneBuffer& scn_frame [[buffer(0)]],
                                       constant EarthUniforms& earth [[buffer(3)]],
                                       texture2d<float> colors [[texture(0)]],
                                       texture2d<float> splat [[texture(1)]],
                                       texture2d<float> cover [[texture(2)]],
                                       texture2d<float> mineral [[texture(3)]],
                                       texture2d<float> rock [[texture(4)]],
                                       texture2d<float> rockHeight [[texture(5)]],
                                       texture2d<float> rust [[texture(6)]],
                                       bool frontFacing [[front_facing]]) {
    // Mesh drži visinu u lokalnom Z; teren se rotira za -90° oko X.
    // Bok se prepoznaje u lokalnom prostoru, da test ne ovisi o rotaciji čvora.
    // Lokalni Y = −map Z, zato je map Z = −localPos.y.
    float2 mapXZ = float2(in.localPos.x, -in.localPos.y);
    float2 texCoord = mapXZ;
    bool side = abs(in.localNormal.z) < 0.55;
    if (side) {
        float along = abs(in.localNormal.x) >= abs(in.localNormal.y) ? in.localPos.y : in.localPos.x;
        texCoord = float2(along, in.localPos.z);
    }
    float slices = max(earth.tileCount, 1.0);
    constexpr sampler splatSmp(filter::linear, address::clamp_to_edge);
    float2 splatUV = (mapXZ - earth.origin) / max(earth.mapSize, float2(1e-3));
    splatUV = float2(saturate(splatUV.x), 1.0 - saturate(splatUV.y));
    float3 splatW = splat.sample(splatSmp, splatUV).rgb;

    float nA = earthFbm(texCoord * 0.038);
    float nB = earthFbm(texCoord * 0.026 + 8.4);
    float w0 = smoothstep(0.57, 0.80, nA);
    float w1 = smoothstep(0.60, 0.82, nB);
    w0 = min(w0, 0.55);
    w1 = min(w1, 0.55);
    float extra = w0 + w1;
    if (extra > 1.05) {
        w0 *= 1.05 / extra;
        w1 *= 1.05 / extra;
    }
    float3 noiseW = float3(w0, w1, 1.0);
    noiseW /= max(noiseW.x + noiseW.y + noiseW.z, 1e-4);
    float blendSplat = earth.preview < 0.5 ? 0.88 : 0.35;
    float3 weights = mix(noiseW, splatW, blendSplat);
    weights /= max(weights.x + weights.y + weights.z, 1e-4);

    int layerCount = min(8, max(1, int(slices + 0.5)));
    float3 rgb = float3(0.0);
    float weightSum = 0.0;
    for (int i = 0; i < 8; ++i) {
        if (i >= layerCount) { break; }
        float wi = (i < 3) ? weights[i] : (1.0 / float(layerCount));
        if (layerCount == 1) { wi = 1.0; }
        rgb += stochasticSoil(colors, texCoord * 0.22, i, slices) * wi;
        weightSum += wi;
    }
    rgb /= max(weightSum, 1e-4);

    float macro = earthFbm(texCoord * 0.012);
    rgb *= mix(0.80, 1.14, macro);
    rgb = mix(rgb, rgb * float3(1.06, 0.97, 0.88), (macro - 0.5) * 0.35);

    // 3×3 pokrov: trava i obala se miješaju unutar ćelije, bez nove mreže za gradnju.
    constexpr sampler coverSmp(filter::linear, address::clamp_to_edge);
    float3 coverW = cover.sample(coverSmp, splatUV).rgb;
    float3 mineralW = mineral.sample(coverSmp, splatUV).rgb;
    float sandW = saturate(mineralW.r);
    float stoneW = saturate(mineralW.g);
    float ironW = saturate(mineralW.b);
    float mineralCover = max(sandW, max(stoneW, ironW));
    float grassW = side ? 0.0 : saturate(coverW.r) * (1.0 - mineralCover);
    float riverBank = saturate(coverW.g) * (1.0 - mineralCover);
    float seaBank = saturate(coverW.b) * (1.0 - mineralCover);
    float3 n = normalize(in.worldNormal);
    if (grassW > 0.002) {
        // 3D vlati stoje iznad plohe. Ovdje ostaje tamno tlo između njih, ne naslikane crte.
        float micro = grassHash(floor(mapXZ * 28.0));
        float clump = earthFbm(mapXZ * 0.7);
        float3 ground = mix(float3(0.07, 0.16, 0.05), float3(0.14, 0.28, 0.08), micro);
        ground = mix(ground, float3(0.10, 0.22, 0.06), clump);
        rgb = mix(rgb, ground, grassW);
    }
    float3 wetBank = rgb * float3(0.70, 0.76, 0.62) + float3(0.05, 0.06, 0.04);
    rgb = mix(rgb, wetBank, riverBank * (side ? 0.55 : 0.82));
    float3 sandBank = mix(rgb, float3(0.78, 0.68, 0.44), 0.62);
    rgb = mix(rgb, sandBank, seaBank * (side ? 0.40 : 0.70));

    float2 surfaceXZ = side ? texCoord : mapXZ;
    if (sandW > 0.002) {
        rgb = mix(rgb, sandDune(surfaceXZ), sandW);
        if (!side) {
            float crest = duneCrest(mapXZ);
            float cx = duneCrest(mapXZ + float2(0.08, 0.0));
            float cz = duneCrest(mapXZ + float2(0.0, 0.08));
            float3 duneN = normalize(float3((crest - cx) * 1.6, 1.0, (crest - cz) * 1.6));
            n = normalize(mix(n, duneN, sandW * 0.72));
        }
    }
    if (stoneW > 0.002) {
        rgb = mix(rgb, stoneRock(rock, rockHeight, surfaceXZ), stoneW);
        float h0 = rockHeightField(rockHeight, surfaceXZ, 0.42);
        if (!side) {
            float hx = rockHeightField(rockHeight, surfaceXZ + float2(0.03, 0.0), 0.42);
            float hz = rockHeightField(rockHeight, surfaceXZ + float2(0.0, 0.03), 0.42);
            float3 rockN = reliefOnTop(n, h0, hx, hz, 8.4);
            n = normalize(mix(n, rockN, stoneW * 0.90));
        } else {
            float ha = rockHeightField(rockHeight, surfaceXZ + float2(0.03, 0.0), 0.42);
            float hb = rockHeightField(rockHeight, surfaceXZ + float2(0.0, 0.03), 0.42);
            float3 rockN = reliefOnSide(n, in.localNormal, h0, ha, hb, 7.2);
            n = normalize(mix(n, rockN, stoneW * 0.86));
        }
    }
    if (ironW > 0.002) {
        rgb = mix(rgb, ironOre(rock, rockHeight, rust, surfaceXZ), ironW);
        float h0 = rockHeightField(rockHeight, surfaceXZ, 0.48);
        if (!side) {
            float hx = rockHeightField(rockHeight, surfaceXZ + float2(0.03, 0.0), 0.48);
            float hz = rockHeightField(rockHeight, surfaceXZ + float2(0.0, 0.03), 0.48);
            float3 oreN = reliefOnTop(n, h0, hx, hz, 8.0);
            n = normalize(mix(n, oreN, ironW * 0.88));
        } else {
            float ha = rockHeightField(rockHeight, surfaceXZ + float2(0.03, 0.0), 0.48);
            float hb = rockHeightField(rockHeight, surfaceXZ + float2(0.0, 0.03), 0.48);
            float3 oreN = reliefOnSide(n, in.localNormal, h0, ha, hb, 6.8);
            n = normalize(mix(n, oreN, ironW * 0.84));
        }
    }

    // Dvostrani bok: stražnja strana mora dobiti istu zemlju, ne sivu rupu.
    if (side && !frontFacing) {
        n = -n;
    }
    float light = saturate(dot(n, normalize(float3(0.34, 0.86, 0.28))));
    float3 ambient = max(scn_frame.ambientLightingColor.rgb, float3(0.42, 0.40, 0.36));
    rgb *= ambient + light * float3(0.72, 0.68, 0.60);
    return float4(saturate(rgb), 1.0);
}
