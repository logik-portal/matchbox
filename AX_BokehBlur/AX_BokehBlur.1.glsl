#version 120
// AX_BokehBlur  -  pass 1 / 5  :  highlight expansion, blur radius, twinkle
// out.rgb = plate with highlights boosted (scene-linear energy for bokeh)
// out.a   = blur radius / max radius

uniform sampler2D front;
uniform sampler2D depth;                 // depth matte: white = full blur, black = sharp
uniform float adsk_result_w, adsk_result_h;
uniform float adsk_time;

uniform float blurSize;
uniform float blurAmount;
uniform bool  invertMatte;

uniform float hlThreshold;
uniform float highlightBoost;
uniform float twinkleSpeed;
uniform float twinkle;
#define matteGamma 1.0
#define hlKnee 0.2
#define hlGain (highlightBoost)
#define hlSaturation 1.2
#define pointOnly 1.0
#define pointSize 10.0
#define shimmerSpeed (twinkleSpeed)
#define shimmerAmount (twinkle)
#define blinkAmount (0.5 * twinkle)
#define sparkleAmount (0.4 * twinkle)
#define cellSize 12.0
#define seed 1.0
#define timeOffset 0.0


float hash11(float p) { p = fract(p * 0.1031); p *= p + 33.33; p *= p + p; return fract(p); }
float hash12(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}
float vnoise1(float x) {
    float i = floor(x); float f = fract(x);
    f = f * f * (3.0 - 2.0 * f);
    return mix(hash11(i), hash11(i + 1.0), f);
}

// Per-"light" brightness over time: shimmer, blink and sparkle.
float twinkleGain(vec2 cell, float T) {
    float hp = hash12(cell + seed * 17.0 + 0.3);
    float hk = hash12(cell * 1.37 + seed * 3.0 + 5.1);
    float hb = hash12(cell * 0.71 + seed * 9.0 + 2.7);
    float rate  = mix(0.55, 1.7, hp);
    float tt    = T * rate + hk * 97.0;
    float flick = 0.6 * vnoise1(tt * 3.1) + 0.4 * vnoise1(tt * 7.7 + 13.0);
    float g     = mix(1.0, 0.25 + 1.5 * flick, shimmerAmount);
    float bn    = vnoise1(T * rate * 0.45 + hb * 61.0);
    float thr   = blinkAmount * 0.75 * hash12(cell + 9.13);
    float gate  = smoothstep(thr - 0.03, thr + 0.03, bn);
    g *= mix(0.02, 1.0, gate);
    g += pow(vnoise1(tt * 11.0 + 41.0), 10.0) * sparkleAmount * 6.0 * gate;
    return g;
}

void main() {
    vec2 res = vec2(adsk_result_w, adsk_result_h);
    vec2 uv  = gl_FragCoord.xy / res;
    vec3 c   = texture2D(front, uv).rgb;

    // ---- blur radius from the gradient
    float m = clamp(texture2D(depth, uv).r, 0.0, 1.0);
    if (invertMatte) m = 1.0 - m;
    m = pow(m, max(matteGamma, 0.01));
    m *= max(blurAmount / 100.0, 0.0);
    float cocPx = m * blurSize * res.x / 1920.0;

    // ---- highlight expansion (display-referred highlights -> light energy)
    float mx = max(c.r, max(c.g, c.b));
    float hl = smoothstep(hlThreshold, hlThreshold + max(hlKnee, 0.001), mx);
    hl *= smoothstep(1.5, 8.0, cocPx);          // lights only bloom once properly defocused

    // isolation: a point light must be much brighter than EVERY pixel on a
    // ring around it. Flat areas, edges and long thin speculars (which
    // continue past the ring) are left alone.
    if (pointOnly > 0.0 && hl > 0.0) {
        float pr = max(pointSize, 1.0) * res.x / 1920.0;
        float nb = 0.0;
        for (int i = 0; i < 12; i++) {
            float a = float(i) * 0.5235988;
            vec2  o = vec2(cos(a), sin(a)) * pr * ((i < 6) ? 1.0 : 1.8) / res;
            vec3  s = texture2D(front, uv + o).rgb;
            nb = max(nb, max(s.r, max(s.g, s.b)));
        }
        float contrast = clamp((mx - nb) / max(mx, 1e-4), 0.0, 1.0);
        hl *= mix(1.0, smoothstep(0.45, 0.8, contrast), pointOnly);
    }

    float g = 1.0;
    if (shimmerAmount + blinkAmount + sparkleAmount > 0.0 && hl > 0.0) {
        float T  = (adsk_time + timeOffset) / 24.0 * shimmerSpeed;
        float cs = max(cellSize, 1.0) * res.x / 1920.0;
        vec2  p  = gl_FragCoord.xy / cs - 0.5;
        vec2  i  = floor(p);
        vec2  f  = fract(p);
        f = f * f * (3.0 - 2.0 * f);
        g = mix(mix(twinkleGain(i, T),                  twinkleGain(i + vec2(1.0, 0.0), T), f.x),
                mix(twinkleGain(i + vec2(0.0, 1.0), T), twinkleGain(i + vec2(1.0, 1.0), T), f.x), f.y);
    }

    float lum = dot(c, vec3(0.2126, 0.7152, 0.0722));
    vec3  hc  = max(mix(vec3(lum), c, hlSaturation), 0.0);
    // A point light's energy spreads over the whole disc, so real lights
    // (which were never clipped) carry far more energy than the plate shows.
    // Scale the extra energy with disc area: bokeh balls keep their
    // brightness at every blur size instead of fading to grey.
    float spread = min(cocPx * cocPx / 12.0, 1500.0);
    // The extra energy follows the light's colour, not its level: scene-linear
    // (ACEScg) lights already carry their real energy and aren't multiplied
    // again; clipped display-referred lights get lifted back up.
    vec3  hiE = (hc / max(mx, 1.0)) * (hlGain / 12.0) * spread * hl;
    vec3  outc = mix(c, hc, hl) * mix(1.0, g, hl) + hiE * g;

    gl_FragColor = vec4(max(outc, 0.0), m);
}
