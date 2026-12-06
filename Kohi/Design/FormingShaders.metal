#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

/// A low drifting swell for a picture still forming. Two crossed waves per
/// axis at unrelated speeds, so the surface never visibly repeats.
[[ stitchable ]] float2 kohiRipple(float2 position, float time, float amplitude, float wavelength) {
    float2 p = position / wavelength;
    float dx = sin(p.y * 1.7 + time * 1.3) + 0.5 * sin(p.x * 2.9 - time * 0.9);
    float dy = cos(p.x * 1.5 - time * 1.1) + 0.5 * cos(p.y * 2.3 + time * 0.7);
    return position + float2(dx, dy) * (amplitude / 1.5);
}

/// Contrast that turns about the paper rather than mid-grey: the ground holds
/// and the ink deepens. About 0.5 a pale card goes to a glowing white sheet.
[[ stitchable ]] half4 kohiContrast(float2 position, half4 color, float slope, float pivot) {
    half p = half(pivot) * color.a;
    half3 rgb = (color.rgb - p) * half(slope) + p;
    return half4(clamp(rgb, half3(0.0h), half3(color.a)), color.a);
}
