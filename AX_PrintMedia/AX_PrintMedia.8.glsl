#version 120
// AX_PrintMedia - pass 8: separations and halftone screens
// Result is ink coverage: r = cyan (or spot colour)  g = magenta  b = yellow  a = black
uniform sampler2D adsk_results_pass2, adsk_results_pass3, adsk_results_pass7;
uniform float adsk_result_w, adsk_result_h, adsk_result_pixelratio, adsk_time, pitch, sizeAmt;
uniform float rotAmt, border, inkAmt, wearAmt, ageAmount;
uniform int seed, hold, treatment, printMode, quality, pattern;
uniform int ageLook;
uniform bool useEdges, useDots, useInk, useDamage, useAge;
// fixed settings
const float pictureScale = 100.0;
const vec2 sheetPos = vec2(0.0);
const vec2 picturePos = vec2(0.0);
const int fadeShape = 0;
const float fadeWidth = 35.0;
const float fadeCurve = 1.0;
const float gridStretch = 1.0;
const float gridSkew = 0.0;
const vec2 gridCentre = vec2(0.0);
const float dotEdge = 0.12;
const float dotGain = 24.0;
const float gcr = 0.75;
const float inkLimit = 240.0;
const vec2 offC = vec2(0.0);
const vec2 offM = vec2(0.0);
const vec2 offY = vec2(0.0);
const vec2 offK = vec2(0.0);
// what the panel controls feed. Each effect goes neutral when its button is off
#define sheetScale (useEdges ? sizeAmt : 100.0)
#define sheetRot (useEdges ? rotAmt : 0.0)
#define margin (useEdges ? border : 0.0)
#define gridType patternGrid()
#define dotShape patternShape()
#define angC 15.0
#define angM 75.0
#define angY 0.0
#define angK 45.0
#define misreg (useInk ? inkAmt * 0.012000 : 0.0)
#define inkBleed (useInk ? inkAmt * 0.004500 : 0.0)
#define mottle (useInk ? inkAmt * 0.002800 : 0.0)
#define wear aged(useDamage, 0.6 + wearAmt * 0.003, vec3(0.30, 0.10, 0.20), vec3(0.40, 0.10, 0.50))
#define rub aged(useDamage, wearAmt * 0.006, vec3(0.35, 0.10, 0.30), vec3(0.60, 0.10, 0.90))
#define scuffs aged(useDamage, wearAmt * 0.007, vec3(0.15, 0.10, 0.00), vec3(0.60, 0.00, 0.90))
// "Look" adds its own amount to each slider. A button that is off removes both
float aged(bool on, float slider, vec3 a, vec3 b) {
    if (!on || !useAge) return 0.0;
    float k = ageLook == 1 ? a.x : (ageLook == 2 ? a.y : (ageLook == 3 ? a.z : (ageLook == 4 ? b.x : (ageLook == 5 ? b.y : (ageLook == 6 ? b.z : 0.0)))));
    return max(slider + k * ageAmount * 0.01, 0.0);
}
// One Pattern menu picks the dot layout and the dot shape
int patternGrid() { return !useDots ? 0 : (pattern == 2 ? 1 : pattern == 6 ? 3 : pattern == 7 ? 4 : pattern == 8 ? 5 : 0); }
int patternShape() { return pattern == 1 ? 1 : pattern == 2 ? 1 : pattern == 3 ? 9 : pattern == 4 ? 5 : pattern == 5 ? 6 : pattern == 6 ? 5 : pattern == 7 ? 1 : pattern == 8 ? 1 : pattern == 9 ? 8 : 0; }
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
const float PI = 3.14159265;

