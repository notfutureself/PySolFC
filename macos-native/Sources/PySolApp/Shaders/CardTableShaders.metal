// Metal shaders for the PySolNative table.
// Phase 1: procedural felt background (radial theme gradient or table image, fine grain,
// soft vignette, triangular-PDF dithering) and rounded empty-slot outlines drawn with an SDF.
//
// Credits:
// - Signed distance function for a rounded box: Inigo Quilez, "2D distance functions",
//   https://iquilezles.org/articles/distfunctions2d/
// - Triangular-PDF dithering against gradient banding: the widely used "triangle noise"
//   technique (two uniform hashes, n1 + n2 - 1), as described by Mikkel Gjoel and others.

#include <metal_stdlib>
using namespace metal;

// Mirror of FeltUniforms in MetalRenderTypes.swift. Keep both in sync.
struct FeltUniforms {
    float2 viewportSize;   // points
    float2 tilePixelSize;  // image pixels
    float2 tilePointSize;  // image points (the size SwiftUI tiles at)
    float4 highlight;      // sRGB-encoded, straight alpha
    float4 base;           // sRGB-encoded, straight alpha
    float gradientStart;
    float gradientEnd;
    uint tileMode;         // 0 none, 1 repeat, 2 stretch, 3 aspect-fill (cover)
    float grainStrength;
    float vignetteStrength;
    float pixelsPerPoint;
    float _pad1;
    float _pad2;
};

// Mirror of SlotInstance in MetalRenderTypes.swift.
struct SlotInstance {
    float2 center;      // points, top-left origin
    float2 size;        // points
    float cornerRadius;
    float lineWidth;
    float fillAlpha;
    float strokeAlpha;
};

struct FeltVaryings {
    float4 position [[position]];
};

struct SlotVaryings {
    float4 position [[position]];
    float2 local [[user(local)]];   // points from the slot center
    float2 halfSize [[flat]];
    float radius [[flat]];
    float lineWidth [[flat]];
    float fillAlpha [[flat]];
    float strokeAlpha [[flat]];
};

constant float kSlotPad = 2.0;

static float srgbToLinear(float c) {
    return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4);
}

static float3 srgbToLinear3(float3 c) {
    return float3(srgbToLinear(c.r), srgbToLinear(c.g), srgbToLinear(c.b));
}

static float3 linearToSrgb3(float3 c) {
    c = clamp(c, 0.0, 1.0);
    return select(1.055 * pow(c, 1.0 / 2.4) - 0.055, c * 12.92, c <= 0.0031308);
}

