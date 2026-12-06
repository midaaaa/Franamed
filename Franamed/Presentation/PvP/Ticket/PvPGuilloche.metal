//
//  PvPMosaicFoil.metal
//  Franamed
//
//  Created by Claude on 20.11.2026.
//

#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

namespace pvp_guilloche {
    constant float tau = 6.28318;

    inline float3 spectrum(float phase) {
        return 0.5 + 0.5 * cos(tau * (phase + float3(0.0, 0.33, 0.67)));
    }

    /// A thin anti-aliased line wherever `value` crosses a whole number; `scale` is value units per point.
    inline float lines(float value, float scale, float width) {
        float d = abs(fract(value + 0.5) - 0.5) / max(scale, 1e-4);
        return 1.0 - smoothstep(width * 0.5, width * 0.5 + 0.8, d);
    }
}

/// Banknote guilloche: a rosette of interlaced sine rings in the middle and wave bands
/// at the top and bottom.
/// - `style` 0: rainbow — the colour runs along the lines and cycles as the phone tilts.
/// - `style` 1: banknote — the lines carry `tint`; tilting only shifts it towards neighbouring hues.
/// `tilt` is in laps (0…1, wrapping), so every use of it is periodic with a whole number of turns:
/// the pattern never jumps when the phase wraps around.
[[stitchable]] half4 pvpGuilloche(float2 position, half4 color, float2 size, float2 tilt, float strength,
                                  float style, half4 tint) {
    using namespace pvp_guilloche;
    float2 uv = position / max(size, float2(1.0));
    float2 c = size * 0.5;
    float2 p = position - c;
    float r = length(p);
    float a = atan2(p.y, p.x);
    float unit = size.x / 293.0;

    // Banknote rosette, centred on the poster: three woven "rope" bands (each eight sine rings
    // offset in phase, so they braid), a petal star in the middle and a fine engraved fill.
    float radius = r / unit;
    float rosette = 0.0;
    const float bands[3] = {46.0, 88.0, 128.0};
    const float lobes[3] = {16.0, 28.0, 40.0};
    const float depth[3] = {9.0, 11.0, 9.0};
    for (int b = 0; b < 3; b++) {
        for (int k = 0; k < 8; k++) {
            float phaseK = tau * float(k) / 8.0;
            float ring = bands[b] + depth[b] * sin(lobes[b] * a + phaseK)
                + 2.5 * sin((lobes[b] * 0.5) * a - phaseK * 2.0);
            float d = abs(radius - ring) * unit;
            rosette = max(rosette, 1.0 - smoothstep(0.28, 0.95, d));
        }
    }
    // Petal star: nested copies of a six-fold flower.
    for (int k = 1; k <= 6; k++) {
        float scale = float(k) / 6.0;
        float petal = scale * (14.0 + 12.0 * abs(cos(3.0 * a + scale * 1.4)));
        float d = abs(radius - petal) * unit;
        rosette = max(rosette, (1.0 - smoothstep(0.25, 0.9, d)) * 0.9);
    }
    // Outer guard ring and a fine engraved fill that fades towards the rim, like intaglio shading.
    rosette = max(rosette, 1.0 - smoothstep(0.3, 1.0, abs(radius - 150.0) * unit));
    float engraved = lines((radius + 2.0 * sin(a * 60.0)) / 3.0, 1.0 / (3.0 * unit), 0.35)
        * smoothstep(150.0, 140.0, radius) * smoothstep(20.0, 40.0, radius) * 0.28;
    rosette = max(rosette, engraved);

    // Wave bands near the top and bottom edges.
    float x = position.x / unit;
    float y = position.y / unit;
    float band = 0.0;
    for (int i = 0; i < 7; i++) {
        float fi = float(i);
        float top = 26.0 + fi * 4.2 + 5.0 * sin(x * 0.07 + fi * 0.5);
        float bottom = size.y / unit - 30.0 - fi * 4.2 + 5.0 * sin(x * 0.07 - fi * 0.5 + 1.3);
        band = max(band, 1.0 - smoothstep(0.35, 1.1, abs(y - top) * unit));
        band = max(band, 1.0 - smoothstep(0.35, 1.1, abs(y - bottom) * unit));
    }

    float ink = max(rosette, band * 0.8);
    float turnX = tau * tilt.x;
    float turnY = tau * tilt.y;
    float3 line;
    if (style < 0.5) {
        // One whole lap around the rosette, so the left side (where atan2 wraps) meets itself.
        float hue = a / tau + radius * 0.004 + uv.y * 0.5 + tilt.x - tilt.y;
        float sweep = 0.55 + 0.45 * sin(tau * (uv.x * 0.8 + uv.y * 0.6) - turnX - turnY);
        line = mix(float3(0.55), spectrum(hue), 0.8) * (0.35 + 0.65 * sweep);
    } else {
        // Printed ink with an iridescent strip: the hue leans a little either way as the light moves.
        float3 inkColor = float3(tint.rgb);
        float lean = 0.07 * sin(turnX + uv.x * 2.4 + uv.y * 1.3) + 0.05 * sin(turnY - uv.y * 3.1);
        // Rotate the ink colour's hue by `lean` turns around the grey axis (Rodrigues).
        float angle = tau * lean;
        float3 k = normalize(float3(1.0));
        float cosA = cos(angle);
        float3 rotated = inkColor * cosA + cross(k, inkColor) * sin(angle) + k * dot(k, inkColor) * (1.0 - cosA);
        float glint = 0.5 + 0.5 * sin(tau * (uv.x * 0.7 - uv.y * 0.9) + turnX - turnY);
        line = mix(rotated, rotated * 1.35 + 0.08, glint * 0.6);
    }
    float3 base = float3(color.rgb) / max(float(color.a), 0.001);
    float3 mixed = mix(base, line, ink * strength);
    return half4(half3(clamp(mixed, 0.0, 1.0) * float(color.a)), color.a);
}
