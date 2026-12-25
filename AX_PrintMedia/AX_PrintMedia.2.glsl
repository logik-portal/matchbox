#version 120
// AX_PrintMedia - pass 2: vertical blur, then set how much sub-dot detail survives
uniform sampler2D front, adsk_results_pass1;
uniform float adsk_result_w, adsk_result_h, pitch, brightness, contrastAmt, colourAmt;
uniform int colourSpace, treatment;
uniform bool usePicture;
// what the panel controls feed. Each effect goes neutral when its button is off
#define exposure (usePicture ? brightness : 0.0)
#define contrast (usePicture ? contrastAmt : 1.0)
#define midtones (usePicture ? 1.1 : 1.0)
#define saturation (usePicture ? colourAmt : 1.0)
#define detail (usePicture ? 1.4 : 1.0)
float unitPx() { return adsk_result_h / 1080.0; }
// ---- shared: working space <-> linear Rec.709 ----
// 0 Rec.709 video (2.4)  1 sRGB  2 Scene-linear Rec.709  3 ACEScg  4 ACEScct
vec3 ap1to709(vec3 c) {
    return vec3(dot(c, vec3( 1.705051, -0.621792, -0.083259)),
                dot(c, vec3(-0.130256,  1.140805, -0.010548)),
                dot(c, vec3(-0.024003, -0.128969,  1.152972)));
}
vec3 r709toap1(vec3 c) {
    return vec3(dot(c, vec3(0.613097, 0.339523, 0.047379)),
                dot(c, vec3(0.070194, 0.916354, 0.013452)),
                dot(c, vec3(0.020616, 0.109570, 0.869815)));
}
float cctToLin(float x) { return x > 0.155251141552511 ? exp2(x * 17.52 - 9.72) : (x - 0.0729055341958355) / 10.5402377416545; }
float linToCct(float x) { return x > 0.0078125 ? (log2(x) + 9.72) / 17.52 : 10.5402377416545 * x + 0.0729055341958355; }
float srgbToLin(float x) { return x > 0.04045 ? pow((x + 0.055) / 1.055, 2.4) : x / 12.92; }
float linToSrgb(float x) { return x > 0.0031308 ? 1.055 * pow(x, 1.0 / 2.4) - 0.055 : x * 12.92; }
vec3 toLinear(vec3 c) {
    if (colourSpace == 0) return pow(max(c, vec3(0.0)), vec3(2.4));
    if (colourSpace == 1) return vec3(srgbToLin(c.r), srgbToLin(c.g), srgbToLin(c.b));
    if (colourSpace == 3) return ap1to709(c);
    if (colourSpace == 4) return ap1to709(vec3(cctToLin(c.r), cctToLin(c.g), cctToLin(c.b)));
    return c;
}
vec3 fromLinear(vec3 c) {
    if (colourSpace == 0) return pow(max(c, vec3(0.0)), vec3(1.0 / 2.4));
    if (colourSpace == 1) return vec3(linToSrgb(c.r), linToSrgb(c.g), linToSrgb(c.b));
    if (colourSpace == 3) return r709toap1(c);
    if (colourSpace == 4) { c = r709toap1(c); return vec3(linToCct(c.r), linToCct(c.g), linToCct(c.b)); }
    return c;
}
// ---- shared: treatment. 0 newspaper  1 gloss magazine  2 matte magazine ----
// Picks the newspaper or the magazine response of a control
float stock(float news, float mag) { return treatment == 0 ? news : mag; }
// ---- shared: turn the plate into a display-referred picture ready for separation ----
vec3 shoulder(vec3 x) {
    const float a = 0.6;
    vec3 hi = a + (1.0 - a) * (1.0 - exp(-(x - a) / (1.0 - a)));
    return mix(x, hi, step(vec3(a), x));
}
vec3 prepPicture(vec2 uv) {
    vec3 c = max(toLinear(texture2D(front, uv).rgb), vec3(0.0)) * exp2(exposure);
    if (colourSpace >= 2) c = shoulder(c);
    c = pow(clamp(c, 0.0, 1.0), vec3(1.0 / 2.2));
    c = clamp((c - 0.5) * contrast + 0.5, 0.0, 1.0);
    c = pow(c, vec3(1.0 / max(midtones, 0.01)));
    float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
    return clamp(mix(vec3(l), c, saturation), 0.0, 1.0);
}
// Gaussian reach of roughly half a halftone cell
float blurSigma() { return max(pitch * stock(1.0, 0.6) * 0.42, 0.35) * unitPx(); }
void main() {
    vec2 res = vec2(adsk_result_w, adsk_result_h);
    vec2 uv = gl_FragCoord.xy / res;
    float s = blurSigma(), stp = max(s * 3.0 / 12.0, 1.0);
    vec3 acc = vec3(0.0);
    float wsum = 0.0;
    for (int i = -12; i <= 12; i++) {
        float y = float(i) * stp;
        float w = exp(-0.5 * y * y / (s * s));
        acc += w * texture2D(adsk_results_pass1, uv + vec2(0.0, y / res.y)).rgb;
        wsum += w;
    }
    acc /= wsum;
    // detail 0 = one tone per dot, 1 = straight, above 1 = press sharpening
    gl_FragColor = vec4(clamp(acc + (prepPicture(uv) - acc) * detail, 0.0, 1.0), 1.0);
}