// Every screen returns a threshold whose values are evenly distributed 0..1,
// so a 30% tint really covers 30% of the paper whatever the dot shape.
float screenRound(vec2 t) {
    float r = length(t);
    if (r <= 1.0) return PI * r * r * 0.25;
    return min(sqrt(r * r - 1.0) + r * r * (PI * 0.25 - acos(1.0 / r)), 1.0);
}
float screenEuclid(vec2 p) {
    // Round in highlights, checkerboard at 50%, round holes in shadows
    float v = 0.5 - 0.25 * (cos(2.0 * PI * p.x) + cos(2.0 * PI * p.y));   // 0 at dot centre
    float m = min(v, 1.0 - v);
    float c = m * (0.5888 + m * (1.7821 + m * (-14.6665 + m * (67.5871 + m * (-138.7110 + m * 108.8354)))));
    return v < 0.5 ? c : 1.0 - c;
}
float screenChain(vec2 t, float a) {
    // Elliptical/diamond family: a = 0.5 is a diamond, lower links into chains
    float b = 1.0 - a, v = a * t.x + b * t.y;
    if (v < a) return v * v / (2.0 * a * b);
    if (v < b) return (v - 0.5 * a) / b;
    return 1.0 - (1.0 - v) * (1.0 - v) / (2.0 * a * b);
}
float normCdf(float z) {
    float s = z < 0.0 ? -1.0 : 1.0; z = abs(z);
    return 0.5 + 0.5 * s * sqrt(1.0 - exp(-0.62665 * z * z));
}
// Area a mark must reach before it covers this offset from its centre (cell area = 1)
float markArea(vec2 v) {
    vec2 a = abs(v);
    if (dotShape == 2) { v *= vec2(1.25, 0.8); return PI * dot(v, v); }
    if (dotShape == 3) { float s = a.x + a.y; return 2.0 * s * s; }
    if (dotShape == 4) { float m = max(a.x, a.y); return 4.0 * m * m; }
    if (dotShape == 10) { float m = max(-v.y, 0.5 * v.y + 0.8660254 * a.x); return 5.19615 * m * m; }
    if (dotShape == 11) { float m = max(a.x, 0.5 * a.x + 0.8660254 * a.y); return 3.4641 * m * m; }
    if (dotShape == 12) { a *= a; return 3.7081 * sqrt(dot(a, a)); }
    return PI * dot(v, v);
}
// Turns mark area into real coverage once neighbours start to overlap.
// Constants were fitted against sampled coverage for each grid and shape.
float covered(float a, int grid) {
    vec2 c = vec2(0.741, 2.645);
    if (grid == 0) {
        if (dotShape == 10) c = vec2(0.445, 2.536);
        if (dotShape == 11) c = vec2(0.719, 2.820);
        if (dotShape == 12) c = vec2(0.897, 4.0);
    } else if (grid == 1) {
        c = vec2(0.894, 1.495);
        if (dotShape == 2) c = vec2(0.750, 2.357);
        if (dotShape == 3) c = vec2(0.493, 1.094);
        if (dotShape == 4) c = vec2(0.801, 1.370);
        if (dotShape == 10) c = vec2(0.468, 2.664);
        if (dotShape == 11) c = vec2(0.990, 1.001);
        if (dotShape == 12) c = vec2(0.813, 1.172);
    } else {
        c = vec2(0.704, 1.451);
        if (dotShape == 2) c = vec2(0.701, 1.442);
        if (dotShape == 3) c = vec2(0.874, 2.163);
        if (dotShape == 4) c = vec2(0.544, 1.630);
        if (dotShape == 10) c = vec2(0.512, 2.392);
        if (dotShape == 11) c = vec2(0.688, 1.438);
        if (dotShape == 12) c = vec2(0.602, 1.534);
    }
    if (a < c.x) return a;
    float x = clamp((a - c.x) / (c.y - c.x), 0.0, 1.0);
    return c.x + (1.0 - c.x) * (1.0 - pow(1.0 - x, (c.y - c.x) / (1.0 - c.x)));
}
// Blob: neighbouring marks sum into one field, so they grow necks and merge
float blobCover(float sum, int grid) {
    float m = -log(max(sum, 0.000001)) / 9.0;
    float x;
    if (grid == 1) { x = clamp(m / 0.2628, 0.0, 1.0); x *= 0.5247 + x * (3.2764 + x * (-11.2332 + x * (15.2017 - 6.7695 * x))); }
    else if (grid == 0) { x = clamp(m / 0.3459, 0.0, 1.0); x *= 1.4912 + x * (-4.7877 + x * (17.5834 + x * (-22.7010 + 9.4303 * x))); }
    else { x = clamp(m / 0.3443, 0.0, 1.0); x *= 1.2615 + x * (-2.2261 + x * (8.8098 + x * (-11.2497 + 4.4179 * x))); }
    return clamp(x, 0.0, 1.0);
}
// Marks on a repeating lattice. p in cells, columns e1 and e2 are the lattice steps
float latticeMarks(vec2 p, int grid) {
    vec2 e2 = grid == 1 ? vec2(0.5372850, 0.9306049) : vec2(0.0, 1.0);
    float e1 = grid == 1 ? 1.0745699 : 1.0;
    vec2 g = vec2((p.x - p.y / e2.y * e2.x) / e1, p.y / e2.y), b = floor(g + 0.5);
    float best = 100.0, sum = 0.0;
    for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
        vec2 c = b + vec2(float(x), float(y));
        vec2 v = p - vec2(c.x * e1 + c.y * e2.x, c.y * e2.y);
        best = min(best, markArea(v));
        sum += exp(-9.0 * dot(v, v));
    }
    return dotShape == 9 ? blobCover(sum, grid) : covered(best, grid);
}
// Sunflower: mark n sits at radius sqrt(n), turned by the golden angle each time.
// In (turn, n) space those marks form a plain lattice, so the nearest ones are
// found directly instead of by searching.
float sunflower(vec2 p) {
    float r = length(p), n = PI * r * r;
    float turn = atan(p.y, p.x) / (2.0 * PI);
    float k = max(floor(log(max(28.1 * n, 1.0)) / (2.0 * 0.4812118)), 2.0);
    float gk = pow(1.6180340, k), s = mod(k, 2.0) < 0.5 ? 1.0 : -1.0;
    float F0 = floor(gk / 2.2360680 + 0.5), F1 = floor(gk * 1.6180340 / 2.2360680 + 0.5);
    float d0 = -s / gk, d1 = s / (gk * 1.6180340);          // leftover turn after F0, F1 marks
    float det = d0 * F1 - d1 * F0;
    vec2 g = vec2(turn * F1 - n * d1, n * d0 - turn * F0) / det;
    if (dotShape == 5) return abs(fract(g.x) - 0.5) * 2.0;  // spiral arms
    vec2 b = floor(g + 0.5);
    float best = 100.0, sum = 0.0;
    for (int y = -2; y <= 2; y++) for (int x = -2; x <= 2; x++) {
        vec2 c = b + vec2(float(x), float(y));
        float i = floor(c.x * F0 + c.y * F1 + 0.5);
        if (i < 1.0) continue;
        float ri = sqrt(i / PI), da = (turn - c.x * d0 - c.y * d1) * 2.0 * PI;
        vec2 v = vec2(r * sin(da), r * cos(da) - ri);
        best = min(best, markArea(v));
        sum += exp(-9.0 * dot(v, v));
    }
    return dotShape == 9 ? blobCover(sum, 2) : covered(best, 2);
}
float threshold(vec2 q, float ang, float id) {
    if (gridType > 0 || gridStretch != 1.0 || gridSkew != 0.0) q -= gridCentre * 0.01 * frameSize();
    float a = radians(ang), ca = cos(a), sa = sin(a);
    vec2 p = vec2(ca * q.x + sa * q.y, -sa * q.x + ca * q.y) / max(pitch * stock(1.0, 0.6), 0.25);
    p.x -= p.y * tan(radians(clamp(gridSkew, -75.0, 75.0)));
    float st = sqrt(max(gridStretch, 0.05));
    p *= vec2(1.0 / st, st);
    int grid = 0;
    bool marks = dotShape < 5 || dotShape > 8;
    if (gridType == 2 || gridType == 3) {
        // Rings of marks. Plates are staggered so colours sit beside each other
        float r = length(p) + (id < 3.5 ? id * 0.25 : 0.0), ring = floor(r);
        float turn = atan(p.y, p.x) / (2.0 * PI) + 0.5;
        float n = max(floor(2.0 * PI * (ring + 0.5) + 0.5), 1.0);
        p = vec2(turn * n, r);
        if (gridType == 3) return abs(fract(r) - 0.5) * 2.0;
    }
    if (gridType == 1 && marks) return latticeMarks(p, 1);
    if (gridType == 4 && (marks || dotShape == 5)) return sunflower(p);
    if (dotShape > 8) return latticeMarks(p - 0.5, 0);
    vec2 t = abs(fract(p) - 0.5) * 2.0;         // 0 at dot centre, 1 at cell wall
    if (dotShape == 0) return screenEuclid(p - 0.5);
    if (dotShape == 1) return screenRound(t);
    if (dotShape == 2) return screenChain(t, 0.36);
    if (dotShape == 3) return screenChain(t, 0.5);
    if (dotShape == 4) { float m = max(t.x, t.y); return m * m; }
    if (dotShape == 5) return t.y;
    if (dotShape == 6) { float m = min(t.x, t.y); return 1.0 - (1.0 - m) * (1.0 - m); }
    if (dotShape == 7) {
        // Stochastic (FM): equal specks, neighbours pushed apart
        vec2 c = floor(p * 2.5) + seedOffset() + id * 91.0;
        float n = hash12(c) - 0.25 * (hash12(c + vec2(1.0, 0.0)) + hash12(c - vec2(1.0, 0.0))
                                    + hash12(c + vec2(0.0, 1.0)) + hash12(c - vec2(0.0, 1.0)));
        return normCdf(n / 0.3227);
    }
    // 8: mezzotint, wormy grain
    vec2 m = p * 1.5 + seedOffset() + id * 47.0;
    m += (vec2(vnoise(m * 0.8 + 5.0), vnoise(m * 0.8 + 25.0)) - 0.5) * 2.2;
    float n = 0.62 * vnoise(m * vec2(0.75, 1.7)) + 0.38 * vnoise(m * vec2(2.1, 1.3) + 13.0);
    return normCdf((n - 0.5) / 0.158);
}

