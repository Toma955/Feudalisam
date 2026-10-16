#include <metal_stdlib>
using namespace metal;
#include <SceneKit/scn_metal>

// Feudalism voda (rijeka + more): SceneKit custom Metal program.
// Gerstner valovi, tirkiz po dubini, Schlick fresnel + odraz neba, Blinn odsjaj.
// Lokalni prostor: SeaBasin SCNVector3(x, -mapZ, height) — Z = gore prije rotacije terena.

struct WaterUniforms {
    float2 mapOrigin;
    float2 mapSize;
    float  quality; // 0 = Eco, 1 = Standard, 2 = Power (red)
    float  pad;
};

struct RiverNodeBuffer {
    float4x4 modelTransform;
    float4x4 modelViewProjectionTransform;
};

struct RiverVertexIn {
    float3 position [[attribute(SCNVertexSemanticPosition)]];
    float3 normal   [[attribute(SCNVertexSemanticNormal)]];
    float2 texcoord [[attribute(SCNVertexSemanticTexcoord0)]];
};

struct RiverVertexOut {
    float4 position [[position]];
    float3 worldPos;
    float3 worldNormal;
    float2 mapUV;
    float2 tileUV;
    float  wavePeak;
    float  seaFlag;
    float  waterDepth;
    float  quality;
};

static float hash21(float2 p) {
    return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453);
}

