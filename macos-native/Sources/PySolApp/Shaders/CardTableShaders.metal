// Metal shaders for the PySolNative table.
// Phase 1: procedural felt background (radial theme gradient or table image, fine grain,
// soft vignette, triangular-PDF dithering) and rounded empty-slot outlines drawn with an SDF.
// Phase 2: instanced playing cards from a texture2d_array with anisotropic mipmapping,
// analytical Gaussian rounded-rectangle soft shadows, anti-aliased rounded corners,
// optional covered-suit overlays, and SDF highlight rings.
//
// Credits:
// - Signed distance function for a rounded box: Inigo Quilez, "2D distance functions",
//   https://iquilezles.org/articles/distfunctions2d/
// - Analytical Gaussian rounded-rectangle shadow approximation: Evan Wallace,
//   "Fast Rounded Rectangle Shadows" (CC0),
//   https://madebyevan.com/shaders/fast-rounded-rectangle-shadows/
//   and Raph Levien, "Blurred rounded rectangles",
//   https://raphlinus.github.io/graphics/2020/04/21/blurred-rounded-rects.html
// - Triangular-PDF dithering against gradient banding: Mikkel Gjoel and others.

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

// Mirror of TableTransform in MetalRenderTypes.swift.
struct TableTransform {
    float2 viewportSize;   // points
    float2 canvasOrigin;   // canvas (0, 0) expressed in Metal view points
};

// Mirror of SlotInstance in MetalRenderTypes.swift.
struct SlotInstance {
    float2 center;      // canvas points, top-left origin
    float2 size;        // points
    float cornerRadius;
    float lineWidth;
    float fillAlpha;
    float strokeAlpha;
    float4 ringColor;   // sRGB RGBA; alpha == 0 uses default white stroke
};

// Mirror of DecoratorInstance in MetalRenderTypes.swift.
struct DecoratorInstance {
    float2 center;      // canvas points, top-left origin
    float2 size;        // points
    uint sliceIndex;    // slice in the decorator texture2d_array
    float2 uvMax;       // UV of the quad's bottom-right corner inside its slice
    float _pad0;
};

// Mirror of CardInstance in MetalRenderTypes.swift.
struct CardInstance {
    float2 center;          // canvas points, top-left origin
    float2 size;            // points
    float elevation;        // 0 = resting, 1 = lifted
    float rotationZ;        // radians
    float scaleX;
    float scaleY;
    float cornerRadius;
    uint sliceIndex;
    uint overlaySlice;      // 0xFFFFFFFF = none
    float ringWidth;
    float4 highlightColor;  // sRGB RGBA
    float opacity;
    float borderAlpha;
    float cardScale;
    uint flags;             // bit 0 = dimmed, bit 1 = moving, bit 2 = held
    // Phase 3 motion fields.
    int cardID;
    uint faceSlice;
    float flipAngle;        // 0 = face, pi = back (3D rotation around the vertical axis)
    float tiltX;            // pitch, radians
    float tiltY;            // roll around the vertical axis from drag velocity, radians
    int stackIndex;
    float motionPad;
};

struct DecoratorVaryings {
    float4 position [[position]];
    float2 uv [[user(uv)]];
    uint sliceIndex [[flat]];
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
    float4 ringColor [[flat]];
};

struct CardVaryings {
    float4 position [[position]];
    float2 localPos [[user(localPos)]];  // unrotated card-local points from center
    float2 halfSize [[flat]];
    float2 shadowOffsetLocal [[flat]];
    float radius [[flat]];
    float shadowSigma [[flat]];
    float shadowAlpha [[flat]];
    float contactAlpha [[flat]];
    uint sliceIndex [[flat]];
    uint overlaySlice [[flat]];
    float ringWidth [[flat]];
    float4 highlightColor [[flat]];
    float opacity [[flat]];
    float borderAlpha [[flat]];
    float cardScale [[flat]];
    uint flags [[flat]];
    uint faceSlice [[flat]];
    float flipAngle [[flat]];
    float shade [[flat]];
};

constant float kSlotPad = 2.0;
constant uint kNoOverlay = 0xFFFFFFFFu;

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

// Evan Wallace (CC0), Fast Rounded Rectangle Shadows.
static float gaussian1D(float x, float sigma) {
    const float kInvSqrt2Pi = 0.3989422804014327;
    return exp(-(x * x) / (2.0 * sigma * sigma)) * (kInvSqrt2Pi / sigma);
}