// ---- shared: picture, separations and plate positions ----
// Sheet position -> picture. a = 1 inside the picture box
vec4 picture(vec2 q) {
    vec2 box = max(sheetSize() * 0.5 - margin, vec2(1.0));
    float zoom = max(box.x / (frameSize().x * 0.5), box.y / (frameSize().y * 0.5)) * pictureScale * 0.01;
    vec2 uv = q / (frameSize() * max(zoom, 0.001)) + 0.5 - picturePos * 0.01;
    float inside = step(abs(q.x), box.x) * step(abs(q.y), box.y);
    inside *= step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0);
    if (!useEdges) inside = 1.0;          // full frame: slipped plates still print to the very edge
    if (fadeShape > 0) {
        // Marks shrink away towards the outline of the picture
        vec2 n = abs(q) / box;
        float w = max(fadeWidth * 0.01, 0.001);
        float d = fadeShape == 1 ? min((box.x - abs(q.x)), (box.y - abs(q.y))) / min(box.x, box.y) : 1.0 - length(n);
        if (fadeShape == 3) d = 1.0 - pow(pow(n.x, 5.0) + pow(n.y, 5.0), 0.2);
        inside *= pow(smoothstep(0.0, w, d), max(fadeCurve, 0.05));
    }
    return vec4(texture2D(adsk_results_pass2, uv).rgb, inside);
}

