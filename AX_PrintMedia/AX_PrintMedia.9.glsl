#version 120
// AX_PrintMedia - pass 9: paper colour, ink on paper, light, edges, shadow, comp
uniform sampler2D front, back, reverse, adsk_results_pass3, adsk_results_pass8;
uniform float adsk_result_w, adsk_result_h, adsk_result_pixelratio, adsk_time, lightAngle, sizeAmt;
uniform float rotAmt, shineAmt, inkAmt, originalAmt, border, wearAmt;
uniform float yellowAmt, stainAmt, fadeAmt, sunAmt, textureAmt, edgeAmt;
uniform float shadowAmt, ageAmount;
uniform vec3 bgColour;
uniform int seed, hold, treatment, colourSpace, printMode, bgMode;
uniform int binding, stainSeed, ageLook;
uniform bool useEdges, useMagazine, useInk, useDamage, useFading, useStains;
uniform bool useTexture, useLight, useAge;
// fixed settings
const vec2 sheetPos = vec2(0.0);
const int outputView = 0;
const vec3 spotInk = vec3(0.80, 0.12, 0.10);
const vec3 paperTint = vec3(1.0);
const vec3 paperColour = vec3(0.80, 0.79, 0.76);
const vec3 magPaper = vec3(0.95, 0.95, 0.94);
const float glossSize = 14.0;
const float glossSoft = 0.7;
const float gutterDepth = 0.8;
const float gutterWidth = 75.0;
const vec2 glossPos = vec2(-26.0, 26.0);
const float inkDensity = 1.2;
const float pictureScale = 100.0;
const vec2 picturePos = vec2(0.0);
const float sunCover = 0.0;
const float ringSize = 125.0;
const vec2 coverPos = vec2(0.0);
const float coreBright = 0.6;
const float shadowDistance = 10.0;
const float shadowSoft = 14.0;
// what the panel controls feed. Each effect goes neutral when its button is off
#define sheetScale (useEdges ? sizeAmt : 100.0)
#define sheetRot (useEdges ? rotAmt : 0.0)
#define spine (useMagazine ? binding : 0)
#define pageStack (useMagazine && binding > 0 ? 8 : 0)
#define gloss (useMagazine ? shineAmt * 0.006000 : 0.0)
#define mottle (useInk ? inkAmt * 0.002800 : 0.0)
#define streaks (useInk ? inkAmt * 0.002000 : 0.0)
#define original (originalAmt * 0.01)
#define margin (useEdges ? border : 0.0)
#define rub aged(useDamage, wearAmt * 0.006, vec3(0.35, 0.10, 0.30), vec3(0.60, 0.10, 0.90))
#define scuffs aged(useDamage, wearAmt * 0.007, vec3(0.15, 0.10, 0.00), vec3(0.60, 0.00, 0.90))
#define wear aged(useDamage, 0.6 + wearAmt * 0.003, vec3(0.30, 0.10, 0.20), vec3(0.40, 0.10, 0.50))
#define ageing aged(useFading, 0.12 + yellowAmt * 0.012, vec3(0.90, 0.35, 0.60), vec3(0.20, 0.50, 0.50))
#define edgeAgeing aged(useFading, 0.30 + yellowAmt * 0.012, vec3(1.10, 0.30, 0.60), vec3(0.30, 0.70, 0.40))
#define stains aged(useStains, stainAmt * 0.008, vec3(0.00, 0.00, 1.10), vec3(0.00, 0.00, 0.80))
#define inkFade aged(useFading, fadeAmt * 0.012, vec3(0.35, 0.25, 0.25), vec3(0.10, 0.10, 0.60))
#define sun aged(useFading, sunAmt * 0.013, vec3(0.00, 1.30, 0.00), vec3(0.00, 0.00, 0.50))
#define foxing aged(useStains, stainAmt * 0.007, vec3(0.35, 0.00, 1.00), vec3(0.00, 0.20, 0.10))
#define rings aged(useStains, stainAmt * 0.008, vec3(0.00, 0.00, 0.00), vec3(0.80, 0.00, 0.00))
#define grease aged(useStains, stainAmt * 0.006, vec3(0.00, 0.00, 0.10), vec3(0.80, 0.00, 0.10))
#define grime aged(useStains, stainAmt * 0.008, vec3(0.35, 0.10, 0.35), vec3(0.90, 0.10, 1.00))
#define sunAngle (35.0 + float(stainSeed - 1) * 137.5)
#define ringPos (stainSeed == 1 ? vec2(22.0, -14.0) : (hash22(vec2(float(stainSeed), 5.0)) - 0.5) * 70.0)
#define fibre (useTexture ? textureAmt * 0.005000 : 0.0)
#define flecks (useTexture ? textureAmt * 0.005000 : 0.0)
#define formation (useTexture ? textureAmt * 0.005000 : 0.0)
#define showThrough (useTexture ? textureAmt * 0.003000 : 0.0)
#define tearFuzz (useEdges ? edgeAmt * 0.008000 : 0.0)
#define relief (useLight ? 1.0 : 0.0)
#define tooth (useTexture ? textureAmt * 0.003500 : 0.0)
#define shadowOpacity (useLight ? shadowAmt * 0.006000 : 0.0)
// "Look" adds its own amount to each slider. A button that is off removes both
float aged(bool on, float slider, vec3 a, vec3 b) {
    if (!on || !useAge) return 0.0;
    float k = ageLook == 1 ? a.x : (ageLook == 2 ? a.y : (ageLook == 3 ? a.z : (ageLook == 4 ? b.x : (ageLook == 5 ? b.y : (ageLook == 6 ? b.z : 0.0)))));
    return max(slider + k * ageAmount * 0.01, 0.0);
}
// ---- shared: sheet geometry (units are pixels of a 1080-line frame) ----
float unitPx() { return adsk_result_h / 1080.0; }
vec2 frameSize() { return vec2(adsk_result_w * adsk_result_pixelratio, adsk_result_h) / unitPx(); }
vec2 sheetSize() { return frameSize() * sheetScale * 0.01; }
vec2 toSheet(vec2 frag) {
    vec2 p = frag / unitPx();
    p.x *= adsk_result_pixelratio;
    p -= frameSize() * (0.5 + sheetPos * 0.01);
    float a = radians(sheetRot);
    float ca = cos(a), sa = sin(a);
    return vec2(ca * p.x + sa * p.y, -sa * p.x + ca * p.y);
}
// ---- shared: sin-free hashes and value noise (same result on every GPU) ----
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
float vnoise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), f.x),
               mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
    float s = 0.0, a = 0.5;
    for (int i = 0; i < 5; i++) {
        s += a * vnoise(p);
        p = vec2(1.616 * p.x + 1.212 * p.y, -1.212 * p.x + 1.616 * p.y) + 17.3;
        a *= 0.5;
    }
    return s / 0.96875;
}
// Print number: changes every "hold" frames when animated, so noise can boil
vec2 seedOffset() {
    float n = float(seed);
    if (hold > 0) n += floor(adsk_time / float(hold)) * 7.0;
    return vec2(mod(n * 37.17, 613.0), mod(n * 71.93, 587.0));
}
// ---- shared: treatment. 0 newspaper  1 gloss magazine  2 matte magazine ----
// Picks the newspaper or the magazine response of a control
float stock(float news, float mag) { return treatment == 0 ? news : mag; }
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