static float hash21(float2 p) {
    float3 p3 = fract(float3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

// Inigo Quilez, rounded box SDF.
static float sdRoundedBox(float2 p, float2 b, float r) {
    float2 q = abs(p) - b + r;
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}

// MARK: Felt

vertex FeltVaryings feltVertex(uint vid [[vertex_id]]) {
    // One oversized triangle covering the viewport.
    float2 uv = float2(float((vid << 1) & 2), float(vid & 2));
    FeltVaryings out;
    out.position = float4(uv * float2(2.0, -2.0) + float2(-1.0, 1.0), 0.0, 1.0);
    return out;
}

fragment float4 feltFragment(FeltVaryings in [[stage_in]],
                             constant FeltUniforms &u [[buffer(0)]],
                             texture2d<float> tile [[texture(0)]],
                             sampler tileSampler [[sampler(0)]]) {
    float2 pixel = in.position.xy;                  // drawable pixels, top-left origin
    float ppp = max(u.pixelsPerPoint, 1.0);
    float2 point = pixel / ppp;                     // same point coordinates SwiftUI uses
    float2 center = u.viewportSize * 0.5;

    // Radial gradient, same geometry as the SwiftUI RadialGradient it replaces:
    // highlight at the center, base at gradientEnd, measured in points.
    float dist = length(point - center);
    float t = clamp((dist - u.gradientStart) / max(u.gradientEnd - u.gradientStart, 0.001), 0.0, 1.0);
    float3 color = mix(u.highlight.rgb, u.base.rgb, t);

    if (u.tileMode != 0 && tile.get_width() > 0) {
        float4 texel = float4(0.0);
        bool inside = true;
        if (u.tileMode == 1) {
            // Repeat at the image's point size, anchored at the top-left like SwiftUI.
            float2 uv = point / max(u.tilePointSize, float2(0.001));
            texel = tile.sample(tileSampler, uv);
        } else if (u.tileMode == 2) {
            float2 uv = point / max(u.viewportSize, float2(0.001));
            texel = tile.sample(tileSampler, uv);
        } else {
            // Aspect-fill, centered (TableTileFrame.cover).
            float2 img = max(u.tilePixelSize, float2(1.0));
            float s = max(u.viewportSize.x / img.x, u.viewportSize.y / img.y);
            float2 drawn = img * s;
            float2 origin = (u.viewportSize - drawn) * 0.5;
            float2 uv = (point - origin) / max(drawn, float2(0.001));
            inside = all(uv >= 0.0) && all(uv <= 1.0);
            texel = tile.sample(tileSampler, clamp(uv, 0.0, 1.0));
        }
        if (inside && texel.a > 0.0) {
            // Texture reads from an sRGB texture are linear and premultiplied; blend in linear.
            float3 under = srgbToLinear3(color);
            float3 blended = texel.rgb + under * (1.0 - texel.a);
            color = linearToSrgb3(blended);
        }
    }

    // Soft vignette: clear in the middle, gently darker toward the corners.
    float2 n = (point - center) / max(length(center), 1.0);
    float v = smoothstep(0.55, 1.25, length(n));
    color *= 1.0 - u.vignetteStrength * v;

    // Fine felt grain, fixed to pixels so it does not swim when the window resizes.
    float g = hash21(floor(pixel)) - 0.5;
    color += g * u.grainStrength;

    // Triangular-PDF dither of about +/- 1 LSB to hide banding in dark gradients.
    float d1 = hash21(pixel + float2(17.0, 59.0));
    float d2 = hash21(pixel + float2(91.0, 7.0));
    color += (d1 + d2 - 1.0) / 255.0;

    return float4(srgbToLinear3(clamp(color, 0.0, 1.0)), 1.0);
}

// MARK: Empty slots (SDF)

vertex SlotVaryings slotVertex(uint vid [[vertex_id]],
                               uint iid [[instance_id]],
                               constant SlotInstance *slots [[buffer(0)]],
                               constant float2 &viewport [[buffer(1)]]) {
    SlotInstance s = slots[iid];
    float2 corner = float2(float(vid & 1), float((vid >> 1) & 1));
    float2 halfExtent = s.size * 0.5 + kSlotPad;
    float2 local = (corner * 2.0 - 1.0) * halfExtent;
    float2 point = s.center + local;
    float2 ndc = point / max(viewport, float2(1.0)) * 2.0 - 1.0;
    SlotVaryings out;
    out.position = float4(ndc.x, -ndc.y, 0.0, 1.0);
    out.local = local;
    out.halfSize = s.size * 0.5;
    out.radius = s.cornerRadius;
    out.lineWidth = s.lineWidth;
    out.fillAlpha = s.fillAlpha;
    out.strokeAlpha = s.strokeAlpha;
    return out;
}

fragment float4 slotFragment(SlotVaryings in [[stage_in]]) {
    float r = min(in.radius, min(in.halfSize.x, in.halfSize.y));
    float d = sdRoundedBox(in.local, in.halfSize, r);
    float aa = max(fwidth(d), 0.0001);
    // Inside of the rounded rectangle.
    float inside = 1.0 - smoothstep(-aa, aa, d);
    // strokeBorder: the stroke sits inside the edge.
    float strokeOuter = inside;
    float strokeInner = 1.0 - smoothstep(-aa, aa, d + in.lineWidth);
    float stroke = strokeOuter * (1.0 - strokeInner);
    // Black fill under a white stroke, both premultiplied (blend one, oneMinusSourceAlpha).
    float fillA = in.fillAlpha * inside;
    float strokeA = stroke * in.strokeAlpha;
    float a = strokeA + fillA * (1.0 - strokeA);
    return float4(strokeA, strokeA, strokeA, a);
}