static float noise21(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    float a = hash21(i);
    float b = hash21(i + float2(1.0, 0.0));
    float c = hash21(i + float2(0.0, 1.0));
    float d = hash21(i + float2(1.0, 1.0));
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

static float2 mapUVFromLocal(float2 worldXZ, constant WaterUniforms& u) {
    float2 size = max(u.mapSize, float2(1.0));
    return saturate((worldXZ - u.mapOrigin) / size);
}

/// Jedan Gerstner val + lokalna faza (da nije ista tekstura svugdje).
static void gerstnerWave(float2 xz0, float2 dir, float amp, float wavelength, float speed, float steepness, float t,
                         float phase0,
                         thread float2& displaceXZ, thread float& h,
                         thread float& dhdX, thread float& dhdZ) {
    float2 d = normalize(dir);
    float k = 6.2831853 / max(wavelength, 0.15);
    float w = speed * sqrt(9.8 * k);
    float phase = k * dot(d, xz0) - w * t + phase0;
    float s = sin(phase);
    float c = cos(phase);
    float Q = saturate(steepness);
    displaceXZ += d * (Q * amp * c);
    h += amp * s;
    float wa = k * amp;
    dhdX += d.x * wa * c;
    dhdZ += d.y * wa * c;
}

/// Rotacija smjera za lokalnu raznolikost.
static float2 rot2(float2 v, float ang) {
    float s = sin(ang), c = cos(ang);
    return float2(c * v.x - s * v.y, s * v.x + c * v.y);
}

static RiverVertexOut waterVertex(RiverVertexIn in,
                                  constant SCNSceneBuffer& scn_frame,
                                  constant RiverNodeBuffer& scn_node,
                                  constant WaterUniforms& water,
                                  float ampScale,
                                  float seaFlag) {
    float t = scn_frame.time;
    // SeaBasin: (x, -mapZ, height) → world XZ = (x, -y).
    float2 worldXZ0 = float2(in.position.x, -in.position.y);
    float2 muv = mapUVFromLocal(worldXZ0, water);

    float3 cam = (scn_frame.inverseViewTransform * float4(0.0, 0.0, 0.0, 1.0)).xyz;
    float3 worldRough = (scn_node.modelTransform * float4(in.position, 1.0)).xyz;
    float dist = length(cam - worldRough);
    float distFade = saturate(1.0 - dist / 280.0);
    float edge = min(min(muv.x, 1.0 - muv.x), min(muv.y, 1.0 - muv.y));
    float edgeFade = smoothstep(0.0, 0.035, edge);
    float A = ampScale * mix(0.7, 1.0, distFade) * edgeFade;

    float2 disp = float2(0.0);
    float h = 0.0;
    float dhdX = 0.0;
    float dhdZ = 0.0;
    float tSlow = t * 0.32;

    // Domain warp + lokalni “patch” omoti — različite zone različito valjaju.
    float patchA = noise21(worldXZ0 * 0.011 + float2(1.7, 3.1));
    float patchB = noise21(worldXZ0 * 0.019 + float2(8.2, -2.4));
    float patchC = noise21(worldXZ0 * 0.033 + float2(-4.5, 6.8));
    float warp = (noise21(worldXZ0 * 0.027 + tSlow * 0.02) - 0.5) * 3.5
               + (noise21(worldXZ0 * 0.055 - tSlow * 0.015) - 0.5) * 1.6;
    float2 xz = worldXZ0 + float2(warp, -warp * 0.7);
    float localSpin = (patchA - 0.5) * 0.9 + (patchB - 0.5) * 0.45;
    float ampVar = mix(0.45, 1.35, patchA) * mix(0.7, 1.25, patchB);
    float chopVar = mix(0.35, 1.4, patchC);

    // Veliki valovi — različite faze / smjerovi po lokaciji.
    gerstnerWave(xz, rot2(float2( 1.00,  0.28), localSpin),
                 0.07 * A * ampVar, 28.0, 0.32, 0.22, tSlow,
                 patchA * 6.2832, disp, h, dhdX, dhdZ);
    gerstnerWave(xz, rot2(float2(-0.62,  1.00), -localSpin * 0.7),
                 0.05 * A * mix(0.5, 1.3, patchB), 19.0, 0.38, 0.20, tSlow * 0.91,
                 patchB * 4.1 + 1.3, disp, h, dhdX, dhdZ);
    gerstnerWave(xz, rot2(float2( 0.20, -0.98), localSpin * 1.2),
                 0.035 * A * mix(0.6, 1.2, patchC), 12.0, 0.44, 0.18, tSlow * 1.07,
                 patchC * 5.5 - 0.8, disp, h, dhdX, dhdZ);
    gerstnerWave(xz, rot2(float2(-0.92, -0.35), localSpin * 0.4),
                 0.055 * A * mix(0.4, 1.35, 1.0 - patchA), 36.0, 0.26, 0.16, tSlow * 0.78,
                 noise21(worldXZ0 * 0.008) * 6.28, disp, h, dhdX, dhdZ);

    // Srednji / sitni — jači gdje je chopVar, slučajni smjerovi.
    float2 d5 = rot2(float2( 0.55,  0.80), localSpin + patchC);
    float2 d6 = rot2(float2(-0.30,  0.70), -localSpin + patchA * 2.0);
    float2 d7 = rot2(float2( 0.85, -0.55), patchB * 3.0);
    float2 d8 = rot2(float2(-0.15, -0.95), patchA * -2.5);
    gerstnerWave(xz, d5, 0.024 * A * chopVar, 7.5, 0.52, 0.14, tSlow * 1.15,
                 hash21(floor(worldXZ0 * 0.08)) * 6.28, disp, h, dhdX, dhdZ);
    gerstnerWave(xz, d6, 0.016 * A * chopVar, 4.8, 0.62, 0.12, tSlow * 0.88,
                 hash21(floor(worldXZ0 * 0.12 + 3.0)) * 6.28, disp, h, dhdX, dhdZ);
    gerstnerWave(xz, d7, 0.011 * A * chopVar, 3.1, 0.72, 0.10, tSlow * 1.22,
                 hash21(floor(worldXZ0 * 0.17 - 1.0)) * 6.28, disp, h, dhdX, dhdZ);
    gerstnerWave(xz, d8, 0.008 * A * chopVar, 2.2, 0.85, 0.08, tSlow * 0.95,
                 hash21(floor(worldXZ0 * 0.22 + 7.0)) * 6.28, disp, h, dhdX, dhdZ);

    // Višeslojni šum — lokalni “random” grebeni, ne jednolika ploha.
    float n1 = noise21(xz * 0.28 + float2(tSlow * 0.05, -tSlow * 0.03));
    float n2 = noise21(xz * 0.55 + float2(-tSlow * 0.04, tSlow * 0.06));
    float n3 = noise21(xz * 1.1 + float2(tSlow * 0.09, tSlow * 0.02));
    float n4 = noise21(xz * 2.4 + float2(-tSlow * 0.11, -tSlow * 0.07));
    h += (n1 - 0.5) * (0.018 * A * ampVar);
    h += (n2 - 0.5) * (0.012 * A * chopVar);
    h += (n3 - 0.5) * (0.007 * A * chopVar);
    h += (n4 - 0.5) * (0.004 * A);

    disp *= edgeFade;

    float3 pos = in.position;
    pos.x += disp.x;
    pos.y -= disp.y;
    pos.z += h;

    float3 localN = normalize(float3(-dhdX * edgeFade, dhdZ * edgeFade, 1.0));
    float peak = saturate(0.5 + 0.5 * (h / max(0.008, A * 0.08)));

    // Različiti UV pomaci po patchu — normal mapa se ne “vuče” kao jedna tekstura.
    float2 tile = worldXZ0 * mix(0.12, 0.26, patchA)
                + xz * mix(0.04, 0.11, patchB)
                + disp * 0.08;
    tile += float2(tSlow * mix(0.012, 0.028, patchC), -tSlow * mix(0.008, 0.022, patchA));
    tile += float2(n1, n2) * 0.15;
    // Lokalna UV rotacija.
    tile = rot2(tile, patchB * 1.8 + patchC * 0.7);

    RiverVertexOut out;
    float4 world = scn_node.modelTransform * float4(pos, 1.0);
    out.position = scn_frame.viewProjectionTransform * world;
    out.worldPos = world.xyz;
    out.worldNormal = normalize((scn_node.modelTransform * float4(localN, 0.0)).xyz);
    out.mapUV = muv;
    out.tileUV = tile;
    out.wavePeak = peak;
    out.seaFlag = seaFlag;
    out.waterDepth = 1.0;
    out.quality = water.quality;
    return out;
}

vertex RiverVertexOut feudalismRiverVertex(RiverVertexIn in [[stage_in]],
                                           constant SCNSceneBuffer& scn_frame [[buffer(0)]],
                                           constant RiverNodeBuffer& scn_node [[buffer(1)]],
                                           constant WaterUniforms& water [[buffer(3)]]) {
    return waterVertex(in, scn_frame, scn_node, water, 0.55, 0.0);
}

vertex RiverVertexOut feudalismSeaVertex(RiverVertexIn in [[stage_in]],
                                         constant SCNSceneBuffer& scn_frame [[buffer(0)]],
                                         constant RiverNodeBuffer& scn_node [[buffer(1)]],
                                         constant WaterUniforms& water [[buffer(3)]]) {
    // Manja amplituda — vrhovi ne lebde iznad ispune (fillTop ≈ 0.12 m).
    return waterVertex(in, scn_frame, scn_node, water, 0.45, 1.0);
}

static float3 sampleWaveNormal(texture2d<float> normalMap, float2 uv) {
    constexpr sampler smp(filter::linear, address::repeat);
    float3 nTex = normalMap.sample(smp, uv).xyz * 2.0 - 1.0;
    return normalize(float3(nTex.x, nTex.y, max(0.35, nTex.z)));
}

/// Proceduralni odraz neba (horizont topliji, zenit plavlji).
static float3 sampleSky(float3 reflectDir) {
    float elev = saturate(reflectDir.y * 0.5 + 0.5);
    float3 horizon = float3(0.72, 0.82, 0.88);
    float3 mid     = float3(0.35, 0.58, 0.78);
    float3 zenith  = float3(0.12, 0.28, 0.62);
    float3 sky = mix(horizon, mid, smoothstep(0.0, 0.45, elev));
    sky = mix(sky, zenith, smoothstep(0.4, 1.0, elev));
    // Blagi sunčev disk u odrazu.
    float3 sunDir = normalize(float3(0.45, 0.75, 0.35));
    float sunDisk = pow(saturate(dot(normalize(reflectDir), sunDir)), 48.0);
    sky += sunDisk * float3(1.0, 0.92, 0.75) * 0.55;
    return sky;
}

static float4 waterFragment(RiverVertexOut in,
                            constant SCNSceneBuffer& scn_frame,
                            texture2d<float> normalMap,
                            texture2d<float> depthMap) {
    constexpr sampler depthSampler(filter::linear, address::clamp_to_edge);
    bool sea = in.seaFlag > 0.5;
    float depth = saturate(depthMap.sample(depthSampler, in.mapUV).r);
    if (depth < 0.01) { depth = saturate(in.waterDepth); }
    float quality = in.quality; // 0 eco, 1+, detail

    float3 cam = (scn_frame.inverseViewTransform * float4(0.0, 0.0, 0.0, 1.0)).xyz;
    float3 view = normalize(cam - in.worldPos);

    // Isto sunce kao u sceni (EarthGround / HUD).
    float3 sun = normalize(float3(0.45, 0.75, 0.35));

    float3 nGeo = normalize(in.worldNormal);

    // Normal mape u više slojeva + lokalni offset — nije jedna ista tekstura.
    float t = scn_frame.time;
    float patch = noise21(in.mapUV * 18.0 + float2(2.1, -1.4));
    float2 driftA = float2(t * 0.018, -t * 0.012) * mix(0.6, 1.5, patch);
    float2 driftB = float2(-t * 0.011, t * 0.017) * mix(0.5, 1.4, 1.0 - patch);
    float2 uv1 = in.tileUV + driftA;
    float2 uv2 = in.tileUV * mix(2.1, 3.4, patch) + float2(0.37, -0.61) + driftB;
    float2 uv3 = rot2(in.tileUV * mix(4.0, 6.2, noise21(in.mapUV * 9.0)), patch * 2.5)
               + float2(t * 0.03, t * -0.025) * 0.4;

    float nStr1 = (quality < 0.5) ? 0.55 : 0.95;
    float nStr2 = (quality < 0.5) ? 0.35 : 0.75;
    float nStr3 = (quality < 0.5) ? 0.0 : 0.45;
    float3 n1 = sampleWaveNormal(normalMap, uv1);
    float3 n2 = sampleWaveNormal(normalMap, uv2);
    float3 nWave = normalize(n1 * 0.55 + n2 * 0.45);
    if (nStr3 > 0.01) {
        float3 n3 = sampleWaveNormal(normalMap, uv3);
        nWave = normalize(nWave * 0.7 + n3 * 0.3);
    }
    float bump = (nStr1 + nStr2 * 0.55 + nStr3 * 0.35) * mix(0.75, 1.2, patch);
    float3 n = normalize(nGeo + float3(nWave.x, 0.0, nWave.y) * bump);

    float facing = saturate(dot(n, view));
    // Schlick: F0 ≈ 0.02 (voda okomito prozirna).
    float F0 = 0.02;
    float fresnel = F0 + (1.0 - F0) * pow(1.0 - facing, 5.0);

    // Ista tirkizna obitelj kao ispuna / dno (ne svijetlo-plava + tamno-teal).
    float3 shallow = sea ? float3(0.06, 0.48, 0.52) : float3(0.18, 0.58, 0.58);
    float3 midTeal = sea ? float3(0.03, 0.40, 0.48) : float3(0.08, 0.50, 0.55);
    float3 deepTea = sea ? float3(0.02, 0.28, 0.38) : float3(0.04, 0.32, 0.40);

    float d1 = smoothstep(0.0, 0.45, depth);
    float d2 = smoothstep(0.35, 0.90, depth);
    float3 waterCol = mix(shallow, midTeal, d1);
    waterCol = mix(waterCol, deepTea, d2);

    float3 absorb = float3(
        exp(-depth * 2.4),
        exp(-depth * 0.9),
        exp(-depth * 0.45)
    );
    waterCol *= mix(float3(1.0), absorb, 0.45);

    float backlit = saturate(dot(n, sun));
    float translucency = smoothstep(0.55, 0.95, in.wavePeak) * backlit * (0.22 + 0.15 * (1.0 - depth));
    waterCol += float3(0.10, 0.38, 0.40) * translucency;

    // Blagi odraz neba — površina ostaje u istoj boji kao volumen.
    float3 R = reflect(-view, n);
    float3 sky = sampleSky(R);
    float3 rgb = mix(waterCol, sky, fresnel * (sea ? 0.35 : 0.55));

    // --- Odsjaj: Blinn-Phong, široki + iskrice ---
    float3 H = normalize(sun + view);
    float ndoth = saturate(dot(n, H));
    float wideSpec = pow(ndoth, 60.0) * 0.55;

    float sparkle = 0.0;
    if (quality >= 0.5) {
        // Visokofrekventna normala za iskrice.
        float3 nSpark = sampleWaveNormal(normalMap, in.tileUV * 6.5 + float2(scn_frame.time * 0.11, -scn_frame.time * 0.08));
        float3 nFine = normalize(n + float3(nSpark.x, 0.0, nSpark.y) * 1.2);
        float fine = pow(saturate(dot(nFine, H)), 420.0);
        float flicker = noise21(in.tileUV * 18.0 + float2(scn_frame.time * 3.5, scn_frame.time * 2.1));
        flicker = smoothstep(0.55, 0.92, flicker);
        sparkle = fine * flicker * 1.15;
    }

    rgb += (wideSpec + sparkle) * float3(0.95, 0.98, 1.0);

    // --- Pjena ---
    float foam = 0.0;
    // Obala: depth blizu 0.
    foam += (1.0 - smoothstep(0.0, 0.22, depth)) * 0.55;
    if (sea) {
        float crestNoise = noise21(in.tileUV * 4.5 + scn_frame.time * 0.3);
        float crest = smoothstep(0.68, 0.95, in.wavePeak) * mix(0.35, 1.0, crestNoise);
        foam += crest * (0.3 + fresnel * 0.15);
    }
    foam = saturate(foam);
    rgb = mix(rgb, float3(0.55, 0.72, 0.75), foam * 0.55);

    // Prozirnije da se vidi dno + caustics; volumen drži ispuna.
    float alpha = mix(0.22, 0.55, depth);
    alpha = mix(alpha, min(0.72, alpha + 0.12), fresnel);
    alpha = saturate(alpha + wideSpec * 0.06 + foam * 0.08);
    // Rub mape: potpuno nestani — inače se vidi plava crta na boku podzemlja.
    float rim = min(min(in.mapUV.x, 1.0 - in.mapUV.x), min(in.mapUV.y, 1.0 - in.mapUV.y));
    alpha *= smoothstep(0.0, 0.045, rim);
    if (alpha < 0.02) {
        discard_fragment();
    }

    return float4(saturate(rgb), alpha);
}

fragment float4 feudalismRiverFragment(RiverVertexOut in [[stage_in]],
                                       constant SCNSceneBuffer& scn_frame [[buffer(0)]],
                                       texture2d<float> normalMap [[texture(0)]],
                                       texture2d<float> depthMap [[texture(1)]]) {
    return waterFragment(in, scn_frame, normalMap, depthMap);
}

fragment float4 feudalismSeaFragment(RiverVertexOut in [[stage_in]],
                                     constant SCNSceneBuffer& scn_frame [[buffer(0)]],
                                     texture2d<float> normalMap [[texture(0)]],
                                     texture2d<float> depthMap [[texture(1)]]) {
    return waterFragment(in, scn_frame, normalMap, depthMap);
}

// MARK: - Dno mora (caustics / odsjaj sunca kroz vodu)

struct SeaFloorOut {
    float4 position [[position]];
    float3 worldPos;
    float3 worldNormal;
    float2 uv;
};

vertex SeaFloorOut feudalismSeaFloorVertex(RiverVertexIn in [[stage_in]],
                                           constant SCNSceneBuffer& scn_frame [[buffer(0)]],
                                           constant RiverNodeBuffer& scn_node [[buffer(1)]]) {
    SeaFloorOut out;
    float4 world = scn_node.modelTransform * float4(in.position, 1.0);
    out.position = scn_frame.viewProjectionTransform * world;
    out.worldPos = world.xyz;
    out.worldNormal = normalize((scn_node.modelTransform * float4(in.normal, 0.0)).xyz);
    out.uv = in.texcoord;
    return out;
}

/// Svjetlosni uzorak na dnu (caustics) — sunce kroz površinu.
static float seaCaustic(float2 uv, float t) {
    float2 p = uv * 9.0;
    float2 q = p;
    q.x += noise21(p + float2(t * 0.15, -t * 0.11)) * 1.8;
    q.y += noise21(p + float2(-t * 0.09, t * 0.13)) * 1.8;
    float a = sin(q.x * 3.3 + t * 0.7) * sin(q.y * 2.9 - t * 0.55);
    float b = sin((q.x + q.y) * 2.4 + t * 0.9) * sin((q.x - q.y) * 2.7 - t * 0.65);
    float c = sin(q.x * 5.1 - q.y * 4.2 + t * 1.1);
    float raw = a * 0.45 + b * 0.35 + c * 0.20;
    return pow(saturate(raw * 0.55 + 0.42), 3.2);
}

fragment float4 feudalismSeaFloorFragment(SeaFloorOut in [[stage_in]],
                                          constant SCNSceneBuffer& scn_frame [[buffer(0)]],
                                          texture2d<float> colorMap [[texture(0)]]) {
    constexpr sampler smp(filter::linear, address::repeat);
    float3 rock = colorMap.sample(smp, in.uv).rgb;
    // Podvodni filter — ista teal obitelj kao površina / ispuna.
    float3 tint = float3(0.14, 0.42, 0.50);
    float3 base = rock * tint;

    float3 sun = normalize(float3(0.45, 0.75, 0.35));
    float3 n = normalize(in.worldNormal);
    float lit = saturate(dot(n, sun) * 0.55 + 0.45);

    float t = scn_frame.time;
    float c1 = seaCaustic(in.uv, t * 0.35);
    float c2 = seaCaustic(in.uv * 1.7 + float2(0.31, -0.22), t * 0.28 + 1.7);
    float caustic = saturate(c1 * 0.65 + c2 * 0.45);

    // Odsjaj sunca kroz vodu na dnu.
    float3 sunGlow = float3(0.55, 0.82, 0.88) * caustic * lit * 1.15;
    float softSpot = pow(saturate(dot(n, sun)), 4.0) * 0.18;
    sunGlow += float3(0.7, 0.9, 0.95) * softSpot;

    float3 rgb = base * (0.55 + 0.45 * lit) + sunGlow;
    return float4(saturate(rgb), 1.0);
}