vec4 sheet(vec2 uv) { return texture2D(adsk_results_pass3, uv); }
vec3 potToLin(vec3 c) { return pow(max(c, vec3(0.0)), vec3(2.2)); }

// Loose fibres poking out of a tear
float hairs(vec2 q, float d, float len) {
    if (d < -len || d > 2.0) return 0.0;
    float a = 0.0, cell = max(len * 0.9, 2.0);
    vec2 g = q / cell, i = floor(g);
    for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
        vec2 c = i + vec2(float(x), float(y));
        vec2 r = hash22(c + seedOffset() + 5.0);
        float an = hash12(c + 71.0) * 6.2831853;
        vec2 dir = vec2(cos(an), sin(an)), v = (g - c - r) * cell;
        float s = dot(v, dir);
        v -= dir * clamp(s, -cell * 0.6, cell * 0.6);
        v += vec2(-dir.y, dir.x) * s * s * (r.x - 0.5) * 0.08;
        a = max(a, step(hash12(c + 113.0), 0.42) * (1.0 - smoothstep(0.10, 0.62, length(v))) * (0.45 + 0.55 * r.y));
    }
    return a * (1.0 - smoothstep(0.0, 1.0, -d / len)) * 0.8;
}

// Columns of unreadable copy for the far side of the sheet
float ghostCopy(vec2 q) {
    vec2 o = seedOffset();
    float col = 190.0, x = -q.x + 1000.0, c = floor(x / col), fx = fract(x / col) * col;
    float ln = floor(q.y / 8.5), fy = fract(q.y / 8.5);
    float para = step(0.90, hash12(vec2(c, ln) + o));
    float inCol = step(9.0, fx) * step(fx, col - 9.0 - para * 90.0);
    float word = smoothstep(0.30, 0.42, vnoise(vec2(x * 0.16, ln * 5.0 + c * 31.0) + o));
    float row = smoothstep(0.12, 0.35, fy) * (1.0 - smoothstep(0.55, 0.80, fy));
    float photo = step(0.80, hash12(vec2(c, floor(q.y / 150.0)) + o + 9.0));
    return mix(inCol * word * row * 0.8, inCol * (0.15 + 0.5 * fbm(q * 0.02 + o)), photo);
}

