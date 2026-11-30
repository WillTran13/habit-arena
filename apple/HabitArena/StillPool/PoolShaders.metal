// The Still Pool's water (docs/STILL_POOL.md, section 3). A distortion moves where each pixel is
// read from: rings spread from where the stone fell, and a slow drift keeps the surface alive.
// Lengths are screen pixels; the Swift side scales them to the window.

#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// One ring: centre (x, y), radius, strength in pixels (0: none). The pool is a flat surface seen
// from above at a slant, so a ring is an ellipse: `squash` is its height over its width.
static float2 poolRing(float2 p, float4 r, float width, float freq, float squash) {
    if (r.w <= 0.0) { return float2(0.0); }
    float2 v = p - r.xy;
    v.y /= max(squash, 0.05);
    float d = length(v);
    if (d < 0.001) { return float2(0.0); }
    float x = (d - r.z) / max(width, 1.0);
    float band = exp(-x * x);
    float wave = sin((d - r.z) * freq);
    float2 dir = v / d;
    dir.y *= squash;
    return dir * (r.w * band * wave);
}

// Up to four rings, and the calm drift: `amp` pixels, `freq` per pixel, `phase` in radians.
[[ stitchable ]] float2 poolRipples(float2 p, float4 r0, float4 r1, float4 r2, float4 r3,
                                    float width, float freq, float squash, float amp, float dfreq, float phase) {
    float2 o = poolRing(p, r0, width, freq, squash) + poolRing(p, r1, width, freq, squash)
             + poolRing(p, r2, width, freq, squash) + poolRing(p, r3, width, freq, squash);
    float dx = amp * sin(p.y * dfreq + phase) + amp * 0.4 * sin(p.y * dfreq * 2.3 - phase * 1.3);
    float dy = amp * 0.25 * sin(p.x * dfreq * 0.5 + phase * 0.7);
    return p + o + float2(dx, dy);
}