static float2 erfApprox(float2 x) {
    float2 s = sign(x);
    float2 a = abs(x);
    float2 t = 1.0 + (0.278393 + (0.230389 + 0.078108 * (a * a)) * a) * a;
    t *= t;
    return s - s / (t * t);
}

static float roundedBoxShadowX(float x, float y, float sigma, float corner, float2 halfSize) {
    float delta = min(halfSize.y - corner - abs(y), 0.0);
    float curved = halfSize.x - corner + sqrt(max(0.0, corner * corner - delta * delta));
    float2 integral = 0.5 + 0.5 * erfApprox((x + float2(-curved, curved)) * (0.7071067811865475 / sigma));
    return integral.y - integral.x;
}

static float roundedBoxShadow(float2 lower, float2 upper, float2 point, float sigma, float corner) {
    float2 center = (lower + upper) * 0.5;
    float2 halfSize = (upper - lower) * 0.5;
    point -= center;

    float low = point.y - halfSize.y;
    float high = point.y + halfSize.y;
    float start = clamp(-3.0 * sigma, low, high);
    float end = clamp(3.0 * sigma, low, high);

    float step = (end - start) / 4.0;
    float y = start + step * 0.5;
    float value = 0.0;
    for (int i = 0; i < 4; i++) {
        value += roundedBoxShadowX(point.x, point.y - y, sigma, corner, halfSize) * gaussian1D(y, sigma) * step;
        y += step;
    }
    return clamp(value, 0.0, 1.0);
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
                               constant TableTransform &xform [[buffer(1)]]) {
    SlotInstance s = slots[iid];
    float2 corner = float2(float(vid & 1), float((vid >> 1) & 1));
    float2 halfExtent = s.size * 0.5 + kSlotPad;
    float2 local = (corner * 2.0 - 1.0) * halfExtent;
    float2 point = xform.canvasOrigin + s.center + local;
    float2 ndc = point / max(xform.viewportSize, float2(1.0)) * 2.0 - 1.0;
    SlotVaryings out;
    out.position = float4(ndc.x, -ndc.y, 0.0, 1.0);
    out.local = local;
    out.halfSize = s.size * 0.5;
    out.radius = s.cornerRadius;
    out.lineWidth = s.lineWidth;
    out.fillAlpha = s.fillAlpha;
    out.strokeAlpha = s.strokeAlpha;
    out.ringColor = s.ringColor;
    return out;
}

fragment float4 slotFragment(SlotVaryings in [[stage_in]]) {
    float r = min(in.radius, min(in.halfSize.x, in.halfSize.y));
    float d = sdRoundedBox(in.local, in.halfSize, r);
    float aa = max(fwidth(d) * 0.75, 0.0005);
    float inside = 1.0 - smoothstep(-aa, aa, d);
    float strokeInner = 1.0 - smoothstep(-aa, aa, d + in.lineWidth);
    float stroke = inside * (1.0 - strokeInner);

    // Black fill under either the highlight ring or the default white stroke (premultiplied).
    float fillA = in.fillAlpha * inside;
    float3 strokeRGB;
    float strokeA;
    if (in.ringColor.a > 0.001) {
        strokeRGB = srgbToLinear3(in.ringColor.rgb);
        strokeA = stroke * in.ringColor.a;
    } else {
        strokeRGB = float3(1.0);
        strokeA = stroke * in.strokeAlpha;
    }
    float outA = strokeA + fillA * (1.0 - strokeA);
    return float4(strokeRGB * strokeA, outA);
}

// MARK: Playing cards (instanced, texture2d_array + analytical SDF shadows)

constant float kFlipFocal = 1400.0;
// Card stock thickness in design points (about 0.3 mm of paper at card scale).
constant float kCardThickness = 3.0;

// Rotates a card-local point by the flip (Y axis), drag tilt (X and Y axes), and in-plane roll (Z),
// then applies a soft perspective projection with a fixed focal distance.
static float3 cardRotate(float3 p, float flip, float tiltX, float tiltY, float roll) {
    float cf = cos(flip + tiltY);
    float sf = sin(flip + tiltY);
    float3 q = float3(p.x * cf + p.z * sf, p.y, -p.x * sf + p.z * cf);
    float cx = cos(tiltX);
    float sx = sin(tiltX);
    q = float3(q.x, q.y * cx - q.z * sx, q.y * sx + q.z * cx);
    float cs = cos(roll);
    float sn = sin(roll);
    return float3(q.x * cs - q.y * sn, q.x * sn + q.y * cs, q.z);
}