// ---- the marks of age ----
vec2 stainOffset() { return seedOffset() + vec2(mod(float(stainSeed) * 23.71, 491.0), mod(float(stainSeed) * 61.37, 457.0)); }

// How much daylight this spot has had: a gradient from the sunny side, minus the
// outline of whatever was lying on top of the page
float daylight(vec2 q, vec2 hs) {
    float a = radians(sunAngle - sheetRot);
    vec2 d = vec2(cos(a), sin(a));
    float reach = abs(d.x) * hs.x + abs(d.y) * hs.y;
    float e = 0.22 + 0.78 * smoothstep(-0.75, 0.75, dot(q, d) / max(reach, 1.0) + (fbm(q * 0.004 + stainOffset()) - 0.5) * 0.35);
    if (sunCover > 0.0) {
        vec2 p = q - coverPos * 0.01 * frameSize();
        p = vec2(0.9925 * p.x + 0.1219 * p.y, -0.1219 * p.x + 0.9925 * p.y);
        vec2 b = abs(p) - hs * sunCover * 0.01;
        float r = length(max(b, vec2(0.0))) + min(max(b.x, b.y), 0.0);
        e *= mix(0.05, 1.0, smoothstep(-5.0, 7.0, r));
    }
    return e;
}

// Rust-coloured age spots: small cores with soft halos, gathered in colonies
float foxSpots(vec2 q, float cell, float seedId) {
    vec2 o = stainOffset() + seedId, g = q / cell + o, i = floor(g);
    float a = 0.0;
    for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
        vec2 c = i + vec2(float(x), float(y)), r = hash22(c);
        vec2 at = (c + r - o) * cell;
        float colony = smoothstep(0.40, 0.70, fbm(at * 0.0065 + o + 31.0));
        if (hash12(c + 9.0) > (0.10 + 0.55 * colony) * min(foxing, 1.6)) continue;
        float size = cell * (0.06 + 0.26 * r.x * r.x);
        float d = length(q - at) / size * (0.72 + 0.6 * vnoise(q * 1.6 / size + r * 50.0));
        a += (0.55 + 0.45 * r.y) * (0.65 * exp(-d * d * 2.2) + 0.35 * (1.0 - smoothstep(0.7, 1.9, d)));
    }
    return a;
}

// One dried ring: a sharp dark rim where the pigment collected, faint inside
float mugRing(vec2 p, float rad, float id) {
    vec2 o = stainOffset() + id;
    float an = atan(p.y, p.x), r = length(p) + (fbm(p * 0.03 + o) - 0.5) * 3.5;
    vec2 u = vec2(cos(an), sin(an));
    float wet = (0.18 + 0.82 * smoothstep(0.26, 0.60, vnoise(u * 1.6 + o))), wide = 3.5 + 9.0 * vnoise(u * 2.3 + o + 7.0);
    float outer = rad, inner = rad - wide;
    float band = smoothstep(inner - 1.6, inner + 0.8, r) * (1.0 - smoothstep(outer - 0.5, outer + 0.9, r));
    float rims = exp(-abs(r - outer + 0.6) / 0.9) + 0.6 * exp(-abs(r - inner) / 1.1);
    float wash = (1.0 - smoothstep(inner - 14.0, inner, r)) * 0.05;
    return wet * (band * 0.80 + rims * 1.0) + wash;
}
float drip(vec2 p, float rad, float id) {
    float r = length(p) + (vnoise(p * 0.16 + id + stainOffset()) - 0.5) * rad * 0.35;
    return (1.0 - smoothstep(rad - 0.6, rad + 0.6, r)) * (0.22 + 0.78 * exp(-max(rad - r, 0.0) / 1.3));
}

// Greasy blots that turn the paper translucent
float greaseSpots(vec2 q, vec2 hs) {
    vec2 o = stainOffset() + 150.0;
    float g = 0.0;
    for (int i = 0; i < 7; i++) {
        vec2 r = hash22(vec2(float(i), 4.0) + o), r2 = hash22(vec2(float(i), 5.0) + o);
        float rad = 10.0 + 70.0 * r2.x * r2.x;
        vec2 p = q - (r - 0.5) * 1.8 * hs;
        float d = length(p) + (fbm(p * 0.05 + r2 * 80.0) - 0.5) * rad * 0.9;
        g = max(g, (1.0 - smoothstep(rad * 0.72, rad * 1.08, d)) * (0.45 + 0.55 * r2.y));
    }
    return g;
}