vec4 separate(vec4 pic) {
    vec3 cmy = 1.0 - pic.rgb;
    vec4 s;
    if (printMode == 0) {
        float k = min(cmy.r, min(cmy.g, cmy.b));
        k = gcr * pow(k, 1.6);
        s = vec4((cmy - k) / max(1.0 - k, 0.02), k);
        float sum = s.r + s.g + s.b;
        s.rgb *= min(1.0, max((inkLimit + stock(0.0, 60.0)) * 0.01 - s.a, 0.0) / max(sum, 0.001));
    } else {
        float l = dot(pic.rgb, vec3(0.2126, 0.7152, 0.0722));
        s = vec4(0.0, 0.0, 0.0, 1.0 - l);
        if (printMode == 2) s = vec4(pow(1.0 - l, 0.75), 0.0, 0.0, pow(1.0 - l, 1.5));
        // Spot from colour: colourful areas print in the spot ink, the rest in black
        if (printMode == 3) {
            float mx = max(pic.r, max(pic.g, pic.b)), mn = min(pic.r, min(pic.g, pic.b));
            float sat = smoothstep(0.15, 0.55, (mx - mn) / max(mx, 0.05)) * smoothstep(0.08, 0.35, mx);
            s = vec4(sat * (1.0 - mn), 0.0, 0.0, mix(1.0 - l, 1.0 - mx, sat));
        }
    }
    return clamp(s, 0.0, 1.0) * pic.a;
}

// Press gain peaks at the midtones (26% is the newspaper standard)
float pressGain(float tone) {
    return clamp(tone + 4.0 * (dotGain - stock(0.0, 9.0)) * 0.01 * tone * (1.0 - tone), 0.0, 1.0);
}
vec2 autoReg(float id) {
    vec2 r = hash22(vec2(id * 13.0, 4.0) + seedOffset()) - 0.5;
    return r * 2.0 * misreg * stock(1.0, 0.35);
}