vertex CardVaryings cardVertex(uint vid [[vertex_id]],
                               uint iid [[instance_id]],
                               constant CardInstance *cards [[buffer(0)]],
                               constant TableTransform &xform [[buffer(1)]]) {
    CardInstance c = cards[iid];
    float elev = clamp(c.elevation, 0.0, 1.0);
    float cScale = max(c.cardScale, 0.4);
    float sx = max(c.scaleX, 0.02);
    float sy = max(c.scaleY, 0.02);
    float2 halfSize = c.size * 0.5 * float2(sx, sy);

    // Shadow parameters smoothly driven by card elevation (or stack-edge layer role).
    bool stackEdge = (c.flags & (1u << 4)) != 0u;
    float sigma = stackEdge
        ? max((c.elevation > 0.001 ? 2.6 : 0.9) * cScale, 0.5)
        : max(mix(2.2, 11.0, elev) * cScale, 0.6);
    float2 shadowOffsetScreen = stackEdge
        ? (c.elevation > 0.001 ? float2(0.4, 2.2) * cScale : float2(0.0, 0.4) * cScale)
        : float2(0.4 * (1.0 - elev) * cScale, mix(1.8, 10.0, elev) * cScale);
    float shadowAlpha = stackEdge
        ? (c.elevation > 0.001 ? 0.42 : 0.12)
        : mix(0.36, 0.48, elev);
    float contactAlpha = stackEdge ? 0.0 : mix(0.24, 0.0, elev);

    float flip = c.flipAngle;
    bool turned = abs(flip) > 0.0005 || abs(c.tiltX) > 0.0005 || abs(c.tiltY) > 0.0005;

    float pad = ceil(3.2 * sigma) + length(shadowOffsetScreen) + 4.0;
    float2 corner = float2(float(vid & 1), float((vid >> 1) & 1));
    float2 local = (corner * 2.0 - 1.0) * (halfSize + pad);

    float cs = cos(c.rotationZ);
    float sn = sin(c.rotationZ);
    float2 shadowOffsetLocal = float2(
        shadowOffsetScreen.x * cs + shadowOffsetScreen.y * sn,
       -shadowOffsetScreen.x * sn + shadowOffsetScreen.y * cs
    );

    float2 vp = max(xform.viewportSize, float2(1.0));
    float4 clip;
    float shade = 1.0;
    if (!turned) {
        // Flat card: identical to the Phase 2 path.
        float2 rotated = float2(local.x * cs - local.y * sn, local.x * sn + local.y * cs);
        float2 point = xform.canvasOrigin + c.center + rotated;
        float2 ndc = point / vp * 2.0 - 1.0;
        clip = float4(ndc.x, -ndc.y, 0.0, 1.0);
    } else {
        // 3D turn: rotate the corner in space, project with a fixed focal distance, and put the
        // perspective divisor in clip.w so the rasterizer interpolates localPos correctly.
        // Paper thickness: the left and right halves sit on opposite faces of a thin slab, so at
        // exactly 90 degrees the card still projects a visible ivory edge instead of vanishing.
        float halfThickness = 0.5 * kCardThickness * cScale;
        // The side follows the visible face, so the thickness always adds to the projected width
        // (never cancels the foreshortened face) on both halves of the turn.
        float sideSign = cos(flip) >= 0.0 ? 1.0 : -1.0;
        float slabZ = stackEdge ? 0.0 : (local.x < 0.0 ? -halfThickness : halfThickness) * sideSign;
        float3 q = cardRotate(float3(local, slabZ), flip, c.tiltX, c.tiltY, c.rotationZ);
        float focal = kFlipFocal * cScale;
        float w = max(focal - q.z, 1.0) / focal;          // clip.w; screen scale = 1 / w
        float2 base = xform.canvasOrigin + c.center;
        float2 ndcCenter = base / vp * 2.0 - 1.0;
        ndcCenter.y = -ndcCenter.y;
        float2 ndcScale = q.xy / vp * 2.0;                  // projected offset = q.xy / w
        clip = float4(ndcCenter.x * w + ndcScale.x, ndcCenter.y * w - ndcScale.y, 0.0, w);

        // Paper lighting while turning: the visible side's normal against a light from above-left.
        float facing = cos(flip) >= 0.0 ? 1.0 : -1.0;
        float3 n = cardRotate(float3(0.0, 0.0, facing), flip, c.tiltX, c.tiltY, c.rotationZ);
        float3 L = normalize(float3(-0.35, -0.45, 0.82));
        float diffuse = clamp(dot(n, L), 0.0, 1.0);
        shade = 1.0 + (diffuse - L.z) * 0.6;
        shade *= 1.0 - 0.10 * abs(sin(flip));
    }

    CardVaryings out;
    out.position = clip;
    out.localPos = local;
    out.halfSize = halfSize;
    out.shadowOffsetLocal = shadowOffsetLocal;
    out.radius = min(c.cornerRadius * min(sx, sy), min(halfSize.x, halfSize.y));
    out.shadowSigma = sigma;
    out.shadowAlpha = shadowAlpha;
    out.contactAlpha = contactAlpha;
    out.sliceIndex = c.sliceIndex;
    out.overlaySlice = c.overlaySlice;
    out.ringWidth = c.ringWidth;
    out.highlightColor = c.highlightColor;
    out.opacity = clamp(c.opacity, 0.0, 1.0);
    out.borderAlpha = c.borderAlpha;
    out.cardScale = cScale;
    out.flags = turned ? (c.flags | (1u << 3)) : (c.flags & ~(1u << 3));
    out.faceSlice = c.faceSlice;
    out.flipAngle = flip;
    out.shade = shade;
    return out;
}