// Thumbed edges, with a few prints that still show their ridges
float handGrime(vec2 q, vec2 hs, float inside) {
    vec2 o = stainOffset() + 220.0;
    float n = fbm(q * 0.012 + o);
    float low = 0.55 + 0.45 * smoothstep(0.3, -0.9, q.y / hs.y);
    float g = exp(-max(inside, 0.0) / 48.0) * smoothstep(0.25, 0.75, n) * low * 0.55 + 0.05 * n;
    for (int i = 0; i < 7; i++) {
        vec2 r = hash22(vec2(float(i), 8.0) + o), r2 = hash22(vec2(float(i), 9.0) + o);
        vec2 c = vec2((r.x < 0.5 ? -1.0 : 1.0) * (hs.x - 26.0 - 70.0 * r2.x), (r.y - 0.62) * 1.7 * hs.y);
        float an = (r2.y - 0.5) * 1.6 + (r.x < 0.5 ? -0.9 : 0.9);
        vec2 p = q - c;
        p = vec2(cos(an) * p.x + sin(an) * p.y, -sin(an) * p.x + cos(an) * p.y);
        float body = 1.0 - smoothstep(0.55, 1.0, length(p / vec2(20.0, 28.0)));
        if (body <= 0.0) continue;
        vec2 w = p + vec2(0.0, 5.0) + (vec2(vnoise(p * 0.12 + r * 40.0), vnoise(p * 0.12 + r * 70.0)) - 0.5) * 7.0;
        float ridge = 0.5 + 0.5 * sin(length(w * vec2(1.25, 0.85)) * 1.75);
        float touch = smoothstep(0.25, 0.65, vnoise(p * 0.2 + r2 * 90.0));
        g = max(g, body * (0.22 + 0.95 * smoothstep(0.35, 0.75, ridge) * touch));
    }
    return g;
}

