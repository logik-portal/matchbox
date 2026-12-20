#version 120
// AX_BokehBlur  -  pass 7 / 7  :  spectral chromatic aberration
// The image is resampled at many wavelengths, each scaled radially by a
// slightly different amount, then recombined through red/green/blue
// spectral weights. Gives smooth rainbow fringes that grow toward the
// frame edges instead of a hard three-channel split. White stays white.
// Applied only along the edges of the bokeh balls.

uniform sampler2D adsk_results_pass1;
uniform sampler2D adsk_results_pass6;
uniform float adsk_result_w, adsk_result_h;
uniform int   quality;
uniform float chromaWarp;
uniform float warpFalloff;
uniform float blurSize;

const int MAX_STEPS = 32;

vec3 spectrum(float t) {                      // t: 0 = red end, 1 = blue end
    return vec3(exp(-pow((t - 0.12) / 0.24, 2.0)),
                exp(-pow((t - 0.50) / 0.22, 2.0)),
                exp(-pow((t - 0.88) / 0.24, 2.0)));
}

void main() {
    vec2 res = vec2(adsk_result_w, adsk_result_h);
    vec2 uv  = gl_FragCoord.xy / res;
    vec4 base = texture2D(adsk_results_pass6, uv);

    if (abs(chromaWarp) < 0.0001) { gl_FragColor = base; return; }

    float aspect = res.x / res.y;
    vec2  c  = uv - 0.5;
    vec2  ca = vec2(c.x * aspect, c.y);
    float r  = length(ca) / (0.5 * sqrt(aspect * aspect + 1.0));   // 0 centre, 1 corner

    // how strongly the warp grows toward the edges (0 = even, 1 = edges only)
    float edge = mix(1.0, r * r * 2.0, clamp(warpFalloff, 0.0, 1.0));
    float amt  = chromaWarp * 0.004 * edge;

    // ---- only on the edges of bokeh balls: bright, high-contrast edges
    // inside blurred areas. Flat blur, sharp areas and the plate are untouched.
    float Rmax = blurSize * res.x / 1920.0;
    float coc  = texture2D(adsk_results_pass1, uv).a * Rmax;
    float blurMask = smoothstep(3.0, 8.0, coc);    // properly defocused areas only
    if (blurMask <= 0.0) { gl_FragColor = base; return; }

    float d = clamp(coc * 0.06, 1.5, 6.0);          // edge width scales with the discs
    float L0 = dot(base.rgb, vec3(0.2722, 0.6741, 0.0537));
    float gmax = 0.0, lmax = L0;
    for (int i = 0; i < 4; i++) {
        float a = float(i) * 0.7853982;
        vec2  o = vec2(cos(a), sin(a)) * d / res;
        float l1 = dot(texture2D(adsk_results_pass6, uv + o).rgb, vec3(0.2722, 0.6741, 0.0537));
        float l2 = dot(texture2D(adsk_results_pass6, uv - o).rgb, vec3(0.2722, 0.6741, 0.0537));
        gmax = max(gmax, abs(l1 - l2));
        lmax = max(lmax, max(l1, l2));
    }
    float edgeMask = smoothstep(0.06, 0.3, gmax / (lmax + 0.05));   // relative: works in linear
    float mask = edgeMask * blurMask;
    if (mask <= 0.001) { gl_FragColor = base; return; }

    int steps = 8;
    if (quality == 1) steps = 16;
    if (quality >= 2) steps = 32;
    float fs = float(steps);

    vec3 acc = vec3(0.0);
    vec3 ws  = vec3(0.0);
    for (int i = 0; i < MAX_STEPS; i++) {
        if (i >= steps) break;
        float t = (float(i) + 0.5) / fs;
        float s = 1.0 + (t - 0.5) * amt * 2.0;     // red pushed out, blue pulled in
        vec2  suv = 0.5 + c * s;
        vec3  w = spectrum(t);
        acc += texture2D(adsk_results_pass6, suv).rgb * w;
        ws  += w;
    }
    gl_FragColor = vec4(mix(base.rgb, acc / ws, mask), base.a);
}
