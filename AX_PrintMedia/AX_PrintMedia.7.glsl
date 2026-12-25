#version 120
// AX_PrintMedia - pass 7: stipple dots push apart until they sit evenly
uniform sampler2D adsk_results_pass2, adsk_results_pass6;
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
const float stippleRelax = 1.0;
const float stippleFlow = 0.0;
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
float spacing(float d) { return min(1.03 / sqrt(max(d, 0.05)), 3.6); }
void main() {
    vec2 g = dotGrid(), px = floor(gl_FragCoord.xy);
    if (gridType != 5 || px.x >= g.x * 2.0 || px.y >= g.y * 2.0) { gl_FragColor = vec4(0.0); return; }
    int id = px.x < g.x ? (px.y < g.y ? 1 : 3) : (px.y < g.y ? 2 : 4);
    vec2 cell = px - plateCorner(id) - floor(g * 0.5);
    vec4 me = texture2D(adsk_results_pass6, dotUv(cell, id));
    if (me.b <= 0.0 || stippleRelax <= 0.0) { gl_FragColor = me; return; }
    float mine = spacing(me.a);
    vec2 along = vec2(1.0, 0.0);
    float flow = 0.0;
    if (stippleFlow > 0.0) {
        // Direction of equal tone, so rows can follow the shapes in the picture
        float s = dotCell() * 1.5;
        vec2 q = (cell + me.rg) * dotCell();
        float tx = plateTone(separate(picture(q + vec2(s, 0.0))), id) - plateTone(separate(picture(q - vec2(s, 0.0))), id);
        float ty = plateTone(separate(picture(q + vec2(0.0, s))), id) - plateTone(separate(picture(q - vec2(0.0, s))), id);
        float l = length(vec2(tx, ty));
        if (l > 0.0001) along = vec2(-ty, tx) / l;
        flow = stippleFlow * smoothstep(0.01, 0.06, l);
    }
    vec2 push = vec2(0.0);
    for (int y = -3; y <= 3; y++) for (int x = -3; x <= 3; x++) {
        vec2 n = vec2(float(x), float(y));
        if (x == 0 && y == 0) continue;
        vec4 ot = texture2D(adsk_results_pass6, dotUv(cell + n, id));
        if (ot.b <= 0.0) continue;
        vec2 d = me.rg - ot.rg - n;
        // closer along the row, further apart across it
        float a = dot(d, along), b = dot(d, vec2(-along.y, along.x));
        vec2 m = vec2(a * (1.0 + 0.9 * flow), b / (1.0 + 0.9 * flow));
        float want = 0.5 * (mine + spacing(ot.a)), len = length(m);
        if (len >= want || len < 0.0001) continue;
        push += d / max(length(d), 0.001) * (want - len);
    }
    vec2 p = me.rg + push * 0.42 * min(stippleRelax, 1.0);
    gl_FragColor = vec4(clamp(p, vec2(-0.45), vec2(1.45)), me.ba);
}
