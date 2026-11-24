// Distortions for the painted break scenes (PaintedScenes.swift). Each one moves where a pixel
// is read from, so a still painting can sway, swim, pulse or ripple without new art.
// A distortion returns the source position for the pixel at `p`; small offsets keep it calm.
// `box` is the sprite's rectangle in the layer: (x, y, width, height). Its height is read as at
// least 1 pixel, so a sprite drawn with no size (a window not laid out yet) cannot divide by zero.

#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// A plant or tree rooted at its bottom edge bends in the wind; the top moves most.
[[ stitchable ]] float2 paintSway(float2 p, float4 box, float amp, float phase, float wave, float power) {
    float v = clamp((box.y + box.w - p.y) / max(box.w, 1.0), 0.0, 1.0);
    float dx = amp * pow(v, power) * sin(phase + wave * v);
    return float2(p.x - dx, p.y);
}

// A flame licks upward: the tip bends and the whole flame stretches a little.
[[ stitchable ]] float2 paintFlame(float2 p, float4 box, float amp, float phase, float stretch) {
    float bottom = box.y + box.w;
    float v = clamp((bottom - p.y) / max(box.w, 1.0), 0.0, 1.0);
    float dx = amp * pow(v, 1.5) * sin(phase + 7.0 * v) + amp * 0.35 * v * sin(phase * 1.7 - 11.0 * v);
    float y = bottom - (bottom - p.y) / stretch;
    return float2(p.x - dx, y);
}

// A jellyfish: the bell widens and narrows from its top; the tentacles trail a slow wave.
// `bell` is where the bell ends (0 top ... 1 bottom); `pulse` is about -0.06 ... 0.06.
[[ stitchable ]] float2 paintJelly(float2 p, float4 box, float bell, float pulse, float amp, float phase) {
    float ty = (p.y - box.y) / max(box.w, 1.0);
    float cx = box.x + box.z * 0.5;
    float wb = 1.0 - smoothstep(bell, bell + 0.2, ty);
    float sx = 1.0 + pulse * (0.3 + 0.7 * wb);
    float sy = 1.0 - pulse * 0.5;
    float t = smoothstep(bell * 0.85, 1.0, ty);
    float dx = amp * pow(t, 1.2) * sin(phase - 9.0 * ty) + amp * 0.45 * t * sin(phase * 0.63 - 4.0 * ty + 1.3);
    return float2(cx + (p.x - cx) / sx - dx, box.y + (p.y - box.y) / sy);
}

// A fish seen from above, head at the top: a wave runs from head to tail, the tail moves most.
[[ stitchable ]] float2 paintSwim(float2 p, float4 box, float amp, float phase) {
    float v = clamp((p.y - box.y) / max(box.w, 1.0), 0.0, 1.0);
    float env = 0.1 + 0.9 * v * v;
    float dx = amp * env * sin(phase - 5.5 * v);
    return float2(p.x - dx, p.y);
}

// Aurora curtains: folds rise and fall along the curtain and drift sideways.
[[ stitchable ]] float2 paintCurtain(float2 p, float amp, float freq, float phase) {
    float dy = amp * (sin(p.x * freq + phase) + 0.5 * sin(p.x * freq * 2.3 - phase * 1.3 + 1.7));
    float dx = amp * 0.5 * sin(p.y * freq * 1.7 + phase * 0.8);
    return float2(p.x + dx, p.y + dy);
}

// Water: rows shift side to side, as in a reflection or through a pond surface.
[[ stitchable ]] float2 paintRipple(float2 p, float amp, float freq, float phase) {
    float dx = amp * sin(p.y * freq + phase) + amp * 0.4 * sin(p.y * freq * 2.7 - phase * 1.4);
    float dy = amp * 0.3 * sin(p.x * freq * 0.6 + phase * 0.7);
    return float2(p.x + dx, p.y + dy);
}
