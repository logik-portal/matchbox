#version 120
// AX_PrintMedia - pass 4: scatter stipple dots, more of them where the picture is darker
uniform sampler2D adsk_results_pass2;
uniform float adsk_result_w, adsk_result_h, adsk_result_pixelratio, adsk_time, pitch, sizeAmt;
uniform float rotAmt, border, inkAmt;
uniform int seed, hold, treatment, printMode, pattern;
uniform bool useEdges, useDots, useInk;
// fixed settings
const float pictureScale = 100.0;
const vec2 sheetPos = vec2(0.0);
const vec2 picturePos = vec2(0.0);
const float dotGain = 24.0;
const float gcr = 0.75;
const float inkLimit = 240.0;
const vec2 offC = vec2(0.0);
const vec2 offM = vec2(0.0);
const vec2 offY = vec2(0.0);
const vec2 offK = vec2(0.0);
const int fadeShape = 0;
const float fadeWidth = 35.0;
const float fadeCurve = 1.0;
const float stippleMix = 0.55;
const float stippleJitter = 0.15;
// what the panel controls feed. Each effect goes neutral when its button is off
#define sheetScale (useEdges ? sizeAmt : 100.0)
#define sheetRot (useEdges ? rotAmt : 0.0)
#define margin (useEdges ? border : 0.0)
#define gridType patternGrid()
#define misreg (useInk ? inkAmt * 0.012000 : 0.0)
// One Pattern menu picks the dot layout and the dot shape
int patternGrid() { return !useDots ? 0 : (pattern == 2 ? 1 : pattern == 6 ? 3 : pattern == 7 ? 4 : pattern == 8 ? 5 : 0); }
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
// Ranks every cell so that any darkest n% of them is already spread evenly:
// a scrambled ordered matrix, three levels deep, that never repeats
float cellRank(vec2 c) {
    float r = 0.0, w = 0.25;
    for (int i = 0; i < 4; i++) {
        vec2 parent = floor(c * 0.5), bit = c - parent * 2.0;
        float h = floor(hash12(parent + float(i) * 37.0 + 11.0) * 8.0);
        // eight ways to order a 2x2 block with opposite corners first
        if (h >= 4.0) { bit.x = 1.0 - bit.x; h -= 4.0; }
        if (h >= 2.0) { bit.y = 1.0 - bit.y; h -= 2.0; }
        float diag = abs(bit.x - bit.y);
        float v = diag * 2.0 + (h >= 1.0 ? 1.0 - bit.x : bit.x);
        r += v * w;
        w *= 0.25;
        c = parent;
    }
    return r + hash12(c + 5.0) * w * 4.0;
}
void main() {
    vec2 g = dotGrid(), px = floor(gl_FragCoord.xy);
    if (gridType != 5 || px.x >= g.x * 2.0 || px.y >= g.y * 2.0) { gl_FragColor = vec4(0.0); return; }
    int id = px.x < g.x ? (px.y < g.y ? 1 : 3) : (px.y < g.y ? 2 : 4);
    vec2 cell = px - plateCorner(id) - floor(g * 0.5);
    if (!plateUsed(id)) { gl_FragColor = vec4(0.0); return; }
    vec2 o = seedOffset() + float(id) * 53.0;
    vec2 p = 0.5 + (hash22(cell + o) - 0.5) * 0.9;
    vec2 q = (cell + p) * dotCell();
    float tone = pressGain(plateTone(separate(picture(q)), id));
    // stippleMix 0: fixed positions, dots change size. 1: equal dots, spacing changes
    float dens = pow(max(tone, 0.0001), clamp(stippleMix, 0.0, 1.0));
    float rad = 0.0;
    if (tone > 0.004 && cellRank(cell + floor(o)) < dens) {
        float a = tone / dens;
        a *= 1.0 + 2.20 * pow(tone, 16.0);                      // make up for overlaps so solids close
        rad = sqrt(a / 3.14159265);
        rad *= 1.0 + stippleJitter * (hash12(cell + o + 77.0) - 0.5) * (1.0 - 0.7 * tone);
    }
    gl_FragColor = vec4(p, rad, dens);
}