// ---- shared: how the print sits on the relief, and how much of it has worn off ----
// xy = nudge of the print from the relief   z = share of the print still on the paper
vec3 printWear(vec4 sh, bool inkPits) {
    vec2 res = vec2(adsk_result_w, adsk_result_h), e = 1.0 / res, uv = gl_FragCoord.xy * e;
    // Relief nudges the print, and sharp creases crack the ink off
    vec2 st = e * max(unitPx() * 1.2, 1.0);
    float hl = texture2D(adsk_results_pass3, uv - vec2(st.x, 0.0)).r, hr = texture2D(adsk_results_pass3, uv + vec2(st.x, 0.0)).r;
    float hd = texture2D(adsk_results_pass3, uv - vec2(0.0, st.y)).r, hu = texture2D(adsk_results_pass3, uv + vec2(0.0, st.y)).r;
    vec2 slope = vec2(hr - hl, hu - hd) / 2.4;
    float bend = abs(hl + hr + hd + hu - 4.0 * sh.r) / 1.44;
    float crack = smoothstep(0.16, 1.15, bend * (0.4 + 1.3 * sh.g)) * wear;

    float keep = 1.0;
    // Uneven transfer: pits in the paper stay bare
    vec2 q = toSheet(gl_FragCoord.xy), o = seedOffset();
    float pits = smoothstep(0.60, 0.92, vnoise(q * 0.7 + o) * 0.55 + (1.0 - sh.g) * 0.55);
    if (inkPits) keep *= 1.0 - mottle * stock(0.75, 0.06) * pits;
    if (rub > 0.0) {
        // Handling polishes ink off the high fibres first, in broad patches
        float patchy = smoothstep(0.30, 0.72, fbm(q * vec2(0.008, 0.011) + o + 320.0));
        float high = smoothstep(0.95 - 0.55 * min(rub, 1.4) * patchy, 1.05, sh.g * 0.65 + vnoise(q * 0.55 + o + 9.0) * 0.45);
        keep *= 1.0 - clamp(min(rub, 1.0) * (0.85 * high + 0.22 * patchy), 0.0, 0.95);
    }
    if (scuffs > 0.0) {
        // Bundles of fine scratches, each bundle with its own direction
        float s = 0.0;
        for (int i = 0; i < 4; i++) {
            vec2 r = hash22(vec2(float(i), 6.0) + o);
            float an = (r.x - 0.5) * 2.6;
            vec2 p = vec2(cos(an) * q.x + sin(an) * q.y, -sin(an) * q.x + cos(an) * q.y) + r * 900.0;
            p.y += (vnoise(p * vec2(0.006, 0.004)) - 0.5) * 30.0;
            float zone = smoothstep(0.52, 0.74, vnoise(p * vec2(0.0045, 0.012) + 70.0));
            s = max(s, zone * smoothstep(0.80, 0.93, vnoise(p * vec2(0.014, 1.15))));
            // the odd long scratch
            s = max(s, 0.9 * smoothstep(0.93, 0.98, vnoise(vec2(p.x * 0.004, p.y * 0.45) + 200.0)) * smoothstep(0.4, 0.6, vnoise(p * 0.02)));
        }
        keep *= 1.0 - clamp(s * scuffs * stock(0.65, 0.9), 0.0, 0.96);
    }
    return vec3(slope * 2.0, keep * (1.0 - clamp(crack, 0.0, 0.95)));
}
void main() {
    vec2 res = vec2(adsk_result_w, adsk_result_h);
    vec2 uv = gl_FragCoord.xy / res, e = 1.0 / res, q = toSheet(gl_FragCoord.xy), o = seedOffset();
    float U = unitPx();
    vec4 s = sheet(uv);

    vec4 sl = sheet(uv - vec2(e.x, 0.0)), sr = sheet(uv + vec2(e.x, 0.0));
    vec4 sd = sheet(uv - vec2(0.0, e.y)), su = sheet(uv + vec2(0.0, e.y));
    vec4 gx = (sr - sl) * 0.5 * U, gy = (su - sd) * 0.5 * U;      // per unit

    // Antialiased mattes from the two edge distances
    float aaP = max(length(vec2(gx.b, gy.b)) / U, 0.25 / U);
    float aaS = max(length(vec2(gx.a, gy.a)) / U, 0.25 / U);
    float skin = clamp(s.a / aaS + 0.5, 0.0, 1.0);
    float torn = smoothstep(0.8, 2.5, s.b - s.a);                 // true near tears only
    float matte = clamp(s.b / aaP + 0.5, 0.0, 1.0);
    // near a tear the pulp thins out and turns ragged
    float fuzz = tearFuzz * stock(1.0, 0.45);
    float gauge = clamp((s.b + (s.g - 0.45) * 5.0 * fuzz) / 2.2, 0.0, 1.0);
    matte = mix(matte, matte * mix(1.0, gauge, 0.75 * min(fuzz, 1.0)), torn);
    if (fuzz > 0.0) matte = max(matte, torn * hairs(q, s.b, 7.0 * fuzz));

    // ---- paper ----
    vec3 pap = potToLin(treatment == 0 ? paperColour : magPaper) * potToLin(paperTint);
    vec2 halfSheet = sheetSize() * 0.5;
    float cloud = fbm(q * 0.03 + o + 90.0);
    pap *= 1.0 + formation * stock(0.22, 0.03) * (cloud - 0.5);
    pap *= 1.0 + fibre * stock(0.34, treatment == 1 ? 0.02 : 0.07) * (s.g - 0.5);
    if (flecks > 0.0 && treatment == 0) {
        // Recycled-stock specks, plus sparse longer shives
        vec2 fg = q / 5.0 + o, fi = floor(fg);
        vec2 fr = hash22(fi + 3.0);
        float sz = 0.05 + 0.13 * hash12(fi + 8.0);
        float fl = step(1.0 - 0.10 * flecks, hash12(fi + 15.0)) * (1.0 - smoothstep(sz * 0.6, sz * 1.5, length(fg - fi - 0.25 - fr * 0.5)));
        vec2 hg = q / 26.0 + o, hi = floor(hg);
        float ha = hash12(hi + 2.0) * 6.2831853;
        vec2 hv = (hg - hi - 0.5) * 26.0, hd = vec2(cos(ha), sin(ha));
        float hs = dot(hv, hd);
        hv -= hd * clamp(hs, -6.0, 6.0); hv += vec2(-hd.y, hd.x) * hs * hs * 0.03;
        fl = max(fl, step(1.0 - 0.16 * flecks, hash12(hi + 29.0)) * (1.0 - smoothstep(0.25, 0.9, length(hv))) * 0.8);
        pap = mix(pap, pap * mix(vec3(0.30, 0.27, 0.24), vec3(0.62, 0.47, 0.30), hash12(fi + 44.0)), fl * 0.75);
    }
    // Lignin yellowing: whole sheet, and stronger where air reaches the edge
    float edgeIn = exp(-max(s.b, 0.0) / (26.0 + 60.0 * cloud));
    float age = stock(1.0, 0.25) * (ageing * (0.75 + 0.5 * cloud) + edgeAgeing * edgeIn);
    pap *= exp(-age * vec3(0.16, 0.42, 1.05));
    // Daylight browns groundwood newsprint far faster than coated stock
    float sunDose = sun > 0.0 ? sun * daylight(q, halfSheet) : 0.0;
    pap *= exp(-sunDose * stock(1.0, 0.30) * vec3(0.12, 0.34, 0.86));
    float dull = 0.0, oily = 0.0, crust = 0.0, washed = 0.0;
    if (stains > 0.0) {
        float f = fbm(q * 0.0042 + o + 130.0), lv = 0.60 - 0.12 * stains;
        float body = smoothstep(lv, lv + 0.02, f);
        float ring = body * exp(-(f - lv) / 0.012);
        pap *= exp(-stains * (body * 0.26 + ring * 1.70) * vec3(0.35, 0.62, 1.10));
        dull = body * min(stains, 1.0);
        washed = body * stains * 0.30;
        crust = ring * stains * 0.7;
    }
    if (foxing > 0.0) {
        float fx = foxSpots(q, 46.0, 3.0) + 0.8 * foxSpots(q, 17.0, 60.0) + 0.6 * foxSpots(q, 7.0, 120.0);
        pap *= exp(-min(foxing, 2.0) * min(fx, 1.6) * vec3(0.30, 0.78, 1.45));
    }
    if (rings > 0.0) {
        vec2 rp = q - ringPos * 0.01 * frameSize();
        float m = mugRing(rp, ringSize, 1.0);
        m += 0.55 * mugRing(rp - ringSize * vec2(0.62, -0.38), ringSize, 90.0);
        for (int i = 0; i < 5; i++) {
            vec2 r = hash22(vec2(float(i), 12.0) + stainOffset());
            float an = r.x * 6.2831853;
            m += drip(rp - vec2(cos(an), sin(an)) * ringSize * (1.15 + 0.9 * r.y), 2.0 + 6.0 * r.y * r.y, float(i) * 9.0) * 0.8;
        }
        pap *= exp(-rings * m * vec3(0.62, 1.10, 1.75));
        crust = min(m * rings, 1.6);
        dull = max(dull, min(m * rings, 1.0));
    }
    if (grease > 0.0) {
        oily = greaseSpots(q, halfSheet) * min(grease, 1.5);
        pap *= 1.0 - min(oily * stock(1.0, 0.7) * vec3(0.27, 0.32, 0.42), vec3(0.8));
    }
    float soil = grime > 0.0 ? grime * handGrime(q, halfSheet, s.b) : 0.0;
    pap *= exp(-soil * vec3(0.72, 0.82, 1.0));

    // ---- far side of the sheet showing through ----
    float see = showThrough + oily * 1.1;
    if (see > 0.0) {
        vec2 hs = sheetSize();
        vec2 ruv = vec2(0.5 - q.x / hs.x, 0.5 + q.y / hs.y);
        vec3 rev = vec3(0.0);
        for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++)
            rev += texture2D(reverse, clamp(ruv + vec2(float(x), float(y)) * 1.6 / hs, 0.0, 1.0)).rgb;
        rev = clamp(toLinear(rev / 9.0), 0.0, 1.0);
        float g = 1.0 - pow(dot(rev, vec3(0.2126, 0.7152, 0.0722)), 1.0 / 2.2);
        // Nothing connected reads as pure white: invent a page of copy instead
        vec3 probe = min(min(texture2D(reverse, vec2(0.2)).rgb, texture2D(reverse, vec2(0.5)).rgb),
                         min(texture2D(reverse, vec2(0.8, 0.3)).rgb, texture2D(reverse, vec2(0.35, 0.75)).rgb));
        if (min(probe.r, min(probe.g, probe.b)) > 0.999) g = max(g, ghostCopy(q));
        pap *= 1.0 - min(see, 2.0) * stock(0.42, 0.10) * g * (0.7 + 0.6 * s.g) * skin;
    }

    // ---- ink: reflectance multiplies down through each layer ----
    vec3 tC, tM, tY, tK;
    if (treatment == 0) {   // coldset inks on newsprint
        tC = vec3(0.026, 0.503, 0.838); tM = vec3(0.893, 0.192, 0.424); tY = vec3(1.000, 0.884, 0.137); tK = vec3(0.160, 0.147, 0.136);
    } else {                // heatset / magazine
        tC = vec3(0.02, 0.36, 0.78); tM = vec3(0.70, 0.02, 0.22); tY = vec3(0.98, 0.82, 0.02); tK = vec3(0.020);
    }
    if (printMode >= 2) tC = potToLin(spotInk);
    vec4 ink = texture2D(adsk_results_pass8, uv) * skin;
    // Without CMY underneath, presses run a heavier black.
    // Film thickness drifts across the sheet and streaks along the rollers
    float drift = smoothstep(0.35, 0.8, fbm(q * 0.018 + o + 60.0));
    float band = vnoise(vec2(q.x * 0.11, q.y * 0.0015) + o) * 0.6 + vnoise(vec2(q.x * 0.6, q.y * 0.003) + o) * 0.4;
    float film = (1.0 + stock(0.8, 0.15) * mottle * (0.5 - drift)) * (1.0 + stock(1.0, 0.15) * streaks * (0.35 - smoothstep(0.42, 0.85, band)));
    vec3 dn = vec3(max(inkDensity * film, 0.0));
    // Light breaks inks down unequally: yellow and magenta go first, cyan holds on,
    // carbon black barely moves. Old sunlit pages drift towards blue for this reason.
    float dose = inkFade * (0.8 + 0.4 * cloud) + sunDose * 1.25 + washed;
    vec4 left = exp(-dose * vec4(printMode >= 2 ? 1.10 : stock(0.95, 0.50), 1.35, 1.75, 0.30));
    vec3 lay = mix(vec3(1.0), pow(max(tC, vec3(0.001)), dn * left.r), ink.r)
             * mix(vec3(1.0), pow(max(tM, vec3(0.001)), dn * left.g), ink.g)
             * mix(vec3(1.0), pow(max(tY, vec3(0.001)), dn * left.b), ink.b)
             * mix(vec3(1.0), pow(max(tK, vec3(0.001)), dn * left.a * (printMode == 0 ? 1.0 : 1.3)), ink.a);

    // ---- torn rim: unprinted pulp, brighter and hairier than the surface ----
    vec3 core = mix(pap, vec3(dot(pap, vec3(0.3333))) * vec3(1.05, 1.0, 0.93), 0.45);
    core *= (1.0 + 0.32 * coreBright) * (stock(0.80, 0.88) + stock(0.42, 0.20) * s.g);
    vec3 printed = pap * lay;
    if (original > 0.0) {
        // The untouched source takes the place of the inks. It is measured against clean
        // paper, so its own colour comes back while grain, stains and wear stay on top.
        vec3 worn = printWear(s, false);
        vec2 pq = q - worn.xy, box = max(sheetSize() * 0.5 - margin, vec2(1.0));
        float zoom = max(box.x / (frameSize().x * 0.5), box.y / (frameSize().y * 0.5)) * pictureScale * 0.01;
        vec2 suv = pq / (frameSize() * max(zoom, 0.001)) + 0.5 - picturePos * 0.01;
        vec2 rim = clamp((box - abs(pq)) * U + 0.5, 0.0, 1.0);
        vec3 raw = toLinear(texture2D(front, suv).rgb);
        // it fades with the inks: red goes with cyan, green with magenta, blue with yellow
        vec3 dimmed = dose > 0.0 ? pow(max(raw, vec3(0.0)), mix(vec3(left.a), left.rgb, 0.35)) : raw;
        vec3 clean = potToLin(treatment == 0 ? paperColour : magPaper) * potToLin(paperTint);
        vec3 src = mix(pap, pap / clean * dimmed, worn.z * (useEdges ? rim.x * rim.y : 1.0));
        printed = mix(printed, src, clamp(original, 0.0, 1.0));
    }
    vec3 col = mix(core, printed, skin);

    // Dried residue sits on top of the print, so it also shows over dark ink
    col = mix(col, vec3(0.100, 0.050, 0.020), clamp(crust * 0.34, 0.0, 0.62) * skin);
    // finger grease and dirt grey the ink a little too
    col = mix(col, vec3(0.085, 0.075, 0.062), clamp(soil * 0.60, 0.0, 0.7) * skin);

    // ---- light ----
    float la = radians(lightAngle);
    vec2 L = vec2(cos(la), sin(la));
    // light direction is fixed to the frame, relief is already in frame space
    vec2 slope = vec2(gx.r, gy.r) * relief + vec2(gx.g, gy.g) * tooth * stock(0.42, treatment == 1 ? 0.02 : 0.12);
    // the skin steps down to the rim at a tear
    float lip = torn * exp(-abs(s.a) / 0.9);
    slope += vec2(gx.a, gy.a) * lip * 0.30 * min(relief, 1.0);
    vec3 N = normalize(vec3(-slope, 1.0));
    float shade = dot(N, normalize(vec3(L * 0.95, 1.0))) * sqrt(1.0 + 0.95 * 0.95);
    shade = mix(1.0, max(shade, 0.0), 0.72);
    col *= shade;

    // ---- magazine: binding, staples and the sheen of coated stock ----
    float sheen = 0.0, roll = 1.0;
    if (treatment > 0) {
        vec2 hs = sheetSize() * 0.5;
        if (spine > 0) {
            float ds = spine == 1 ? q.x + hs.x : (spine == 2 ? hs.x - q.x : abs(q.x));
            ds = max(ds, 0.0);
            float w = max(gutterWidth, 1.0);
            float occ = 0.62 * exp(-ds / (w * 0.55)) + 0.36 * exp(-ds / (w * 0.08));
            roll = 1.0 - clamp(gutterDepth * occ, 0.0, 0.97);
            if (spine >= 3) roll *= 1.0 - 0.7 * min(gutterDepth, 1.0) * (1.0 - smoothstep(0.4, 1.6, ds));
            col *= roll;
        }
        // A soft window reflected in the page, bent by every wave and crease
        vec2 pf = (gl_FragCoord.xy - 0.5 * res) / adsk_result_h;
        pf.x *= adsk_result_pixelratio;
        vec2 gp = pf - glossPos * 0.01 * vec2(frameSize().x / 1080.0, 1.0) + vec2(gx.r, gy.r) * relief * 0.9;
        float ga = la - 1.5707963;
        gp = vec2(cos(ga) * gp.x + sin(ga) * gp.y, -sin(ga) * gp.x + cos(ga) * gp.y);
        float sz = max(glossSize, 0.01) * 0.01;
        float blur = max(glossSoft, 0.02) * stock(1.0, treatment == 1 ? 1.0 : 2.2) * 0.35;
        vec2 gd = max(abs(gp) - vec2(sz * 1.9, sz * 0.55), vec2(0.0));
        float win = exp(-dot(gd, gd) / (blur * blur));
        float amt = gloss * (treatment == 1 ? 1.0 : 0.30);
        // bare pulp at a tear has no coating, so it does not shine
        sheen = amt * (0.17 * win + 0.006) * (0.15 + 0.85 * skin) * roll * (1.0 - 0.6 * dull);
        col += sheen;
        if (spine == 4) {
            vec2 sp = vec2(q.x, abs(q.y) - hs.y * 0.52);
            float sdS = length(vec2(sp.x, max(abs(sp.y) - 17.0, 0.0)));
            float drop = length(vec2(sp.x - 1.4, max(abs(sp.y + 1.2) - 17.0, 0.0)));
            col *= 1.0 - 0.6 * (1.0 - smoothstep(0.8, 3.4, drop));
            float px = 0.5 / U;
            float wire = 1.0 - smoothstep(2.0 - px, 2.0 + px, sdS);
            float curve = sqrt(max(1.0 - sp.x * sp.x / 4.2, 0.0));
            vec3 metal = vec3(0.10, 0.10, 0.105) + 0.45 * curve * curve
                       + 0.7 * exp(-(sp.x + 0.5) * (sp.x + 0.5) / 0.12);
            metal *= 0.8 + 0.3 * vnoise(vec2(q.x, q.y * 0.4) + 9.0);
            col = mix(col, metal, wire);
        }
    }

    // ---- background and cast shadow ----
    vec4 bk = texture2D(back, uv);
    vec3 bg = bgMode == 0 ? toLinear(bk.rgb) : (bgMode == 1 ? potToLin(bgColour) : vec3(0.0));
    vec2 so = L * shadowDistance * U * vec2(1.0 / adsk_result_pixelratio, 1.0);
    // Pages underneath fan out towards the lower right of the sheet
    float stackA = 0.0;
    vec3 stackC = vec3(0.0);
    vec2 fan = vec2(0.0);
    if (treatment > 0 && pageStack > 0) {
        float a = radians(sheetRot), ca = cos(a), sa = sin(a);
        float run = 0.0, prev = s.b;
        for (int i = 1; i <= 16; i++) {
            if (i > pageStack) break;
            float r = hash12(vec2(float(i), 3.0) + o);
            run += 1.0 + 1.3 * r;
            vec2 v = vec2(run, -run * 0.55 - (r - 0.5));
            fan = vec2(ca * v.x - sa * v.y, sa * v.x + ca * v.y) * U * vec2(1.0 / adsk_result_pixelratio, 1.0);
            float di = sheet(clamp(uv - fan * e, 0.0, 1.0)).b;
            float ai = clamp(di * U + 0.5, 0.0, 1.0);
            // each edge sits in the shade of the page above it
            float lit = (0.70 + 0.25 * r) * (0.35 + 0.65 * smoothstep(0.0, 1.8, -prev));
            stackC += (1.0 - stackA) * ai * potToLin(magPaper) * potToLin(paperTint) * exp(-ageing * 0.25 * vec3(0.16, 0.42, 1.05)) * lit;
            stackA += (1.0 - stackA) * ai;
            prev = di;
        }
    }
    float ds = sheet(clamp(uv + (so - fan) * e, 0.0, 1.0)).b;
    float soft = max(shadowSoft, 0.5);
    float sh = smoothstep(-soft, soft, ds);
    float contact = smoothstep(-3.5, 1.0, fan == vec2(0.0) ? s.b : sheet(clamp(uv - fan * e, 0.0, 1.0)).b);
    sh = max(sh, contact * 0.55) * shadowOpacity;
    if (bgMode != 2) bg *= 1.0 - clamp(sh, 0.0, 1.0);

    bg = bg * (1.0 - stackA) + stackC;
    vec3 outc = mix(bg, col, matte);
    float al = max(matte, stackA + matte * (1.0 - stackA));
    if (outputView == 1) { gl_FragColor = vec4(fromLinear(pap * lay), 1.0); return; }
    if (outputView == 2) { gl_FragColor = vec4(fromLinear(mix(core, pap, skin) * shade * matte), matte); return; }
    if (outputView == 3) { gl_FragColor = vec4(vec3(al), al); return; }
    if (outputView == 4) { sh = clamp(sh, 0.0, 1.0) * (1.0 - al); gl_FragColor = vec4(vec3(sh), sh); return; }
    if (outputView == 5) { gl_FragColor = vec4(1.0 - ink.rgb * (1.0 - ink.a) - ink.a, 1.0); return; }
    gl_FragColor = vec4(fromLinear(outc), al);
}
