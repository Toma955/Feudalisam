#include <metal_stdlib>
using namespace metal;
#include <SceneKit/scn_metal>

// Uspravne karte trave. Karta stoji iznad tla; alfa reže pojedine vlati.
// Baza je tamnija, vrh svjetliji. Dvije ukrštene karte drže volumen i s boka.

struct GrassBladeNodeBuffer {
    float4x4 modelTransform;
    float4x4 modelViewProjectionTransform;
};

struct GrassBladeVertexIn {
    float3 position [[attribute(SCNVertexSemanticPosition)]];
    float3 normal [[attribute(SCNVertexSemanticNormal)]];
    float2 texcoord [[attribute(SCNVertexSemanticTexcoord0)]];
    float3 color [[attribute(SCNVertexSemanticColor)]];
};

struct GrassBladeVertexOut {
    float4 position [[position]];
    float3 worldNormal;
    float2 uv;
    float3 tint;
};

vertex GrassBladeVertexOut feudalismGrassBladeVertex(GrassBladeVertexIn in [[stage_in]],
                                                    constant SCNSceneBuffer& scn_frame [[buffer(0)]],
                                                    constant GrassBladeNodeBuffer& scn_node [[buffer(1)]]) {
    GrassBladeVertexOut out;
    float4 world = scn_node.modelTransform * float4(in.position, 1.0);
    out.position = scn_frame.viewProjectionTransform * world;
    out.worldNormal = normalize((scn_node.modelTransform * float4(in.normal, 0.0)).xyz);
    out.uv = in.texcoord;
    out.tint = in.color;
    return out;
}

fragment float4 feudalismGrassBladeFragment(GrassBladeVertexOut in [[stage_in]],
                                            constant SCNSceneBuffer& scn_frame [[buffer(0)]],
                                            texture2d<float> grassAtlas [[texture(0)]]) {
    constexpr sampler smp(filter::linear, mip_filter::linear, address::clamp_to_edge);
    float4 texel = grassAtlas.sample(smp, in.uv);
    if (texel.a < 0.38) {
        discard_fragment();
    }
    float along = saturate(in.uv.y);
    float3 rgb = texel.rgb * in.tint;
    // Geometrija drži bazu na tlu: tamnije podnožje, svjetliji vrh, i kad je slika okrenuta.
    rgb *= mix(0.62, 1.18, along);
    float3 n = normalize(in.worldNormal);
    float3 sun = normalize(float3(0.34, 0.86, 0.28));
    float wrap = saturate(dot(n, sun) * 0.55 + 0.45);
    float rim = pow(1.0 - saturate(abs(n.y)), 1.4) * 0.18;
    float3 ambient = max(scn_frame.ambientLightingColor.rgb, float3(0.40, 0.42, 0.34));
    rgb *= ambient + wrap * float3(0.70, 0.74, 0.58) + rim;
    return float4(saturate(rgb), 1.0);
}
