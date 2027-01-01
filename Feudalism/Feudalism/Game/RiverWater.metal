#include <metal_stdlib>
using namespace metal;
#include <SceneKit/scn_metal>

// Feudalism voda (rijeka + more): SceneKit custom Metal program.
// Gerstner (disperzija √gk, Q-limit), vjetar/packeti, interference, god-rays ovisni o kameri.
// Lokalni prostor: SeaBasin SCNVector3(x, -mapZ, height) — Z = gore prije rotacije terena.

struct WaterUniforms {
    float2 mapOrigin;
    float2 mapSize;
    float  quality; // 0 = Eco, 1 = Standard, 2 = Power (red)
    float  kind;    // 0 rijeka, 1 more, 2 močvara, 3 jezero
    float2 flowDir; // smjer toka rijeke (XZ); (0,0) = mirno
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
    float  waterKind; // 0 rijeka/jezero, 1 more, 2 močvara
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

/// Gerstner: ω = √(g·k), Q ograničen da se valovi ne preklapaju (pravilo strmosti).
static void gerstnerWave(float2 xz0, float2 dir, float amp, float wavelength, float speedScale, float steepness, float t,
                         float phase0, float waveCountHint,
                         thread float2& displaceXZ, thread float& h,
                         thread float& dhdX, thread float& dhdZ) {
    float2 d = normalize(dir);
    float k = 6.2831853 / max(wavelength, 0.15);
    float w = speedScale * sqrt(9.8 * k); // disperzija duboke vode
    float phase = k * dot(d, xz0) - w * t + phase0;
    float s = sin(phase);
    float c = cos(phase);
    // Q ≤ 1/(k·A·N) — inače se mreža preklapa (lomljenje).
    float Qmax = 1.0 / max(k * max(amp, 1e-4) * max(waveCountHint, 1.0), 1e-3);
    float Q = saturate(min(steepness, Qmax * 0.92));
    displaceXZ += d * (Q * amp * c);
    h += amp * s;
    float wa = k * amp;
    dhdX += d.x * wa * c;
    dhdZ += d.y * wa * c;
}

static float2 rot2(float2 v, float ang) {
    float s = sin(ang), c = cos(ang);
    return float2(c * v.x - s * v.y, s * v.x + c * v.y);
}

/// Phillips-ish: kraći valovi slabiji (~1/k²).
static float phillipsAmp(float baseAmp, float wavelength) {
    float k = 6.2831853 / max(wavelength, 0.5);
    float kRef = 6.2831853 / 22.0;
    return baseAmp * saturate((kRef * kRef) / max(k * k, 1e-4));
}

/// Lokalni “packet” poremećaja — putuje grupnom brzinom cg ≈ 0.5·√(g/k).
static float disturbanceEnvelope(float2 xz, float2 dir, float wavelength, float t, float seed) {
    float2 d = normalize(dir);
    float k = 6.2831853 / max(wavelength, 1.0);
    float cg = 0.5 * sqrt(9.8 / max(k, 1e-3));
    float along = dot(xz, d) - cg * t * 0.55 + seed * 40.0;
    float across = dot(xz, float2(-d.y, d.x));
    float packet = exp(-along * along * 0.0018) * exp(-across * across * 0.0045);
    float pulse = 0.55 + 0.45 * sin(along * 0.08 + seed * 6.28);
    return packet * pulse;
}

/// Zajednički valovi ušća: isti sat, tok i faza na rijeci i na moru.
static void mouthWaves(float2 xz, float2 flow, float tMouth, float A,
                       thread float2& displaceXZ, thread float& h,
                       thread float& dhdX, thread float& dhdZ) {
    float2 dir = (length(flow) > 0.05) ? normalize(flow) : normalize(float2(1.0, 0.2));
    float2 across = float2(-dir.y, dir.x);
    const float N = 6.0;
    // Riječni valovi koji izlaze iz korita.
    gerstnerWave(xz, dir, 0.070 * A, 3.3, 1.20, 0.24, tMouth, 0.0, N, displaceXZ, h, dhdX, dhdZ);
    gerstnerWave(xz, dir, 0.044 * A, 2.0, 1.45, 0.20, tMouth, 1.6, N, displaceXZ, h, dhdX, dhdZ);
    gerstnerWave(xz, normalize(dir * 0.92 + across * 0.18),
                 0.026 * A, 1.20, 1.70, 0.15, tMouth, 2.8, N, displaceXZ, h, dhdX, dhdZ);
    gerstnerWave(xz, dir, 0.016 * A, 0.78, 1.95, 0.12, tMouth, 4.1, N, displaceXZ, h, dhdX, dhdZ);
    // Morski swell, isti na obje plohe, da ušće nije dva različita mora.
    gerstnerWave(xz, rot2(float2(1.00, 0.28), 0.0), 0.090 * A, 18.0, 0.85, 0.28, tMouth, 0.7, N, displaceXZ, h, dhdX, dhdZ);
    gerstnerWave(xz, rot2(float2(-0.62, 1.00), 0.0), 0.060 * A, 12.0, 1.00, 0.24, tMouth, 1.9, N, displaceXZ, h, dhdX, dhdZ);
}

static RiverVertexOut waterVertex(RiverVertexIn in,
                                  constant SCNSceneBuffer& scn_frame,
                                  constant RiverNodeBuffer& scn_node,
                                  constant WaterUniforms& water,
                                  texture2d<float> flowMap,
                                  texture2d<float> mouthMap,
                                  float ampScale,
                                  float seaFlag,
                                  float waterKind) {
    float t = scn_frame.time;
    float2 worldXZ0 = float2(in.position.x, -in.position.y);
    float2 muv = mapUVFromLocal(worldXZ0, water);
    constexpr sampler mouthSmp(filter::linear, address::clamp_to_edge);
    float4 mouthSample = mouthMap.sample(mouthSmp, muv);
    float mouth = saturate(mouthSample.r);
    float2 mouthFlow = mouthSample.gb * 2.0 - 1.0;

    float3 cam = (scn_frame.inverseViewTransform * float4(0.0, 0.0, 0.0, 1.0)).xyz;
    float3 worldRough = (scn_node.modelTransform * float4(in.position, 1.0)).xyz;
    float dist = length(cam - worldRough);
    float distFade = saturate(1.0 - dist / 520.0);
    float edge = min(min(muv.x, 1.0 - muv.x), min(muv.y, 1.0 - muv.y));
    // Unutarnja voda: ne gasiti valove prema rubu cijele mape.
    float edgeFade = (seaFlag > 0.5) ? smoothstep(0.0, 0.035, edge) : 1.0;
    float A = ampScale * mix(0.70, 1.0, distFade) * edgeFade;

    float2 disp = float2(0.0);
    float h = 0.0;
    float dhdX = 0.0;
    float dhdZ = 0.0;
    bool inland = seaFlag < 0.5;
    bool isRiver = inland && (waterKind < 0.5);
    bool isLake  = inland && (waterKind > 2.5);
    bool isSwamp = inland && (waterKind > 1.5 && waterKind < 2.5);
    if (isSwamp) { mouth = 0.0; }
    // Rijeka brže teče; jezero sporije; močvara gotovo mirna.
    // Močvara miruje; rijeka i jezero i dalje imaju svoj tempo.
    float tMouth = t * 1.15;
    float tWave = inland ? (isRiver ? (t * 1.35) : (isLake ? (t * 0.70) : 0.0)) : (t * 0.55);
    // Na ušću rijeka i more dijele isti sat.
    if (!isSwamp) {
        tWave = mix(tWave, tMouth, mouth);
    }
    const float Nwaves = inland ? 4.0 : 8.0;

    float windN = noise21(worldXZ0 * 0.006 + float2(tWave * 0.01, -tWave * 0.008));
    float windN2 = noise21(worldXZ0 * 0.014 + float2(-3.2, 5.1));
    float2 windDir = normalize(rot2(float2(1.0, 0.35), (windN - 0.5) * 1.2 + (windN2 - 0.5) * 0.5));
    float2 flow = water.flowDir;
    float flowLen = length(flow);
    if (isRiver) {
        constexpr sampler flowSmp(filter::linear, address::clamp_to_edge);
        float2 local = flowMap.sample(flowSmp, muv).rg * 2.0 - 1.0;
        if (length(local) > 0.08) {
            flow = local;
            flowLen = length(flow);
        }
    }
    if (isRiver && flowLen > 0.05) {
        windDir = flow / flowLen;
    }
    if (!isSwamp && mouth > 0.02 && length(mouthFlow) > 0.08) {
        float2 mf = normalize(mouthFlow);
        windDir = normalize(mix(windDir, mf, mouth));
        if (isRiver) {
            flow = mf;
            flowLen = 1.0;
        }
    }
    float windStr = mix(0.75, 1.25, windN);

    float patchA = noise21(worldXZ0 * 0.011 + float2(1.7, 3.1));
    float patchB = noise21(worldXZ0 * 0.019 + float2(8.2, -2.4));
    float patchC = noise21(worldXZ0 * 0.033 + float2(-4.5, 6.8));
    float warpAmt = inland ? 0.15 : 1.8;
    warpAmt = mix(warpAmt, 0.28, mouth);
    float warp = (noise21(worldXZ0 * 0.02 + tWave * 0.015) - 0.5) * warpAmt;
    float2 xz = worldXZ0 + float2(warp, -warp * 0.6);
    float localSpin = inland ? 0.0 : ((patchA - 0.5) * 0.55);
    float ampVar = mix(0.85, 1.2, patchA) * windStr;
    float chopVar = mix(0.7, 1.25, patchC);

    float dist1 = 0.0;
    if (inland) {
        // Visina + normale — bez bočnog disp (inače „češalj” / treperenje).
        // Jači amplitude odozgo blizu, ali clamp da ne siječe zidove korita.
        float ampMul = isSwamp ? 0.70 : (isLake ? 1.15 : 1.75);
        float2 dir = isRiver ? windDir : normalize(float2(0.7, 0.45));
        float2 across = float2(-dir.y, dir.x);
        if (isRiver) {
            gerstnerWave(xz, dir, 0.065 * A * ampMul, 3.2, 1.35, 0.26, tWave, 0.0, Nwaves, disp, h, dhdX, dhdZ);
            gerstnerWave(xz, dir, 0.042 * A * ampMul, 1.9, 1.70, 0.22, tWave, 1.6, Nwaves, disp, h, dhdX, dhdZ);
            gerstnerWave(xz, normalize(dir * 0.92 + across * 0.18),
                         0.024 * A * ampMul, 1.15, 2.00, 0.16, tWave, 2.8, Nwaves, disp, h, dhdX, dhdZ);
            gerstnerWave(xz, dir, 0.014 * A * ampMul, 0.75, 2.30, 0.12, tWave, 4.1, Nwaves, disp, h, dhdX, dhdZ);
        } else if (isLake) {
            gerstnerWave(xz, dir, 0.040 * A * ampMul, 4.2, 0.90, 0.18, tWave, patchA * 6.28, Nwaves, disp, h, dhdX, dhdZ);
            gerstnerWave(xz, across, 0.028 * A * ampMul, 2.9, 1.10, 0.14, tWave, patchB * 4.1, Nwaves, disp, h, dhdX, dhdZ);
            gerstnerWave(xz, rot2(dir, 0.9), 0.016 * A * ampMul, 1.9, 1.30, 0.11, tWave, 1.2, Nwaves, disp, h, dhdX, dhdZ);
        } else {
            // Močvara: statična površina, bez valova i bez riječnog toka.
            h = 0.0;
            dhdX = 0.0;
            dhdZ = 0.0;
        }
        disp = float2(0.0);
        float hMax = isRiver ? 0.12 : (isLake ? 0.08 : 0.028);
        h = clamp(h, -hMax, hMax);
        dhdX *= isRiver ? 0.95 : (isLake ? 0.60 : 0.42);
        dhdZ *= isRiver ? 0.95 : (isLake ? 0.60 : 0.42);
    } else {
        float dist2 = 0.0;
        dist1 = disturbanceEnvelope(xz, rot2(float2(1.00, 0.28), localSpin), 32.0, tWave, patchA);
        dist2 = disturbanceEnvelope(xz, rot2(windDir, 1.1), 18.0, tWave * 1.05, patchB + 2.0);
        float disturb = 1.0 + dist1 * 0.55 + dist2 * 0.35;
        gerstnerWave(xz, rot2(float2( 1.00,  0.28), localSpin),
                     0.22 * A * ampVar * disturb, 28.0, 0.85, 0.35, tWave,
                     patchA * 6.2832, Nwaves, disp, h, dhdX, dhdZ);
        gerstnerWave(xz, rot2(float2(-0.62,  1.00), -localSpin * 0.6),
                     0.16 * A * mix(0.85, 1.2, patchB), 19.0, 1.00, 0.30, tWave,
                     patchB * 4.1 + 1.3, Nwaves, disp, h, dhdX, dhdZ);
        gerstnerWave(xz, rot2(float2( 0.20, -0.98), localSpin * 0.8),
                     0.11 * A * mix(0.9, 1.15, patchC), 13.0, 1.20, 0.27, tWave,
                     patchC * 5.5 - 0.8, Nwaves, disp, h, dhdX, dhdZ);
        gerstnerWave(xz, rot2(float2(-0.92, -0.35), localSpin * 0.3),
                     0.065 * A * ampVar, 8.0, 0.75, 0.22, tWave,
                     noise21(worldXZ0 * 0.008) * 6.28, Nwaves, disp, h, dhdX, dhdZ);
        gerstnerWave(xz, rot2(float2( 0.55,  0.80), localSpin + patchC),
                     0.035 * A * chopVar, 5.5, 1.50, 0.18, tWave,
                     hash21(floor(worldXZ0 * 0.08)) * 6.28, Nwaves, disp, h, dhdX, dhdZ);
        gerstnerWave(xz, rot2(float2(-0.30,  0.70), -localSpin),
                     0.018 * A * chopVar, 4.0, 1.80, 0.14, tWave,
                     hash21(floor(worldXZ0 * 0.12 + 3.0)) * 6.28, Nwaves, disp, h, dhdX, dhdZ);
        gerstnerWave(xz, rot2(windDir, 2.1),
                     0.010 * A * chopVar, 2.6, 2.10, 0.10, tWave,
                     hash21(floor(worldXZ0 * 0.22 + 7.0)) * 6.28, Nwaves, disp, h, dhdX, dhdZ);
        h = clamp(h, -0.35, 0.40);
    }

    if (!isSwamp && mouth > 0.001) {
        float2 mDisp = float2(0.0);
        float mH = 0.0;
        float mDx = 0.0;
        float mDz = 0.0;
        float2 mFlow = (length(mouthFlow) > 0.08) ? mouthFlow : windDir;
        // Ista amplituda na rijeci i moru — inače šav na spoju.
        float mouthA = mix(0.70, 1.0, distFade);
        mouthWaves(xz, mFlow, tMouth, mouthA, mDisp, mH, mDx, mDz);
        mH = clamp(mH, -0.16, 0.18);
        float w = smoothstep(0.0, 1.0, mouth);
        disp = mix(disp, mDisp * 0.35, w);
        h = mix(h, mH, w);
        dhdX = mix(dhdX, mDx, w);
        dhdZ = mix(dhdZ, mDz, w);
    }

    float nFreq1 = mix(inland ? 0.85 : 0.22, 0.48, mouth);
    float nFreq2 = mix(inland ? 1.6 : 0.45, 0.95, mouth);
    float n1 = noise21(xz * nFreq1 + float2(tWave * 0.06, -tWave * 0.04));
    float n2 = noise21(xz * nFreq2 + float2(-tWave * 0.05, tWave * 0.07));
    float crestHint = saturate(0.5 + 0.5 * (h / max(0.02, A * 0.15)));
    if (!isSwamp) {
        float nAmp1 = mix(inland ? (isRiver ? 0.010 : 0.006) : 0.012, 0.010, mouth);
        float nAmp2 = mix(inland ? (isRiver ? 0.005 : 0.003) : 0.006, 0.005, mouth);
        h += (n1 - 0.5) * nAmp1 * A;
        h += (n2 - 0.5) * nAmp2 * A * chopVar * crestHint;
    }
    if (inland) {
        float hMax2 = isRiver ? 0.09 : (isLake ? 0.06 : 0.0);
        hMax2 = mix(hMax2, 0.16, mouth);
        h = clamp(h, -hMax2, hMax2);
    } else if (mouth > 0.001) {
        h = mix(h, clamp(h, -0.18, 0.20), mouth);
    }

    disp *= edgeFade;

    float3 pos = in.position;
    pos.x += disp.x;
    pos.y -= disp.y;
    pos.z += h;

    float3 localN = normalize(float3(-dhdX * edgeFade, dhdZ * edgeFade, 1.0));
    float peak = saturate(0.5 + 0.5 * (h / max(0.02, A * 0.12)));
    peak = saturate(peak + dist1 * 0.12);

    // UV: rijeka klizi uz tok (vidljiv tok); jezero blago; bez oštrih crtica.
    float2 tile;
    if (inland) {
        if (isRiver) {
            float2 fdir = (flowLen > 0.05) ? windDir : normalize(float2(1.0, 0.25));
            float2 facross = float2(-fdir.y, fdir.x);
            tile = float2(dot(worldXZ0, fdir), dot(worldXZ0, facross)) * float2(0.38, 0.55);
            // UV pada s vremenom → uzorak putuje u +flowDir (izvor → more).
            tile += float2(-tWave * 0.38, sin(tWave * 0.7) * 0.04);
        } else if (isLake) {
            tile = worldXZ0 * 0.28;
            tile += float2(tWave * 0.10, -tWave * 0.08);
            tile = rot2(tile, patchB * 0.5 + tWave * 0.05);
        } else {
            // Močvara: mirna UV, bez klizanja.
            tile = worldXZ0 * 0.22;
        }
        if (!isSwamp) {
            tile += float2(n1, n2) * 0.05;
        }
    } else {
        tile = worldXZ0 * 0.08 + disp * 0.12;
        tile += float2(tWave * 0.025, -tWave * 0.018);
        tile += float2(n1, n2) * 0.06;
        tile = rot2(tile, patchB * 0.8);
        // Riječne pruge nastavljaju u more duž istog toka.
        if (mouth > 0.001) {
            float2 fdir = (length(mouthFlow) > 0.08) ? normalize(mouthFlow) : windDir;
            float2 facross = float2(-fdir.y, fdir.x);
            float2 riverTile = float2(dot(worldXZ0, fdir), dot(worldXZ0, facross)) * float2(0.38, 0.55);
            riverTile += float2(-tMouth * 0.38, sin(tMouth * 0.7) * 0.04);
            tile = mix(tile, riverTile, mouth * 0.82);
        }
    }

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
    out.waterKind = waterKind;
    return out;
}

vertex RiverVertexOut feudalismRiverVertex(RiverVertexIn in [[stage_in]],
                                           constant SCNSceneBuffer& scn_frame [[buffer(0)]],
                                           constant RiverNodeBuffer& scn_node [[buffer(1)]],
                                           constant WaterUniforms& water [[buffer(3)]],
                                           texture2d<float> flowMap [[texture(2)]],
                                           texture2d<float> mouthMap [[texture(3)]]) {
    float kind = water.kind;
    // 0 rijeka (najnemirnija), 2 močvara, 3 jezero.
    float amp = 1.0;
    if (kind > 2.5) { amp = 1.15; }       // jezero
    else if (kind > 1.5) { amp = 0.78; }  // močvara
    else { amp = 1.55; }                  // rijeka
    return waterVertex(in, scn_frame, scn_node, water, flowMap, mouthMap, amp, 0.0, kind);
}

vertex RiverVertexOut feudalismSeaVertex(RiverVertexIn in [[stage_in]],
                                         constant SCNSceneBuffer& scn_frame [[buffer(0)]],
                                         constant RiverNodeBuffer& scn_node [[buffer(1)]],
                                         constant WaterUniforms& water [[buffer(3)]],
                                         texture2d<float> flowMap [[texture(2)]],
                                         texture2d<float> mouthMap [[texture(3)]]) {
    // ampScale ~1 — veliki Gerstneri (0.22·A) stvarno pomiču mrežu.
    return waterVertex(in, scn_frame, scn_node, water, flowMap, mouthMap, 1.05, 1.0, 1.0);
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
    float3 sunDir = normalize(float3(0.45, 0.75, 0.35));
    float sunDisk = pow(saturate(dot(normalize(reflectDir), sunDir)), 48.0);
    sky += sunDisk * float3(1.0, 0.92, 0.75) * 0.55;
    return sky;
}

/// Caustic stubovi u volumenu (isti uzorak kao na dnu).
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

/// God-rays kroz vodu — samo tamo gdje kamera gleda (prema suncu / u volumen).
static float3 godRaysCamera(float3 worldPos, float3 view, float3 sun, float depthHint, float t, float quality) {
    // world Y gore: gledanje u vodu ≈ −view.y.
    float lookIntoWater = saturate(-view.y * 1.35 + 0.15);
    // Zrake kad se gleda prema suncu (klasični god-ray kut).
    float lookAtSun = pow(saturate(dot(-view, sun)), 10.0);
    float lookAlongSun = pow(saturate(dot(view, -sun)), 6.0); // iz sunca prema kameri
    float gate = saturate(lookIntoWater * 0.55 + lookAtSun * 0.9 + lookAlongSun * 0.35);
    if (gate < 0.02) {
        return float3(0.0);
    }

    int steps = (quality < 0.5) ? 5 : ((quality < 1.5) ? 8 : 12);
    float rays = 0.0;
    float marchLen = mix(3.5, 9.0, saturate(depthHint));
    float2 sunXZ = normalize(sun.xz + float2(1e-4));
    for (int i = 1; i <= 12; i++) {
        if (i > steps) break;
        float fi = float(i) / float(steps);
        // Ulazak u volumen ispod površine.
        float3 p = worldPos - view * (fi * marchLen);
        float2 xz = p.xz;
        // Stupovi svjetla duž smjera sunca (pomak UV).
        float2 cuv = xz * 0.045 - sunXZ * fi * 1.8;
        float shaft = seaCaustic(cuv, t * 0.32);
        float shaft2 = seaCaustic(cuv * 1.55 + float2(0.2, -0.15), t * 0.25 + 1.3);
        float dens = (shaft * 0.65 + shaft2 * 0.45) * exp(-fi * 1.65);
        // Bljesak kad je uzorak u smjeru gledanja.
        dens *= 0.65 + 0.35 * noise21(xz * 0.08 + t * 0.05);
        rays += dens;
    }
    rays /= float(max(steps, 1));
    float flicker = 0.85 + 0.15 * sin(t * 1.7 + worldPos.x * 0.03);
    float3 col = float3(0.65, 0.88, 0.95) * rays * gate * flicker;
    // Jače u dubljoj vodi (više volumena za zrake).
    col *= mix(0.55, 1.25, saturate(depthHint));
    return col * mix(0.7, 1.35, saturate(quality * 0.5 + 0.5));
}

static float4 waterFragment(RiverVertexOut in,
                            constant SCNSceneBuffer& scn_frame,
                            texture2d<float> normalMap,
                            texture2d<float> depthMap,
                            texture2d<float> flowMap,
                            texture2d<float> mouthMap) {
    constexpr sampler depthSampler(filter::linear, address::clamp_to_edge);
    bool sea = in.seaFlag > 0.5;
    float depth = saturate(depthMap.sample(depthSampler, in.mapUV).r);
    if (depth < 0.01) { depth = saturate(in.waterDepth); }
    float quality = in.quality; // 0 eco, 1+, detail
    float4 mouthSample = mouthMap.sample(depthSampler, in.mapUV);
    float mouth = saturate(mouthSample.r);
    float kindEarlyMouth = in.waterKind;
    bool swampMouth = (!sea && kindEarlyMouth > 1.5 && kindEarlyMouth < 2.5);
    if (swampMouth) { mouth = 0.0; }

    float3 cam = (scn_frame.inverseViewTransform * float4(0.0, 0.0, 0.0, 1.0)).xyz;
    float3 view = normalize(cam - in.worldPos);

    // Isto sunce kao u sceni (EarthGround / HUD).
    float3 sun = normalize(float3(0.45, 0.75, 0.35));

    float3 nGeo = normalize(in.worldNormal);

    // Normal mape u više slojeva + lokalni offset — nije jedna ista tekstura.
    float t = scn_frame.time;
    float patch = noise21(in.mapUV * 18.0 + float2(2.1, -1.4));
    float kindEarly = in.waterKind;
    bool swampFragEarly = (!sea && kindEarly > 1.5 && kindEarly < 2.5);
    float2 driftA = float2(t * 0.018, -t * 0.012) * mix(0.6, 1.5, patch);
    float2 driftB = float2(-t * 0.011, t * 0.017) * mix(0.5, 1.4, 1.0 - patch);
    if (swampFragEarly) {
        driftA = float2(0.0);
        driftB = float2(0.0);
    }
    // Rjeđe ponavljanje normal mape — geometrija nosi velike valove.
    float2 uv1 = in.tileUV + driftA * 0.7;
    float2 uv2 = in.tileUV * mix(1.35, 1.9, patch) + float2(0.37, -0.61) + driftB * 0.6;
    float2 uv3 = rot2(in.tileUV * mix(2.2, 3.0, noise21(in.mapUV * 9.0)), patch * 1.2)
               + float2(t * 0.02, t * -0.016) * 0.35;
    // Unutarnja voda: vidljiv nemir, meke normale (visoka frekvencija izbliza = treperenje).
    float inlandBump = 1.0;
    if (!sea) {
        if (kindEarly > 2.5) { inlandBump = 0.75; }       // jezero
        else if (kindEarly > 1.5) { inlandBump = 0.22; }  // močvara — miran mokri sjaj
        else { inlandBump = 1.05; }                       // rijeka
    }
    float nStr1 = (quality < 0.5) ? 0.55 : 0.95;
    float nStr2 = (quality < 0.5) ? 0.35 : 0.75;
    // Inland: bez 3. sloja normale — izbliza treperi kao „statički šum”.
    float nStr3 = sea ? ((quality < 0.5) ? 0.0 : 0.45) : 0.0;
    float3 n1 = sampleWaveNormal(normalMap, uv1);
    float3 n2 = sampleWaveNormal(normalMap, uv2);
    float3 nWave = normalize(n1 * 0.55 + n2 * 0.45);
    if (nStr3 > 0.01) {
        float3 n3 = sampleWaveNormal(normalMap, uv3);
        nWave = normalize(nWave * 0.7 + n3 * 0.3);
    }
    float bump = (nStr1 + nStr2 * 0.55 + nStr3 * 0.35) * mix(0.75, 1.2, patch) * inlandBump;
    float3 n = normalize(nGeo + float3(nWave.x, 0.0, nWave.y) * bump);

    float facing = saturate(dot(n, view));
    // Schlick: F0 ≈ 0.02 (voda okomito prozirna).
    float F0 = 0.02;
    float fresnel = F0 + (1.0 - F0) * pow(1.0 - facing, 5.0);

    // Paleta po tipu.
    float kind = in.waterKind;
    float3 shallow, midTeal, deepTea;
    if (sea || (kind > 0.5 && kind < 1.5)) {
        shallow = float3(0.04, 0.28, 0.48);
        midTeal = float3(0.02, 0.18, 0.38);
        deepTea = float3(0.01, 0.08, 0.26);
    } else if (kind > 1.5 && kind < 2.5) {
        // Močvara — zelenija, mutnija plitka voda iznad mulja.
        shallow = float3(0.18, 0.40, 0.12);
        midTeal = float3(0.12, 0.30, 0.09);
        deepTea = float3(0.07, 0.20, 0.06);
    } else if (kind > 2.5) {
        // Jezero — tamnije, mirnije od rijeke.
        shallow = float3(0.22, 0.46, 0.48);
        midTeal = float3(0.12, 0.32, 0.38);
        deepTea = float3(0.06, 0.20, 0.28);
    } else {
        // Rijeka — čajno-zelena plićina, tamniji kanal.
        shallow = float3(0.34, 0.50, 0.40);
        midTeal = float3(0.18, 0.36, 0.34);
        deepTea = float3(0.08, 0.22, 0.24);
    }

    float d1 = smoothstep(0.0, 0.45, depth);
    float d2 = smoothstep(0.35, 0.90, depth);
    float3 waterCol = mix(shallow, midTeal, d1);
    waterCol = mix(waterCol, deepTea, d2);

    float3 absorb = float3(
        exp(-depth * 2.4),
        exp(-depth * 0.9),
        exp(-depth * 0.45)
    );
    waterCol *= mix(float3(1.0), absorb, sea ? 0.55 : 0.28);
    if (!sea && kind < 0.5) {
        // Plitka rijeka: šljunak i mulj probijaju uz obalu.
        float3 silt = float3(0.42, 0.40, 0.28);
        waterCol = mix(silt, waterCol, smoothstep(0.06, 0.42, depth));
    } else if (!sea && kind > 1.5 && kind < 2.5) {
        float3 mud = float3(0.16, 0.24, 0.10);
        waterCol = mix(mud, waterCol, smoothstep(0.02, 0.34, depth));
    }

    float backlit = saturate(dot(n, sun));
    float translucency = smoothstep(0.55, 0.95, in.wavePeak) * backlit * (0.22 + 0.15 * (1.0 - depth));
    float3 inlandGlow = (kind > 1.5 && kind < 2.5) ? float3(0.08, 0.18, 0.06) : float3(0.12, 0.28, 0.26);
    waterCol += (sea ? float3(0.06, 0.22, 0.38) : inlandGlow) * translucency;

    float3 R = reflect(-view, n);
    float3 sky = sampleSky(R);
    float isSwampFrag = (kind > 1.5 && kind < 2.5) ? 1.0 : 0.0;
    float skyMix = sea ? 0.28 : (isSwampFrag > 0.5 ? 0.08 : 0.32);
    float3 rgb = mix(waterCol, sky, fresnel * skyMix);

    // Ušće: rijeka prelazi u plavetnilo mora, a more prima riječni tok.
    if (mouth > 0.001 && isSwampFrag < 0.5) {
        float3 riverShallow = float3(0.34, 0.50, 0.40);
        float3 riverMid = float3(0.18, 0.36, 0.34);
        float3 seaShallow = float3(0.04, 0.28, 0.48);
        float3 seaMid = float3(0.02, 0.18, 0.38);
        if (sea) {
            float3 plume = mix(riverMid, riverShallow, 0.45);
            rgb = mix(rgb, plume, mouth * 0.42);
        } else if (kind < 0.5 || kind > 2.5) {
            float3 seaCol = mix(seaShallow, seaMid, 0.55);
            rgb = mix(rgb, seaCol, mouth * 0.70);
        }
    }

    // Močvara: mutna voda, mrlje algi i listića, mulj uz rub — ne puni zeleni tepih.
    float algaeCover = 0.0;
    if (isSwampFrag > 0.5) {
        float2 luv = in.tileUV * 22.0;
        float2 cell = floor(luv);
        float2 f = fract(luv) - 0.5;
        float rnd = hash21(cell);
        float2 jitter = float2(rnd, hash21(cell + float2(3.1, 7.7))) - 0.5;
        float leaf = smoothstep(0.30, 0.12, length(f - jitter * 0.28));
        float patch = noise21(in.tileUV * 3.4 + float2(1.7, -0.8));
        float patchMask = smoothstep(0.42, 0.72, patch);
        algaeCover = saturate(leaf * patchMask * 0.95 + patchMask * 0.28);
        float3 leafA = float3(0.26, 0.50, 0.12);
        float3 leafB = float3(0.14, 0.34, 0.09);
        float3 duck = mix(leafB, leafA, rnd);
        rgb = mix(rgb, duck, algaeCover * 0.78);
        float edgeMud = 1.0 - smoothstep(0.04, 0.26, depth);
        rgb = mix(rgb, float3(0.14, 0.22, 0.09), edgeMud * 0.50);
        fresnel *= mix(0.40, 0.14, algaeCover);
    }

    // --- Odsjaj: more jak; rijeka/jezero mekši; močvara skoro ništa ---
    float3 H = normalize(sun + view);
    float ndoth = saturate(dot(n, H));
    float inlandSpec = (isSwampFrag > 0.5) ? 0.14 : ((kind > 2.5) ? 0.26 : 0.34);
    float wideSpec = pow(ndoth, sea ? 60.0 : 36.0) * (sea ? 0.55 : inlandSpec);

    float sparkle = 0.0;
    if (sea && quality >= 0.5) {
        float3 nSpark = sampleWaveNormal(normalMap, in.tileUV * 6.5 + float2(scn_frame.time * 0.11, -scn_frame.time * 0.08));
        float3 nFine = normalize(n + float3(nSpark.x, 0.0, nSpark.y) * 1.2);
        float fine = pow(saturate(dot(nFine, H)), 420.0);
        float flicker = noise21(in.tileUV * 18.0 + float2(scn_frame.time * 3.5, scn_frame.time * 2.1));
        flicker = smoothstep(0.55, 0.92, flicker);
        sparkle = fine * flicker * 1.15;
    }
    if (((!sea && kind < 0.5) || (sea && mouth > 0.08)) && quality >= 0.5) {
        // Rijeka i ušće: blagi treperavi odsjaj uz tok (ne oštre crtice).
        constexpr sampler flowSmp(filter::linear, address::clamp_to_edge);
        float2 flow = flowMap.sample(flowSmp, in.mapUV).rg * 2.0 - 1.0;
        float2 mouthFlowF = mouthSample.gb * 2.0 - 1.0;
        if (length(mouthFlowF) > 0.08) { flow = mouthFlowF; }
        float2 fdir = (length(flow) > 0.08) ? normalize(flow) : float2(1.0, 0.2);
        float along = dot(in.tileUV, fdir);
        float flick = noise21(float2(along * 2.4, dot(in.tileUV, float2(-fdir.y, fdir.x)) * 3.2) + float2(-t * 1.1, t * 0.4));
        float streak = smoothstep(0.52, 0.88, flick);
        float streakAmt = sea ? mouth : 1.0;
        sparkle += pow(ndoth, 72.0) * streak * 0.28 * streakAmt;
        rgb += float3(0.55, 0.62, 0.52) * streak * 0.06 * (1.0 - depth) * streakAmt;
    }

    rgb += (wideSpec + sparkle) * float3(0.95, 0.98, 1.0);

    // --- Pjena ---
    float foam = 0.0;
    if (sea) {
        foam += (1.0 - smoothstep(0.0, 0.22, depth)) * 0.55 * (1.0 - mouth);
        float crestNoise = noise21(in.tileUV * 4.5 + scn_frame.time * 0.3);
        float crest = smoothstep(0.68, 0.95, in.wavePeak) * mix(0.35, 1.0, crestNoise);
        foam += crest * (0.3 + fresnel * 0.15);
    } else if (kind < 0.5) {
        // Rijeka: pjena i mokri rub uz obalu. Na ušću nema lažne obale prema moru.
        float bank = 1.0 - smoothstep(0.04, 0.28, depth);
        float bankNoise = noise21(in.tileUV * 5.5 + float2(t * 0.35, -t * 0.22));
        foam += bank * mix(0.22, 0.55, bankNoise) * (1.0 - mouth);
        rgb = mix(rgb, float3(0.30, 0.28, 0.18), bank * 0.28 * (1.0 - mouth));
    }
    if (mouth > 0.15 && isSwampFrag < 0.5) {
        // Blaga pjena tamo gdje se tok rijeke miješa s morem.
        float mixFoam = smoothstep(0.35, 0.85, mouth) * (1.0 - smoothstep(0.85, 1.0, mouth) * 0.35);
        foam += mixFoam * 0.10;
    } else if (isSwampFrag > 0.5) {
        float bank = 1.0 - smoothstep(0.03, 0.20, depth);
        foam += bank * 0.08;
        rgb = mix(rgb, float3(0.13, 0.20, 0.08), bank * 0.46);
    }
    foam = saturate(foam);
    float3 foamCol = sea ? float3(0.55, 0.72, 0.75) : float3(0.62, 0.64, 0.52);
    rgb = mix(rgb, foamCol, foam * (sea ? 0.55 : 0.32));

    float rayStr = sea ? 1.15 : ((kind > 1.5 && kind < 2.5) ? 0.0 : 0.30);
    float3 rays = godRaysCamera(in.worldPos, view, sun, depth, t, quality);
    rgb += rays * rayStr;
    float sunGlare = pow(saturate(dot(-view, sun)), 24.0) * (sea ? 0.22 : 0.05);
    rgb += float3(0.75, 0.92, 1.0) * sunGlare * (0.4 + 0.6 * depth);

    float alphaLo = sea ? 0.22 : (isSwampFrag > 0.5 ? 0.68 : 0.28);
    float alphaHi = sea ? 0.55 : (isSwampFrag > 0.5 ? 0.92 : 0.70);
    float alpha = mix(alphaLo, alphaHi, depth);
    if (isSwampFrag > 0.5) {
        alpha = mix(alpha, min(0.96, alpha + 0.12), algaeCover);
    }
    alpha = mix(alpha, min(0.84, alpha + 0.10), fresnel);
    alpha = saturate(alpha + wideSpec * 0.06 + foam * 0.10);
    if (mouth > 0.001 && isSwampFrag < 0.5) {
        alpha = mix(alpha, 0.50, mouth * 0.55);
    }
    // Blagi fade samo na samom rubu mape — ne otkrivati plavi zid ispune (ranije 0.045 → traka).
    float rim = min(min(in.mapUV.x, 1.0 - in.mapUV.x), min(in.mapUV.y, 1.0 - in.mapUV.y));
    alpha *= smoothstep(0.0, 0.008, rim);
    if (alpha < 0.02) {
        discard_fragment();
    }

    return float4(saturate(rgb), alpha);
}

fragment float4 feudalismRiverFragment(RiverVertexOut in [[stage_in]],
                                       constant SCNSceneBuffer& scn_frame [[buffer(0)]],
                                       texture2d<float> normalMap [[texture(0)]],
                                       texture2d<float> depthMap [[texture(1)]],
                                       texture2d<float> flowMap [[texture(2)]],
                                       texture2d<float> mouthMap [[texture(3)]]) {
    return waterFragment(in, scn_frame, normalMap, depthMap, flowMap, mouthMap);
}

fragment float4 feudalismSeaFragment(RiverVertexOut in [[stage_in]],
                                     constant SCNSceneBuffer& scn_frame [[buffer(0)]],
                                     texture2d<float> normalMap [[texture(0)]],
                                     texture2d<float> depthMap [[texture(1)]],
                                     texture2d<float> flowMap [[texture(2)]],
                                     texture2d<float> mouthMap [[texture(3)]]) {
    return waterFragment(in, scn_frame, normalMap, depthMap, flowMap, mouthMap);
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

fragment float4 feudalismSeaFloorFragment(SeaFloorOut in [[stage_in]],
                                          constant SCNSceneBuffer& scn_frame [[buffer(0)]],
                                          texture2d<float> colorMap [[texture(0)]]) {
    constexpr sampler smp(filter::linear, address::repeat);
    float3 rock = colorMap.sample(smp, in.uv).rgb;
    float3 tint = float3(0.14, 0.42, 0.50);
    float3 base = rock * tint;

    float3 sun = normalize(float3(0.45, 0.75, 0.35));
    float3 n = normalize(in.worldNormal);
    float lit = saturate(dot(n, sun) * 0.55 + 0.45);

    float3 cam = (scn_frame.inverseViewTransform * float4(0.0, 0.0, 0.0, 1.0)).xyz;
    float3 view = normalize(cam - in.worldPos);
    // Jači caustics / zrake tamo gdje kamera gleda (prema suncu).
    float camGate = saturate(0.35 + 0.65 * pow(saturate(dot(-view, sun)), 4.0)
                           + 0.4 * saturate(-view.y));

    float t = scn_frame.time;
    float c1 = seaCaustic(in.uv, t * 0.35);
    float c2 = seaCaustic(in.uv * 1.7 + float2(0.31, -0.22), t * 0.28 + 1.7);
    float c3 = seaCaustic(in.uv * 0.65 - sun.xz * t * 0.02, t * 0.22);
    float caustic = saturate(c1 * 0.55 + c2 * 0.40 + c3 * 0.35);

    float3 sunGlow = float3(0.55, 0.82, 0.88) * caustic * lit * (0.85 + 0.55 * camGate);
    float softSpot = pow(saturate(dot(n, sun)), 4.0) * 0.18 * camGate;
    sunGlow += float3(0.7, 0.9, 0.95) * softSpot;
    // Tanki stubovi svjetla na dnu u smjeru sunca × kamere.
    float shaft = pow(caustic, 2.2) * pow(saturate(dot(-view, sun)), 8.0);
    sunGlow += float3(0.8, 0.95, 1.0) * shaft * 0.55;

    float3 rgb = base * (0.55 + 0.45 * lit) + sunGlow;
    return float4(saturate(rgb), 1.0);
}