// Plates: 1 cyan or spot  2 magenta  3 yellow  4 black
vec2 plateOffset(int id) {
    if (id == 1) return offC + autoReg(1.0);
    if (id == 2) return offM + autoReg(2.0);
    if (id == 3) return offY + autoReg(3.0);
    return offK + autoReg(4.0);
}
float plateTone(vec4 s, int id) { return id == 1 ? s.r : (id == 2 ? s.g : (id == 3 ? s.b : s.a)); }
bool plateUsed(int id) {
    if (printMode == 0 || id == 4) return true;
    return id == 1 && printMode >= 2;
}
// ---- shared: the stipple dot list ----
// One texel per dot, one quarter of the frame per plate.
// rg = position in its cell   b = radius in cells (0 = no dot)   a = local dot density
vec2 dotGrid() { return floor(vec2(adsk_result_w, adsk_result_h) * 0.5); }
float dotCell() {
    vec2 need = sheetSize() / (dotGrid() - 4.0);
    return max(max(pitch * stock(1.0, 0.6), 0.25), max(need.x, need.y));
}
vec2 plateCorner(int id) {
    vec2 g = dotGrid();
    return vec2(id == 2 || id == 4 ? g.x : 0.0, id >= 3 ? g.y : 0.0);
}
vec2 dotUv(vec2 cell, int id) {
    vec2 g = dotGrid();
    vec2 c = clamp(cell + floor(g * 0.5), vec2(0.0), g - 1.0);
    return (plateCorner(id) + c + 0.5) / vec2(adsk_result_w, adsk_result_h);
}
// Coverage of one plate drawn from the stipple dot list
float stipple(vec2 q, int id, float fibre) {
    float cs = dotCell();
    vec2 p = q / cs, c = floor(p);
    float best = 100.0;
    for (int y = -2; y <= 2; y++) for (int x = -2; x <= 2; x++) {
        vec2 n = vec2(float(x), float(y));
        vec4 d = texture2D(adsk_results_pass7, dotUv(c + n, id));
        if (d.b <= 0.0) continue;
        best = min(best, sqrt(markArea(p - c - n - d.rg) / PI) - d.b);
    }
    float ragged = (fibre - 0.5) * inkBleed * stock(0.35, 0.05) * cs * 0.5;
    float soft = 0.5 / unitPx() + dotEdge * 0.25 * cs;
    return 1.0 - smoothstep(-soft, soft, best * cs - ragged);
}
float lay(float tone, float th, float fibre) {
    tone = pressGain(tone);
    if (!useDots) return tone;                   // continuous tone, no screen
    float ragged = (fibre - 0.5) * inkBleed * stock(0.55, 0.08) * min(1.0, 8.0 * tone);
    float w = max(dotEdge * 0.5, 0.004);
    if (tone < 0.002) return 0.0;
    float t = tone * (1.0 + 2.0 * w) - w;        // keeps 0% and 100% clean
    return smoothstep(-w, w, t + ragged - th);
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
    vec2 uv = gl_FragCoord.xy / res;
    vec4 sh = texture2D(adsk_results_pass3, uv);
    if (sh.a < -3.0) { gl_FragColor = vec4(0.0); return; }

    vec3 worn = printWear(sh, true);
    vec2 nudge = worn.xy;

    int n = quality < 1 ? 1 : (quality > 4 ? 4 : quality);
    vec4 acc = vec4(0.0);
    for (int y = 0; y < 4; y++) {
        if (y >= n) break;
        for (int x = 0; x < 4; x++) {
            if (x >= n) break;
            vec2 sub = (vec2(float(x), float(y)) + 0.5) / float(n) - 0.5;
            vec2 q = toSheet(gl_FragCoord.xy + sub) - nudge;
            vec2 qk = q - plateOffset(4);
            vec4 ink = vec4(0.0);
            if (gridType != 5) {
                ink.a = lay(separate(picture(qk)).a, threshold(qk, angK, 4.0), sh.g);
                if (printMode != 1) {
                    vec2 qc = q - plateOffset(1);
                    ink.r = lay(separate(picture(qc)).r, threshold(qc, angC, 1.0), sh.g);
                }
                if (printMode == 0) {
                    vec2 qm = q - plateOffset(2), qy = q - plateOffset(3);
                    ink.g = lay(separate(picture(qm)).g, threshold(qm, angM, 2.0), sh.g);
                    ink.b = lay(separate(picture(qy)).b, threshold(qy, angY, 3.0), sh.g);
                }
            }
            acc += ink;
        }
    }
    acc /= float(n * n);
    if (gridType == 5) {
        // Stipple dots carry their own antialiasing, so one lookup per pixel is enough
        vec2 q = toSheet(gl_FragCoord.xy) - nudge;
        vec4 s = vec4(0.0);
        s.a = stipple(q - plateOffset(4), 4, sh.g);
        if (printMode != 1) s.r = stipple(q - plateOffset(1), 1, sh.g);
        if (printMode == 0) {
            s.g = stipple(q - plateOffset(2), 2, sh.g);
            s.b = stipple(q - plateOffset(3), 3, sh.g);
        }
        acc = max(acc, s);
    }

    gl_FragColor = acc * worn.z;
}
