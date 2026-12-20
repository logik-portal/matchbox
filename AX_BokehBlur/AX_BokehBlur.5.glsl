#version 120
// AX_BokehBlur  -  pass 5 / 7  :  lens bokeh (scatter-as-gather)
// Every nearby pixel is spread into an aperture disc of its own blur size.
// Bright lights are shaped around their true centre (pass 4) so rims, onion
// rings and dust stay crisp and identical in every disc, like a real lens.

uniform sampler2D adsk_results_pass1;    // boosted plate (sharp) + blur
uniform sampler2D adsk_results_pass3;    // boosted plate (prefiltered)
uniform sampler2D adsk_results_pass4;    // offset to light centre (px)
uniform float adsk_result_w, adsk_result_h;

uniform float blurSize;
uniform float blurAmount;
uniform int   quality;
uniform float catEye;
uniform bool  blurBehind;
uniform float lensCharacter;
uniform int   aperture;
uniform float bloom;
uniform float anamorphic;
uniform float hlThreshold;

#define softness        0.06
#define rimAmount       (0.6 * lensCharacter)
#define rimWidth        0.06
#define edgeBias        (0.7 * min(lensCharacter, 1.5) + 0.3 * max(lensCharacter - 1.5, 0.0))
#define onionAmount     (0.45 * lensCharacter)
#define onionRings      9.0
#define dustAmount      (1.2 * min(lensCharacter, 1.5) + 0.2 * max(lensCharacter - 1.5, 0.0))
#define dustScale       1.8
#define chromaticFringe (0.8 * min(lensCharacter, 1.5) + 0.5 * max(lensCharacter - 1.5, 0.0))
#define apertureBlades  (aperture == 0 ? 0 : aperture + 4)
#define bladeCurvature  0.15
#define bloomSize       0.25

const float TAU = 6.2831853;
const int   MAX_SAMPLES = 1024;

float hash12(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}
vec2 hash22(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.xx + p3.yz) * p3.zy);
}
float noise2(vec2 p) {
    vec2 i = floor(p); vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), f.x),
               mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), f.x), f.y);
}

float apertureEdge(vec2 q) {
    float L = length(q);
    float e = L - 1.0;
    if (apertureBlades >= 3) {
        float seg = TAU / float(apertureBlades);
        float a   = atan(q.y, q.x) + 1.5708;
        float m   = mod(a, seg) - 0.5 * seg;
        float rp  = mix(cos(0.5 * seg) / cos(m), 1.0, bladeCurvature);
        e = L / rp - 1.0;
    }
    return e;
}
float shapeEdge(vec2 q, vec2 catOff) {
    return max(apertureEdge(q), length(q - catOff) - 1.0);
}
float discProfile(float e, float aa, float wob) {
    float body = 1.0 - smoothstep(-aa, aa, e);
    if (body <= 0.0) return 0.0;
    float r01 = clamp(e + 1.0, 0.0, 1.0);
    float profile = max(1.0 + edgeBias * (r01 * r01 * r01 - 0.35), 0.3);
    float onion = 1.0 + onionAmount * 0.35 *
                  sin((r01 + wob) * onionRings * TAU) * smoothstep(0.05, 0.4, r01);
    float w   = rimWidth;
    float rim = rimAmount * exp(-pow((e + w * 0.9) / w, 2.0));
    return body * (profile * onion + rim);
}
float dustMask(vec2 q) {
    if (dustAmount <= 0.0) return 1.0;
    vec2  dq  = q * dustScale * 6.0 + 17.0;
    float mot = (noise2(dq) + 0.5 * noise2(dq * 2.3 + 7.0)) / 1.5;
    vec2  cell = floor(dq * 1.7);
    vec2  fp   = fract(dq * 1.7);
    float speck = step(0.86, hash12(cell + 3.7)) *
                  (1.0 - smoothstep(0.04, 0.12, length(fp - hash22(cell))));
    return max(1.0 - dustAmount * (0.55 * (mot - 0.5) + 0.7 * speck), 0.0);
}