fragment float4 cardFragment(CardVaryings in [[stage_in]],
                             texture2d_array<float> cardTextures [[texture(0)]],
                             sampler cardSampler [[sampler(0)]]) {
    float r = in.radius;
    float d = sdRoundedBox(in.localPos, in.halfSize, r);
    float aa = max(fwidth(d) * 0.75, 0.001);
    float cardMask = 1.0 - smoothstep(-aa, aa, d);

    float3 bodyRGB = float3(0.0);
    float bodyA = 0.0;

    if (cardMask > 0.0005) {
        if ((in.flags & (1u << 4)) != 0u) {
            // Procedural warm-ivory paper-edge slice for multi-card stack volume.
            float3 paperRGB = srgbToLinear3(in.highlightColor.rgb);
            float4 texel = float4(paperRGB, 1.0);
            if (in.borderAlpha > 0.001) {
                float bw = max(1.0, in.cardScale * 0.95);
                float borderInner = 1.0 - smoothstep(-aa, aa, d + bw);
                float borderA = (1.0 - borderInner) * in.borderAlpha;
                texel.rgb *= (1.0 - borderA);
                texel.a = borderA + texel.a * (1.0 - borderA);
            }
            bodyRGB = texel.rgb * cardMask;
            bodyA = texel.a * cardMask;
        } else {
        float2 uv = (in.localPos / max(in.halfSize, float2(0.001))) * 0.5 + 0.5;
        uint slice = in.sliceIndex;
        bool turned = (in.flags & (1u << 3)) != 0u;
        bool showBack = false;
        if (turned) {
            // Front/back swap exactly at 90 degrees, where the card is edge-on.
            showBack = cos(in.flipAngle) < 0.0;
            slice = showBack ? 52u : in.faceSlice;
            if (showBack) {
                uv.x = 1.0 - uv.x;
            }
        }
        float4 texel = cardTextures.sample(cardSampler, clamp(uv, 0.0, 1.0), slice);
        if (turned) {
            texel.rgb *= in.shade;
            // Edge-on paper band: blend to warm ivory with a faint vertical grain as the card
            // approaches 90 degrees, so the thin edge reads as stacked paper, not a squashed face.
            float edgeOn = smoothstep(0.955, 0.9985, 1.0 - abs(cos(in.flipAngle)));
            if (edgeOn > 0.001) {
                float grain = 0.90 + 0.10 * hash21(float2(floor(in.localPos.y * 0.9), 3.0));
                float3 ivory = srgbToLinear3(float3(0.95, 0.93, 0.87)) * grain;
                texel.rgb = mix(texel.rgb, ivory, edgeOn);
                texel.a = mix(texel.a, 1.0, edgeOn);
            }
        }

        if (in.overlaySlice != kNoOverlay && !turned) {
            float4 ov = cardTextures.sample(cardSampler, clamp(uv, 0.0, 1.0), in.overlaySlice);
            texel.rgb = ov.rgb + texel.rgb * (1.0 - ov.a);
            texel.a = ov.a + texel.a * (1.0 - ov.a);
        }

        if ((in.flags & 1u) != 0u) {
            texel.rgb *= 0.65;
        }

        // Subtle inner border so white paper cards separate cleanly in cascades.
        if (in.borderAlpha > 0.001) {
            float bw = max(1.0, in.cardScale);
            float borderInner = 1.0 - smoothstep(-aa, aa, d + bw);
            float borderA = (1.0 - borderInner) * in.borderAlpha;
            texel.rgb *= (1.0 - borderA);
            texel.a = borderA + texel.a * (1.0 - borderA);
        }

        // Selection / destination / hint ring along the rounded SDF edge.
        if (in.highlightColor.a > 0.001 && in.ringWidth > 0.001) {
            float ringInner = 1.0 - smoothstep(-aa, aa, d + in.ringWidth);
            float ringA = (1.0 - ringInner) * in.highlightColor.a;
            float3 ringRGB = srgbToLinear3(in.highlightColor.rgb);
            texel.rgb = ringRGB * ringA + texel.rgb * (1.0 - ringA);
            texel.a = ringA + texel.a * (1.0 - ringA);
        }

            bodyRGB = texel.rgb * cardMask;
            bodyA = texel.a * cardMask;
        }
    }

    // Analytical Gaussian rounded-rectangle soft shadow (zero extra shadow pass).
    // Skipped for opaque interior pixels where (1.0 - bodyA) is 0 and shadowA is discarded.
    float shadowA = 0.0;
    if (bodyA < 0.999) {
        float shadowMask = roundedBoxShadow(
            -in.halfSize,
            in.halfSize,
            in.localPos - in.shadowOffsetLocal,
            in.shadowSigma,
            r
        );
        shadowA = clamp(shadowMask * in.shadowAlpha, 0.0, 1.0);
        // Tight ambient contact occlusion when a card rests on the felt or overlaps another card
        // (gives fanned tableau columns crisp tactile separation along the top overlap seam).
        if (in.contactAlpha > 0.001) {
            float contactSigma = max(1.15 * in.cardScale, 0.5);
            float contactMask = roundedBoxShadow(
                -in.halfSize,
                in.halfSize,
                in.localPos,
                contactSigma,
                r
            );
            shadowA = max(shadowA, clamp(contactMask * in.contactAlpha, 0.0, 1.0));
        }
    }

    // Premultiplied composition: card body over black shadow, scaled by overall opacity.
    float outA = (bodyA + shadowA * (1.0 - bodyA)) * in.opacity;
    float3 outRGB = bodyRGB * in.opacity;
    return float4(outRGB, outA);
}