void main() {
    vec2  res    = vec2(adsk_result_w, adsk_result_h);
    vec2  px     = gl_FragCoord.xy;
    vec2  uv     = px / res;
    float aspect = res.x / res.y;
    float Rmax   = max(blurSize * res.x / 1920.0, 0.001);
    float amt    = max(blurAmount / 100.0, 0.0);
    float Rg     = max(Rmax * amt, 0.001);                 // largest blur in frame
    float N      = 64.0 * pow(4.0, float(quality));
    float sig    = clamp(0.9 * Rg * sqrt(3.14159 / N), 0.0, 32.0);

    vec4  here = texture2D(adsk_results_pass1, uv);
    float cocC = here.a * Rmax;

    // Gather radius: own blur when the subject stays clean (dense, crisp),
    // otherwise the largest blur in frame so foreground discs can spill in.
    float R  = blurBehind ? cocC + 1.0 : Rg;
    R = max(R, 0.5);
    float Ns = blurBehind ? clamp(3.14159 * R * R * 1.5, 12.0, N) : N;
    int   Ni = int(Ns);

    float squeeze = 1.0 + clamp(anamorphic, 0.0, 1.0);   // 2x squeeze at 1
    float ca     = chromaticFringe * 0.03;
    float bloomR = 1.0 + bloomSize * 3.0 * step(0.0001, bloom);
    float jit    = fract(52.9829189 * fract(dot(px, vec2(0.06711056, 0.00583715))));
    float sArea  = 3.14159 * R * R / Ns;

    // the pixel's own light, treated like every other sample
    float pf0  = smoothstep(2.0 * sig, 5.0 * sig, cocC);
    vec3  col0 = mix(here.rgb, texture2D(adsk_results_pass3, uv).rgb, pf0);
        // tiny weight: only a fallback so a pixel is never empty. A full-weight
    // centre sample would print the sharp highlight over the blur.
    float w0   = 1e-4 / max(cocC * cocC, 1.0);
    vec3  acc  = col0 * w0;
    vec3  wsum = vec3(w0);
    vec3  halo = vec3(0.0);

    for (int k = 0; k < MAX_SAMPLES; k++) {
        if (k >= Ni) break;
        float fk = (float(k) + 0.5) / Ns;
        float rr = sqrt(fk) * R;
        float an = float(k) * 2.3999632 + jit * TAU;
        vec2  o  = rr * vec2(cos(an), sin(an));
        vec2  suv = (px + o) / res;
        if (suv.x < 0.0 || suv.x > 1.0 || suv.y < 0.0 || suv.y > 1.0) continue;   // nothing beyond frame

        vec4  sp = texture2D(adsk_results_pass1, suv);
        float cs = sp.a * Rmax;
        if (cs < 0.75) continue;

        // colour: prefiltered only where the disc is big enough to need it
        float pf  = smoothstep(2.0 * sig, 5.0 * sig, cs);
        vec3  col = mix(sp.rgb, texture2D(adsk_results_pass3, suv).rgb, pf);

        // shape bright lights around their real centre
        float hotT = max(hlThreshold, 0.25);
        float hot = smoothstep(hotT * 2.0, hotT * 6.0, max(col.r, max(col.g, col.b))) * pf;
        vec2  co  = texture2D(adsk_results_pass4, suv).rg * hot;
        vec2  q   = -(o + co) / cs;
        q.x *= squeeze;                                   // anamorphic: tall ovals
        if (dot(q, q) > bloomR * bloomR * 1.21) continue;

        vec2  sP     = vec2((suv.x + co.x / res.x) * aspect, suv.y + co.y / res.y) - vec2(0.5 * aspect, 0.5);
        float rDist  = length(sP) / (0.5 * aspect);
        vec2  catOff = (length(sP) > 1e-5 ? normalize(sP) : vec2(0.0)) * catEye * rDist * rDist * 0.9;
        float aa     = softness * 0.25 + 1.0 / cs;
        float wob    = 0.035 * (noise2(q * 2.5 + 3.0) - 0.5);

        float eG = shapeEdge(q, catOff);
        vec3  k3;
        if (ca > 0.0) {
            k3 = vec3(discProfile(shapeEdge(q * (1.0 - ca), catOff), aa, wob),
                      discProfile(eG, aa, wob),
                      discProfile(shapeEdge(q * (1.0 + ca), catOff), aa, wob));
        } else {
            k3 = vec3(discProfile(eG, aa, wob));
        }
        // keep sharper edge pixels from overpowering the blur around them
        float csw = blurBehind ? max(cs, 0.5 * cocC) : cs;
        k3 *= dustMask(q) * squeeze / (csw * csw);

        acc  += col * k3;
        wsum += k3;                                   // per channel: fringe never tints

        if (bloom > 0.0 && eG > -0.2) {
            float hk = exp(-max(eG, 0.0) / bloomSize) * smoothstep(bloomR * 1.1, bloomR * 0.7, length(q));
            halo += pow(col, vec3(1.3)) * hot * hk * sArea / (cs * cs);
        }
    }

    vec3 outc = acc / max(wsum, vec3(1e-6)) + halo * bloom * 0.12;
    gl_FragColor = vec4(outc, here.a);
}