// MARK: Table decorators (slot glyphs and pile count badges, textured quads)

vertex DecoratorVaryings decoratorVertex(uint vid [[vertex_id]],
                                         uint iid [[instance_id]],
                                         constant DecoratorInstance *decorators [[buffer(0)]],
                                         constant TableTransform &xform [[buffer(1)]]) {
    DecoratorInstance d = decorators[iid];
    float2 corner = float2(float(vid & 1), float((vid >> 1) & 1));
    float2 local = (corner * 2.0 - 1.0) * d.size * 0.5;
    float2 point = xform.canvasOrigin + d.center + local;
    float2 ndc = point / max(xform.viewportSize, float2(1.0)) * 2.0 - 1.0;
    DecoratorVaryings out;
    out.position = float4(ndc.x, -ndc.y, 0.0, 1.0);
    // corner (0, 0) is the top-left of the quad, which is texel row 0.
    out.uv = corner * d.uvMax;
    out.sliceIndex = d.sliceIndex;
    return out;
}

fragment float4 decoratorFragment(DecoratorVaryings in [[stage_in]],
                                  texture2d_array<float> decoratorTextures [[texture(0)]],
                                  sampler decoratorSampler [[sampler(0)]]) {
    // sRGB texture reads are linear and premultiplied, matching the premultiplied blend.
    return decoratorTextures.sample(decoratorSampler, in.uv, in.sliceIndex);
}
