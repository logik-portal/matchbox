#version 120
// ============================================================================
//  AX_FilmEdge  -  Matchbox for Autodesk Flame
//  Places the Front input inside a physically-scaled film gate / film strip.
//  All geometry is in real millimetres (SMPTE / ISO dimensions), so grain,
//  dust, hair and edge irregularity scale correctly between formats.
//
//  Edge burn model: colour negative has 3 dye layers (blue-sens. on top,
//  red-sens. deepest). At an exposure edge the blue record falls off first,
//  then green, then red, giving the white > yellow > orange > red > black
//  transition seen on light-struck / over-exposed frame edges.
// ============================================================================

uniform sampler2D front;
uniform float adsk_result_w;
uniform float adsk_result_h;
uniform float adsk_time;

// ---- Format page
uniform int format;
uniform int process;
uniform int orientation;
uniform int neighbours;
uniform int isoSel;
uniform float zoom;
uniform float panX;
uniform float panY;
uniform float tilt;
uniform float scroll;
uniform int fitMode;
uniform float imgScale;
uniform float imgX;
uniform float imgY;
uniform float imgAspect;
uniform vec3 bgColour;
uniform int perfFill;
uniform float exposure;
uniform int frameNum;

// ---- Edge page
uniform float edgeSoft;
uniform float edgeRough;

// ---- Print + Dirt page
uniform bool showPrint;
uniform float printBright;
uniform float dust;
uniform float hair;
uniform float scratch;
uniform float grain;
uniform float grainSize;

// ---- Light + Motion page
uniform float leakAmt;
uniform float leakPos;
uniform bool animate;
uniform float seed;
uniform int look;
uniform float gateGlow;
uniform bool cutFrame;


// ---- fixed internal values (derived from the simplified controls)
float burnAmt;
float burnWidth;
float burnSep;
float vigAmt;
float vigWidth;
float edgeSat;
float bleedAmt;
float bleedRadius;
float bleedThresh;
float halation;
vec3 rebateTint;
float rebateMottle;
float perfRim;
float edgeRim;
bool showBarcode;
float printSoft;
vec3 printTint;
float dustSize;
float grime;
bool invertDirt;
float hairThick;
float grainSat;
float leakSpread;
vec3 leakTint;
int leakEdge;
float weave;
float flicker;
vec3 mountColour;
bool showSound;
float printPhase;
float glowRadius;
float perfGlow;
vec3 glowTint;
float scanVig;
float fibre;
float rebateLift;
float bow;

uniform float edgeBurn;
uniform bool monoGrain;
uniform bool invertAlpha;
uniform float vignette;
uniform float bleed;

void setControls()
{
    float eb = max(edgeBurn, 0.0);
    burnAmt = clamp(eb, 0.0, 1.0); burnWidth = 0.28 * eb; burnSep = 1.0;
    fibre = 0.6 * edgeRough;
    vigAmt = clamp(0.35 * vignette, 0.0, 1.0); vigWidth = 1.2; edgeSat = 0.6 * vignette;
    bleedAmt = 0.6 * bleed; bleedRadius = 0.6; bleedThresh = 0.75; halation = 0.25 * bleed;
    rebateTint = vec3(1.0); rebateMottle = 0.3; perfRim = 0.35; edgeRim = 0.3;
    showBarcode = showPrint; printSoft = 0.25; printTint = vec3(1.0);
    dustSize = 1.0; grime = 0.5; invertDirt = false; hairThick = 1.0; grainSat = monoGrain ? 0.0 : 0.5;
    leakSpread = 0.5; leakTint = vec3(1.0); leakEdge = 1;
    weave = 0.5; flicker = 0.3; mountColour = vec3(0.92, 0.91, 0.87); showSound = true; printPhase = 0.0;
    bow = 0.0; rebateLift = 0.0;
    glowRadius = 0.7; perfGlow = 0.9 * gateGlow; glowTint = vec3(1.0); scanVig = 0.15;
}

// ---------------------------------------------------------------------------
// format globals (mm).  x = along the film run, y = across the film width
float fFilmW, fPitch, fApRad, fPerfType, fPerfPitch, fPerfEdge, fPerfPhase, fPerfRad;
float fKind, fVert, fGap, fSound, fPrint, fSheetLen, fLaneY, fLaneH;
vec2  fAp, fApOff, fPerf;

float gMmpp;   // mm per output pixel
float gSc;     // format scale relative to 35mm still (24mm short side)
bool  gVert;
bool  gBW;
float gFr;
float gSeed;
bool  gMirror;

// effective values (uniforms adjusted by the Look preset)
float eBurnWidth, eBurnSep, eFibre, eEdgeSoft, eScanVig, ePrintBright, eScratch, eDust, eGrime;
float eRebMottle, eZoom, eGlow, ePerfGlow, eStain, eBleed;
int   ePerfFill, eNeighbours;
vec3  eBg, eRebBase, ePrintCol, ePerfGlowCol, eGlowCol;
bool  eCut;

void setLook()
{
    eBurnWidth = burnWidth; eBurnSep = burnSep; eFibre = fibre; eEdgeSoft = edgeSoft;
    eScanVig = scanVig; ePrintBright = printBright; eScratch = scratch; eDust = dust; eGrime = grime;
    eRebMottle = rebateMottle; eBleed = bleedAmt; eZoom = zoom; eGlow = gateGlow; ePerfGlow = perfGlow; eStain = 0.0;
    ePerfFill = perfFill; eNeighbours = neighbours; eBg = bgColour; eCut = cutFrame;
    gMirror = false;
    if (process == 2)                     eRebBase = vec3(0.006, 0.005, 0.006);
    else if (process == 1 || process == 4) eRebBase = vec3(0.022);
    else                                  eRebBase = vec3(0.016, 0.012, 0.014);
    if (process == 2)                     ePrintCol = vec3(0.95, 0.88, 0.62);
    else if (process == 1 || process == 4) ePrintCol = vec3(0.82);
    else                                  ePrintCol = vec3(1.0, 0.60, 0.28);
    ePerfGlowCol = vec3(1.0, 0.72, 0.45);
    eGlowCol = vec3(1.0, 0.74, 0.44);

    if (look == 1) {            // ---- Cut Strip - Lightbox
        ePerfFill = 1; eBg = vec3(0.975, 0.975, 0.965); eCut = true; eNeighbours = 0;
        eBurnWidth *= 0.4; eFibre *= 0.5; eScanVig *= 0.3; eBleed *= 0.2;
        if (process == 0) eRebBase = vec3(0.13, 0.04, 0.055);
        else if (process == 1) eRebBase = vec3(0.10, 0.09, 0.085);
        eRebMottle *= 2.2; eStain = 1.0;
        if (process == 0 || process == 3) ePrintCol = vec3(1.0, 0.80, 0.16);
        ePrintBright *= 1.15; gMirror = true;
        ePerfGlow += 0.7; ePerfGlowCol = vec3(0.95, 0.28, 0.14);
    } else if (look == 2) {     // ---- Glowing Gate
        fApRad = max(fApRad, 0.12 * min(fAp.x, fAp.y));
        ePerfFill = 1; eBg = vec3(0.0); eNeighbours = 0;
        eGlow += 1.0; ePerfGlow += 0.9;
        eBurnSep *= 0.25; eFibre *= 0.25; eEdgeSoft += 1.2;
        eRebBase = (process == 1 || process == 4) ? vec3(0.03) : vec3(0.035, 0.027, 0.02);
        eRebMottle *= 3.0;
        eScratch = min(eScratch + 0.5, 1.0); eDust = min(eDust + 0.3, 1.0); eGrime += 1.0;
        eScanVig += 0.9; ePrintBright = 0.0; eZoom *= 1.06;
    }
}

void setFormat(int f)
{
    // defaults: 35mm still, 36x24, KS-1870 perfs
    fFilmW = 34.975; fPitch = 38.0; fAp = vec2(36.0, 24.0); fApOff = vec2(0.0); fApRad = 0.45;
    fPerfType = 1.0; fPerf = vec2(1.981, 2.794); fPerfPitch = 4.75; fPerfEdge = 2.01; fPerfPhase = 2.375; fPerfRad = 0.51;
    fKind = 0.0; fVert = 0.0; fGap = 0.0; fSound = 0.0; fPrint = 1.0; fSheetLen = 0.0; fLaneY = 0.0; fLaneH = 0.0;

    if (f == 1) {            // 35mm exposed over the sprockets (panoramic, 13 perfs)
        fPitch = 61.75; fAp = vec2(58.0, 33.5); fApRad = 0.9; fPerfPhase = 0.0;
    } else if (f == 2) {     // 35mm 4-perf Super 35 camera negative, BH-1866 perfs
        fPitch = 18.96; fAp = vec2(18.66, 24.89); fApRad = 0.25; fPerf = vec2(1.854, 2.794);
        fPerfPitch = 4.74; fPerfPhase = 2.37; fPerfRad = 0.25; fVert = 1.0; fPrint = 2.0;
    } else if (f == 3) {     // 35mm Academy release print, KS-1870, analogue optical track
        fPitch = 19.0; fAp = vec2(16.03, 21.95); fApOff = vec2(0.0, 0.9); fApRad = 0.35;
        fVert = 1.0; fSound = 1.0; fPrint = 2.0;
    } else if (f == 4) {     // 16mm single perf (1R-3000)
        fFilmW = 15.95; fPitch = 7.62; fAp = vec2(7.49, 10.26); fApRad = 0.15;
        fPerfType = 2.0; fPerf = vec2(1.27, 1.829); fPerfPitch = 7.62; fPerfEdge = 0.91; fPerfPhase = 3.81; fPerfRad = 0.25;
        fVert = 1.0; fPrint = 3.0; fLaneY = 6.65; fLaneH = 0.8;
    } else if (f == 5) {     // Super 16
        fFilmW = 15.95; fPitch = 7.62; fAp = vec2(7.41, 12.52); fApOff = vec2(0.0, 1.0); fApRad = 0.15;
        fPerfType = 2.0; fPerf = vec2(1.27, 1.829); fPerfPitch = 7.62; fPerfEdge = 0.91; fPerfPhase = 3.81; fPerfRad = 0.25;
        fVert = 1.0; fPrint = 3.0; fLaneY = 7.6; fLaneH = 0.42;
    } else if (f == 6) {     // Super 8 (8mm type S): perf beside frame centre, rounded gate
        fFilmW = 7.976; fPitch = 4.234; fAp = vec2(4.22, 5.69); fApOff = vec2(0.0, 0.33); fApRad = 0.38;
        fPerfType = 2.0; fPerf = vec2(1.143, 0.914); fPerfPitch = 4.234; fPerfEdge = 0.51; fPerfPhase = 0.0; fPerfRad = 0.12;
        fVert = 1.0; fPrint = 3.0; fLaneY = 3.6; fLaneH = 0.32;
    } else if (f >= 7 && f <= 9) {   // 120 roll film, unperforated, irregular frame spacing
        fFilmW = 61.5; fPerfType = 0.0; fApRad = 0.7; fPrint = 4.0;
        if (f == 7) { fAp = vec2(41.5, 56.0); fPitch = 45.0; fGap = 2.0; }
        if (f == 8) { fAp = vec2(56.0, 56.0); fPitch = 61.5; fGap = 3.0; }
        if (f == 9) { fAp = vec2(69.5, 56.0); fPitch = 75.0; fGap = 3.0; }
    } else if (f == 10) {    // 4x5 sheet film in a holder
        fFilmW = 101.6; fSheetLen = 127.0; fPitch = 100000.0; fAp = vec2(120.0, 95.0); fApOff = vec2(1.2, 0.0);
        fApRad = 1.5; fPerfType = 0.0; fKind = 1.0; fPrint = 0.0;
    } else if (f == 11) {    // 35mm slide in a 50x50 mount
        fFilmW = 50.0; fPitch = 100000.0; fAp = vec2(34.2, 22.9); fApRad = 1.0; fPerfType = 0.0;
        fKind = 2.0; fPrint = 0.0;
    }
}

// ---------------------------------------------------------------------------
// noise
float hash11(float p) { p = fract(p * 0.1031); p *= p + 33.33; p *= p + p; return fract(p); }
float hash12(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
vec2  hash22(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973)); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.xx + p3.yz) * p3.zy); }

float vnoise(vec2 p)
{
    vec2 i = floor(p); vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    float a = hash12(i);
    float b = hash12(i + vec2(1.0, 0.0));
    float c = hash12(i + vec2(0.0, 1.0));
    float d = hash12(i + vec2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}
float fbm(vec2 p)
{
    float s = 0.0; float a = 0.5;
    for (int i = 0; i < 5; i++) { s += a * vnoise(p); p = p * 2.03 + vec2(17.1, 9.2); a *= 0.5; }
    return s / 0.96875;
}
float fbm3(vec2 p)
{
    float s = 0.0; float a = 0.5;
    for (int i = 0; i < 3; i++) { s += a * vnoise(p); p = p * 2.07 + vec2(5.3, 13.7); a *= 0.5; }
    return s / 0.875;
}

float luma(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }

float sdRoundBox(vec2 p, vec2 b, float r)
{
    r = min(r, min(b.x, b.y));
    vec2 q = abs(p) - b + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}
float sdSeg(vec2 p, vec2 a, vec2 b)
{
    vec2 pa = p - a; vec2 ba = b - a;
    float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-8), 0.0, 1.0);
    return length(pa - ba * h);
}

// ---------------------------------------------------------------------------
// 5x7 dot-matrix font (edge print on modern stock is LED-exposed dot matrix)
vec2 glyph(float c)
{
    if (c < 1.5) return vec2(476789.0, 26158.0);
    if (c < 2.5) return vec2(143492.0, 4238.0);
    if (c < 3.5) return vec2(476194.0, 4383.0);
    if (c < 4.5) return vec2(1017986.0, 1582.0);
    if (c < 5.5) return vec2(72018.0, 31810.0);
    if (c < 6.5) return vec2(1033153.0, 1582.0);
    if (c < 7.5) return vec2(205342.0, 17966.0);
    if (c < 8.5) return vec2(1016900.0, 8456.0);
    if (c < 9.5) return vec2(476718.0, 17966.0);
    if (c < 10.5) return vec2(476719.0, 1100.0);
    if (c < 11.5) return vec2(476735.0, 17969.0);
    if (c < 12.5) return vec2(1001022.0, 17982.0);
    if (c < 13.5) return vec2(476688.0, 16942.0);
    if (c < 14.5) return vec2(936497.0, 18012.0);
    if (c < 15.5) return vec2(1032734.0, 16927.0);
    if (c < 16.5) return vec2(1032734.0, 16912.0);
    if (c < 17.5) return vec2(476695.0, 17967.0);
    if (c < 18.5) return vec2(575039.0, 17969.0);
    if (c < 19.5) return vec2(462980.0, 4238.0);
    if (c < 20.5) return vec2(231490.0, 2636.0);
    if (c < 21.5) return vec2(576152.0, 21073.0);
    if (c < 22.5) return vec2(541200.0, 16927.0);
    if (c < 23.5) return vec2(585397.0, 17969.0);
    if (c < 24.5) return vec2(575285.0, 20017.0);
    if (c < 25.5) return vec2(476721.0, 17966.0);
    if (c < 26.5) return vec2(1001022.0, 16912.0);
    if (c < 27.5) return vec2(476721.0, 22093.0);
    if (c < 28.5) return vec2(1001022.0, 21073.0);
    if (c < 29.5) return vec2(508430.0, 1086.0);
    if (c < 30.5) return vec2(1020036.0, 4228.0);
    if (c < 31.5) return vec2(575025.0, 17966.0);
    if (c < 32.5) return vec2(575025.0, 17732.0);
    if (c < 33.5) return vec2(575029.0, 22186.0);
    if (c < 34.5) return vec2(574788.0, 10801.0);
    if (c < 35.5) return vec2(574788.0, 4228.0);
    if (c < 36.5) return vec2(1016900.0, 8735.0);
    if (c < 37.5) return vec2(549790.0, 29456.0);
    if (c < 38.5) return vec2(4255.0, 4224.0);
    if (c < 39.5) return vec2(31.0, 0.0);
    if (c < 40.5) return vec2(0.0, 396.0);
    return vec2(0.0);
}
float strLen(int sid)
{
    if (sid == 0) return 11.0;
    if (sid == 1) return 1.0;
    if (sid == 2) return 1.0;
    if (sid == 3) return 2.0;
    if (sid == 4) return 1.0;
    if (sid == 5) return 9.0;
    if (sid == 6) return 3.0;
    return 0.0;
}
float strChar(int sid, float ci)
{
    if (ci < 0.0) return -1.0;
    if (sid == 0) {
        if (ci < 0.5) return 29.0;
        if (ci < 1.5) return 11.0;
        if (ci < 2.5) return 16.0;
        if (ci < 3.5) return 15.0;
        if (ci < 4.5) return 30.0;
        if (ci < 5.5) return 35.0;
        if (ci < 6.5) return 0.0;
        if (ci < 7.5) return 16.0;
        if (ci < 8.5) return 19.0;
        if (ci < 9.5) return 22.0;
        if (ci < 10.5) return 23.0;
        return -1.0;
    }
    if (sid == 1) {
        if (ci < 0.5) return 37.0;
        return -1.0;
    }
    if (sid == 2) {
        if (ci < 0.5) return 11.0;
        return -1.0;
    }
    if (sid == 3) {
        if (ci < 0.5) return 16.0;
        if (ci < 1.5) return 24.0;
        return -1.0;
    }
    if (sid == 4) {
        if (ci < 0.5) return 38.0;
        return -1.0;
    }
    if (sid == 5) {
        if (ci < 0.5) return 26.0;
        if (ci < 1.5) return 28.0;
        if (ci < 2.5) return 25.0;
        if (ci < 3.5) return 13.0;
        if (ci < 4.5) return 15.0;
        if (ci < 5.5) return 29.0;
        if (ci < 6.5) return 29.0;
        if (ci < 7.5) return 15.0;
        if (ci < 8.5) return 14.0;
        return -1.0;
    }
    if (sid == 6) {
        if (ci < 0.5) return 14.0;
        if (ci < 1.5) return 15.0;
        if (ci < 2.5) return 13.0;
        return -1.0;
    }
    return -1.0;
}

float pow2i(float n)
{
    if (n < 0.5) return 1.0;  if (n < 1.5) return 2.0;  if (n < 2.5) return 4.0;
    if (n < 3.5) return 8.0;  if (n < 4.5) return 16.0;  return 32.0;
}
float pow32i(float n)
{
    if (n < 0.5) return 1.0; if (n < 1.5) return 32.0; if (n < 2.5) return 1024.0; return 32768.0;
}
float pow10i(float n)
{
    if (n < 0.5) return 1.0; if (n < 1.5) return 10.0; if (n < 2.5) return 100.0;
    if (n < 3.5) return 1000.0; if (n < 4.5) return 10000.0; return 100000.0;
}
float glyphBit(float code, float col, float row)
{
    vec2 g = glyph(code);
    float rv;
    if (row < 3.5) rv = mod(floor(g.x / pow32i(3.0 - row)), 32.0);
    else           rv = mod(floor(g.y / pow32i(6.0 - row)), 32.0);
    return mod(floor(rv / pow2i(4.0 - col)), 2.0);
}
float numDigits(float n)
{
    if (n < 10.0) return 1.0; if (n < 100.0) return 2.0; if (n < 1000.0) return 3.0;
    if (n < 10000.0) return 4.0; if (n < 100000.0) return 5.0; return 6.0;
}
float codeAt(int sid, float ci, float num, float nd)
{
    if (sid < 0) {
        if (ci < 0.0 || ci >= nd) return -1.0;
        return mod(floor(num / pow10i(nd - 1.0 - ci)), 10.0) + 1.0;
    }
    return strChar(sid, ci);
}
// uv.x: mm along from string start, uv.y: mm from lane centre (text "up" = +y)
float textMask(vec2 uv, float h, int sid, float num, float soft, float rad)
{
    float px = h / 7.0;
    float nd = (sid < 0) ? numDigits(num) : strLen(sid);
    vec2 g = vec2(uv.x / px, (h * 0.5 - uv.y) / px);
    if (g.x < -1.5 || g.y < -1.5 || g.y > 8.5 || g.x > nd * 6.0 + 1.5) return 0.0;
    vec2 gc = floor(g);
    float s = soft + 0.7 * gMmpp / px;
    float a = 0.0;
    for (int dy = -1; dy <= 1; dy++) {
        for (int dx = -1; dx <= 1; dx++) {
            vec2 cell = gc + vec2(float(dx), float(dy));
            if (cell.y < 0.0 || cell.y > 6.0 || cell.x < 0.0) continue;
            float ci = floor(cell.x / 6.0);
            float col = cell.x - ci * 6.0;
            if (col > 4.5) continue;
            float code = codeAt(sid, ci, num, nd);
            if (code < 0.5) continue;
            if (glyphBit(code, col, cell.y) < 0.5) continue;
            float dd = length(g - cell - 0.5);
            a = max(a, 1.0 - smoothstep(rad - s, rad + s, dd));
        }
    }
    return a;
}
float strW(int sid, float num, float h)  // width in mm
{
    float nd = (sid < 0) ? numDigits(num) : strLen(sid);
    return nd * 6.0 * h / 7.0;
}

// ---------------------------------------------------------------------------
// image access
vec2 imgUV(vec2 lq, float mirror)
{
    vec2 ls  = gVert ? vec2(lq.y, -lq.x) : lq;
    vec2 apS = gVert ? fAp.yx : fAp;
    vec2 uv = ls / apS;
    float aAp = apS.x / apS.y;
    float aIm = (imgAspect > 0.001) ? imgAspect : adsk_result_w / adsk_result_h;
    if (fitMode == 0) { if (aIm > aAp) uv.x *= aAp / aIm; else uv.y *= aIm / aAp; }
    else if (fitMode == 1) { if (aIm > aAp) uv.y *= aIm / aAp; else uv.x *= aAp / aIm; }
    uv = uv / max(imgScale, 0.001) - vec2(imgX, imgY) * 0.5;
    if (mirror > 0.5) uv.x = -uv.x;
    return uv + 0.5;
}
vec3 fetch(vec2 uv, float lod)
{
    vec3 c = texture2D(front, uv, lod).rgb;
    if (fitMode == 1 && (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0)) c = vec3(0.0);
    return c;
}
vec3 blurFetch(vec2 uv, float lod)
{
    vec3 s = fetch(uv, lod) * 0.2;
    float r = exp2(lod) / max(adsk_result_w, adsk_result_h) * 1.5;
    for (int i = 0; i < 8; i++) {
        float a = float(i) * 0.785398 + 0.39;
        s += fetch(uv + vec2(cos(a), sin(a)) * r, lod) * 0.1;
    }
    return s;
}

// aperture distance (negative inside)
float apSDF(vec2 l)
{
    float d = sdRoundBox(l, fAp * 0.5, fApRad);
    vec2 n = l / (fAp * 0.5);
    float bx = (1.0 - clamp(n.y * n.y, 0.0, 1.0)) * smoothstep(0.4, 1.0, abs(n.x));
    float by = (1.0 - clamp(n.x * n.x, 0.0, 1.0)) * smoothstep(0.4, 1.0, abs(n.y));
    return d - bow * 0.22 * gSc * (bx + by);
}

// ---------------------------------------------------------------------------
// edge print.  returns x = print mask, y = barcode/track mask
float isoValue()
{
    if (isoSel == 0) return 50.0;  if (isoSel == 1) return 100.0; if (isoSel == 2) return 160.0;
    if (isoSel == 3) return 200.0; if (isoSel == 4) return 400.0; if (isoSel == 5) return 800.0;
    if (isoSel == 6) return 1600.0; return 3200.0;
}
float bars(float u, float v, float h, float cellW, float salt, float clock)
{
    float ci = floor(u / cellW);
    float fu = u / cellW - ci;
    float on = (clock > 0.5) ? mod(ci, 2.0) : step(0.5, hash11(ci * 3.17 + salt));
    float s = 0.7 * gMmpp / cellW + 0.08;
    float bx = smoothstep(0.0, s, fu) * smoothstep(0.0, s, 1.0 - fu);
    float sv = 0.7 * gMmpp / h + 0.05;
    float vy = (v / h) + 0.5;
    float by = smoothstep(0.0, sv, vy) * smoothstep(0.0, sv, 1.0 - vy);
    return on * bx * by;
}
float edgePrint(vec2 q)
{
    float soft = printSoft;
    float R = 0.62;
    float a = 0.0;
    float iso = isoValue();
    float hw = fFilmW * 0.5;
    float ph = (printPhase + hash11(gSeed * 0.71 + 3.0) * 0.0) ;

    if (fPrint < 1.5) {                      // ---- 135 still film
        float seg = 38.0;
        float x = q.x + seg * 0.5 + ph * seg;
        float n = floor(x / seg);
        float u = x - n * seg;
        if (gMirror) u = seg - u;   // seen through the base: whole lane mirrored
        float fnum = max(float(frameNum) + n, 0.0);
        float h = 1.25;
        // lane A (+y): stock name, speed, frame number
        float vA = q.y - (hw - 1.0);
        if (abs(vA) < 1.2) {
            float s0 = 3.0;
            a = max(a, textMask(vec2(u - s0, vA), h, 0, 0.0, soft, R));
            float s1 = s0 + strW(0, 0.0, h) + h * 0.9;
            a = max(a, textMask(vec2(u - s1, vA), h, -1, iso, soft, R));
            a = max(a, textMask(vec2(u - 29.5, vA), h, -1, fnum, soft, R));
        }
        // lane B (-y): arrow + frame number / number A, DX barcode
        float vB = q.y + (hw - 1.0);
        if (abs(vB) < 1.2) {
            float m = floor(u / 19.0);
            float uh = u - m * 19.0;
            float t0 = 1.0;
            a = max(a, textMask(vec2(uh - t0, vB), h, 1, 0.0, soft, R));
            float t1 = t0 + h * 1.15;
            a = max(a, textMask(vec2(uh - t1, vB), h, -1, fnum, soft, R));
            if (m > 0.5) a = max(a, textMask(vec2(uh - t1 - strW(-1, fnum, h), vB), h, 2, 0.0, soft, R));
            if (showBarcode && uh > 7.0 && uh < 17.35) {
                float uu = uh - 7.0;
                a = max(a, bars(uu, vB - 0.36, 0.5, 0.46, 11.0 + iso, 1.0));
                a = max(a, bars(uu, vB + 0.36, 0.5, 0.46, 7.0 + iso, 0.0));
            }
        }
    } else if (fPrint < 2.5) {               // ---- 35mm motion picture: key numbers + barcode
        float seg = fPitch * 4.0;
        float x = q.x + ph * seg;
        float n = floor(x / seg);
        float u = x - n * seg;
        if (gMirror) u = seg - u;   // seen through the base: whole lane mirrored
        float h = 1.0;
        float vA = q.y + (hw - 1.0);
        if (abs(vA) < 1.0) {
            float key = 4512.0 + n;
            a = max(a, textMask(vec2(u - 2.0, vA), h, 3, 0.0, soft, R));
            float s1 = 2.0 + strW(3, 0.0, h) + h * 0.8;
            a = max(a, textMask(vec2(u - s1, vA), h, -1, 24.0, soft, R));
            float s2 = s1 + strW(-1, 24.0, h) + h * 0.8;
            a = max(a, textMask(vec2(u - s2, vA), h, -1, 731000.0 + mod(key, 1000.0), soft, R));
            float s3 = s2 + strW(-1, 731000.0, h);
            a = max(a, textMask(vec2(u - s3, vA), h, 4, 0.0, soft, R));
            a = max(a, textMask(vec2(u - s3 - strW(4, 0.0, h), vA), h, -1, 10.0 + mod(n * 4.0, 16.0), soft, R));
            if (showBarcode && u > 48.0 && u < 70.0) a = max(a, bars(u - 48.0, vA, 0.9, 0.17, 3.0 + n, 0.0));
        }
        float vB = q.y - (hw - 1.0);
        if (abs(vB) < 1.0) {
            a = max(a, textMask(vec2(u - 30.0, vB), 0.9, 0, 0.0, soft, R));
        }
    } else if (fPrint < 3.5) {               // ---- 16mm / Super 16 / Super 8: single lane
        float seg = fPitch * 2.0;
        float x = q.x + ph * seg;
        float n = floor(x / seg);
        float u = x - n * seg;
        if (gMirror) u = seg - u;   // seen through the base: whole lane mirrored
        float h = fLaneH;
        float v = q.y - fLaneY;
        if (abs(v) < h) {
            if (mod(n, 2.0) < 0.5) a = max(a, textMask(vec2(u - seg * 0.08, v), h, 0, 0.0, soft, R));
            else a = max(a, textMask(vec2(u - seg * 0.2, v), h, -1, 20000.0 + float(frameNum) * 10.0 + n, soft, R));
        }
    } else {                                 // ---- 120 roll film
        float seg = 64.0;
        float x = q.x + ph * seg;
        float n = floor(x / seg);
        float u = x - n * seg;
        if (gMirror) u = seg - u;   // seen through the base: whole lane mirrored
        float h = 1.35;
        float fnum = max(float(frameNum) + n, 0.0);
        float vA = q.y - (hw - 1.35);
        if (abs(vA) < 1.3) {
            a = max(a, textMask(vec2(u - 6.0, vA), h, 0, 0.0, soft, R));
            a = max(a, textMask(vec2(u - 6.0 - strW(0, 0.0, h) - h, vA), h, -1, iso, soft, R));
        }
        float vB = q.y + (hw - 1.35);
        if (abs(vB) < 1.3) {
            a = max(a, textMask(vec2(u - 10.0, vB), h, 1, 0.0, soft, R));
            a = max(a, textMask(vec2(u - 10.0 - h * 1.15, vB), h, -1, fnum, soft, R));
            a = max(a, textMask(vec2(u - 42.0, vB), h, 1, 0.0, soft, R));
            a = max(a, textMask(vec2(u - 42.0 - h * 1.15, vB), h, -1, fnum, soft, R));
            a = max(a, textMask(vec2(u - 42.0 - h * 1.15 - strW(-1, fnum, h), vB), h, 2, 0.0, soft, R));
        }
    }
    return a;
}

// variable-area stereo optical soundtrack (positive print)
float soundTrack(vec2 q)
{
    float y0 = -12.45; float y1 = -10.32;
    if (q.y < y0 - 0.2 || q.y > y1 + 0.2) return -1.0;
    float aa = gMmpp;
    float inBand = smoothstep(y0 - aa, y0 + aa, q.y) * (1.0 - smoothstep(y1 - aa, y1 + aa, q.y));
    float c1 = -11.92; float c2 = -10.85;
    float t = q.x + gFr * fPitch;
    float env1 = fbm3(vec2(t * 0.35, 3.0 + gSeed));
    float env2 = fbm3(vec2(t * 0.35, 9.0 + gSeed));
    float w1s = 0.5 + 0.5 * sin(t * 47.0 + 9.0 * fbm3(vec2(t * 1.5, 1.0))) * (0.55 + 0.45 * sin(t * 13.0));
    float w2s = 0.5 + 0.5 * sin(t * 39.0 + 9.0 * fbm3(vec2(t * 1.5, 7.0))) * (0.55 + 0.45 * sin(t * 11.0 + 2.0));
    float a1 = 0.04 + 0.44 * env1 * (0.35 + 0.65 * w1s);
    float a2 = 0.04 + 0.44 * env2 * (0.35 + 0.65 * w2s);
    float w1 = 1.0 - smoothstep(a1 - aa, a1 + aa, abs(q.y - c1));
    float w2 = 1.0 - smoothstep(a2 - aa, a2 + aa, abs(q.y - c2));
    return max(w1, w2) * inBand;
}

// ---------------------------------------------------------------------------
// dirt (film anchored)
float dustLayer(vec2 q, float cell, float density, float rMin, float rMax, float salt)
{
    vec2 c = floor(q / cell);
    vec2 f = q / cell - c;
    if (hash12(c * 1.37 + salt + 4.1) > density) return 0.0;
    vec2 ctr = 0.25 + 0.5 * hash22(c + salt);
    float r = mix(rMin, rMax, pow(hash12(c + salt + 9.3), 3.0)) * dustSize / cell;
    r = min(r, 0.24);
    vec2 dv = f - ctr;
    float len = length(dv);
    vec2 dir = dv / max(len, 1e-5);
    float rr = r * (0.7 + 0.6 * vnoise(dir * 1.8 + c * 3.1 + salt));
    // elongated specks / fibre fragments
    float el = hash12(c + salt + 17.0);
    if (el > 0.8) {
        float ang = el * 40.0;
        vec2 ax = vec2(cos(ang), sin(ang));
        len = length(vec2(dot(dv, ax) * 0.35, dot(dv, vec2(-ax.y, ax.x))));
    }
    float soft = (0.8 * gMmpp / cell) + r * (0.1 + 0.6 * hash12(c + salt + 2.2));
    return (1.0 - smoothstep(rr - soft, rr + soft, len)) * (0.55 + 0.45 * hash12(c + salt + 5.5));
}
vec2 hairPt(vec2 c0, vec2 dir, vec2 nrm, float L, float curv, float wig, float fi, float t)
{
    float tt = t - 0.5;
    return c0 + dir * L * tt + nrm * L * (curv * tt * tt + wig * sin(t * 9.0 + fi * 3.0) * 0.5 + 0.015 * sin(t * 31.0 + fi));
}
float hairs(vec2 q, float salt)
{
    float a = 0.0;
    int n = int(floor(hair * 6.0 + 0.5));
    vec2 area = (fKind < 0.5) ? vec2(fAp.x * 1.15, fFilmW * 0.95) : fAp * 1.05;
    for (int i = 0; i < 6; i++) {
        if (i >= n) break;
        float fi = float(i);
        vec2 r1 = hash22(vec2(fi, salt) + 1.3);
        vec2 r2 = hash22(vec2(fi, salt) + 7.9);
        vec2 r3 = hash22(vec2(fi, salt) + 13.1);
        vec2 c0 = (r1 - 0.5) * area + fApOff;
        float L = mix(0.08, 0.38, r2.x) * min(fAp.x, fAp.y);
        if (length(q - c0) > L * 0.75 + 0.5) continue;
        float ang = r2.y * 6.2832;
        vec2 dir = vec2(cos(ang), sin(ang));
        vec2 nrm = vec2(-dir.y, dir.x);
        float curv = (r3.y - 0.5) * 0.9;
        float wig = 0.02 + 0.06 * hash11(fi * 7.7 + salt);
        float th = mix(0.008, 0.04, r3.x) * hairThick;
        float dmin = 1e5;
        vec2 prev = hairPt(c0, dir, nrm, L, curv, wig, fi, 0.0);
        for (int j = 1; j <= 16; j++) {
            vec2 pt = hairPt(c0, dir, nrm, L, curv, wig, fi, float(j) / 16.0);
            dmin = min(dmin, sdSeg(q, prev, pt));
            prev = pt;
        }
        float blur = th * (0.2 + 1.8 * hash11(fi * 3.3 + salt)) + gMmpp * 0.8;
        float hw = max(th * 0.5, gMmpp * 0.35);
        float cov = (1.0 - smoothstep(hw - blur * 0.5, hw + blur, dmin)) * min(1.0, th * 1.5 / gMmpp + 0.3);
        a = max(a, cov * (0.6 + 0.4 * hash11(fi + salt * 2.0)));
    }
    return a;
}
float scratches(vec2 q, float salt)
{
    float a = 0.0;
    int n = int(floor(eScratch * 5.0 + 0.5));
    for (int i = 0; i < 5; i++) {
        if (i >= n) break;
        float fi = float(i);
        float y0 = (hash11(fi * 5.1 + salt) - 0.5) * fFilmW * 0.85;
        float yy = y0 + sin(q.x * 0.035 / gSc + fi) * 0.06 * gSc;
        if (animate) yy += (hash11(gFr * 1.3 + fi) - 0.5) * 0.015 * gSc;
        float th = mix(0.005, 0.018, hash11(fi * 2.7 + salt));
        float on = smoothstep(0.38, 0.6, vnoise(vec2(q.x * 0.05 / gSc, fi * 10.0 + salt)));
        float hw = max(th * 0.5, gMmpp * 0.35);
        float cov = 1.0 - smoothstep(hw - gMmpp * 0.4, hw + gMmpp * 0.8, abs(q.y - yy));
        a = max(a, on * cov * min(1.0, th * 2.0 / gMmpp + 0.25) * (0.5 + 0.3 * hash11(fi + 9.0)));
    }
    return a;
}

// ---------------------------------------------------------------------------
void main()
{
    vec2 res = vec2(adsk_result_w, adsk_result_h);
    setControls();
    setFormat(format);
    setLook();
    gVert = (orientation == 2) || (orientation == 0 && fVert > 0.5);
    gBW = (process == 1 || process == 4);
    float T = animate ? adsk_time : 0.0;
    gFr = floor(T + 0.5);
    gSeed = seed * 13.37 + 1.0;
    float dirtSeed = gSeed + (animate ? gFr * 7.13 : 0.0);
    gSc = clamp(min(fAp.x, fAp.y) / 24.0, 0.18, 4.0);

    // ---- view: fit the frame + its rebate into the output
    vec2 box;
    if (fKind < 0.5)      box = vec2(fAp.x + max(4.0 * gSc, 0.1 * fAp.x), fFilmW * 1.06);
    else if (fKind < 1.5) box = vec2(fSheetLen, fFilmW) * 1.06;
    else                  box = vec2(54.0);
    float cutHalf = fPitch * 0.5 + 0.4 * max(fPerfPitch, 2.0);
    if (eCut && fKind < 0.5) box.x = max(box.x, cutHalf * 2.0 + 2.5 * gSc);
    vec2 boxS = gVert ? box.yx : box;
    gMmpp = max(boxS.x / res.x, boxS.y / res.y) / max(eZoom, 0.01);
    float aa = gMmpp * 0.75;

    vec2 p = (gl_FragCoord.xy - 0.5 * res) * gMmpp;
    p -= vec2(panX, panY) * boxS * 0.5;
    float ta = radians(tilt);
    p = mat2(cos(ta), sin(ta), -sin(ta), cos(ta)) * p;
    if (animate) p += (vec2(hash11(gFr * 1.7 + 3.1), hash11(gFr * 2.3 + 7.7)) - 0.5) * weave * 0.03 * gSc;
    vec2 pScreen = p;
    vec2 q = gVert ? vec2(-p.y, p.x) : p;
    if (fKind < 0.5) q.x += scroll * fPitch;

    // ---- which frame are we in?
    float k = 0.0;
    vec2 lq = q - fApOff;
    float sdf = 1e5;
    if (fKind < 0.5) {
        float k0 = floor(q.x / fPitch + 0.5);
        for (int j = -1; j <= 1; j++) {
            float kk = k0 + float(j);
            float cx = kk * fPitch + (hash11(kk * 7.31 + gSeed) - 0.5) * fGap;
            vec2 l = q - vec2(cx, 0.0) - fApOff;
            float s = apSDF(l);
            if (s < sdf) { sdf = s; k = kk; lq = l; }
        }
    } else {
        sdf = apSDF(lq);
    }
    // gate irregularity: same physical gate for every frame -> keyed on local coords
    vec2 fq = lq / gSc;
    float roughK = (fKind > 1.5) ? 0.05 : 1.0;
    float rough = (fbm(fq * 1.4 + 11.0 + gSeed) - 0.5) * 0.32 * gSc + (fbm(fq * 9.0 + 3.0 + gSeed) - 0.5) * 0.09 * gSc;
    sdf += rough * edgeRough * roughK;

    // ---- gate weave of the image relative to the perfs (motion formats)
    vec2 lqi = lq;
    if (animate && fVert > 0.5) lqi += (vec2(hash11(gFr * 3.7 + 1.1), hash11(gFr * 5.3 + 2.2)) - 0.5) * weave * 0.02 * gSc;

    bool exposed = !(eNeighbours == 0 && abs(k) > 0.5) && fKind < 2.5;
    float mirror = (eNeighbours == 2 && mod(abs(k), 2.0) > 0.5) ? 1.0 : 0.0;
    vec2 uv = imgUV(lqi, mirror);
    vec3 img = exposed ? fetch(uv, 0.0) : vec3(0.0);
    float expo = exp2(exposure);
    if (animate) expo *= 1.0 + flicker * 0.08 * (hash11(gFr * 3.9 + 0.5) - 0.5);
    img *= expo;

    // highlight at the nearest point inside the gate (for edge break-through)
    vec2 lc = clamp(lqi, -fAp * 0.5 + 0.3 * gSc, fAp * 0.5 - 0.3 * gSc);
    vec3 eb = exposed ? blurFetch(imgUV(lc, mirror), 5.5) * expo : vec3(0.0);
    float hlE = smoothstep(bleedThresh, bleedThresh + 0.35, luma(eb));

    // beyond the gate (where highlights bleed out) use the soft edge colour, not clamped texels
    if (sdf > 0.0) img = mix(img, eb, smoothstep(0.0, 0.25 * gSc, sdf));

    vec3 hb = exposed ? blurFetch(uv, 3.5) * expo : vec3(0.0);
    if (gBW) { img = vec3(luma(img)); hb = vec3(luma(hb)); }

    // ---- edge burn: per dye-layer falloff with fibrous light-struck edge
    float d = -sdf;
    // curly, fibre-like breakup: domain-warped noise, low + fine octave
    vec2 wv2 = vec2(fbm3(fq * 2.2 + 5.0 + gSeed), fbm3(fq * 2.2 + 41.0 + gSeed));
    float fib = (fbm3(fq * 5.0 + wv2 * 3.0 + gSeed) - 0.5) + 0.18 * (vnoise(fq * 20.0 + wv2 * 6.0) - 0.5);
    float bleedN = 0.35 + 1.3 * fbm3(fq * 1.6 + wv2 + 21.0 + gSeed);
    d += eBleed * hlE * bleedRadius * gSc * bleedN;

    vec3 m;
    if (fKind > 1.5) {
        m = vec3(smoothstep(-aa, aa, d));
    } else {
        float w = eBurnWidth * gSc;
        float sep = gBW ? 0.0 : eBurnSep;
        float soft = eEdgeSoft * 0.08 * gSc + aa;
        vec3 off = vec3(0.0, 0.5, 1.0) * w * sep;
        vec3 softC = vec3(soft) + w * sep * vec3(0.22, 0.34, 0.5);
        vec3 fc = vec3(fib * eFibre * (w * 0.9 + 0.05 * gSc));   // shared so layer order is preserved
        vec3 x = vec3(d) - off + fc;
        m = smoothstep(-softC, softC, x);
        m = mix(vec3(m.r), m, burnAmt);
    }
    if (!exposed && fKind < 1.5) m = vec3(0.0);   // unexposed frame = plain base

    // ---- grade the image toward the gate: vignette, saturation, halation
    float e = exp(-max(d, 0.0) / max(vigWidth * gSc, 0.001));
    float hl = smoothstep(0.6, 1.2, luma(img));
    img *= 1.0 - vigAmt * e * (1.0 - 0.7 * hl);
    float L0 = luma(img);
    img = max(mix(vec3(L0), img, 1.0 + edgeSat * e * (gBW ? 0.0 : 1.0)), 0.0);
    vec3 halCol = gBW ? vec3(1.0) : vec3(1.0, 0.32, 0.1);
    img += halation * max(luma(hb) - 0.65, 0.0) * halCol * 1.4;

    // ---- rebate (unexposed base), positive domain
    vec3 reb = eRebBase * rebateTint + rebateLift * 0.12 * rebateTint;
    reb *= 1.0 + eRebMottle * (fbm(q * 0.35 + gSeed) - 0.5) * 1.4;
    if (eStain > 0.0 && fPerfType > 0.5) {
        // reddish density stains bleeding from the perforation rows
        float band = 1.0 - smoothstep(0.0, 2.2 * gSc, abs(abs(q.y) - (fFilmW * 0.5 - fPerfEdge - fPerf.y * 0.5)) - fPerf.y * 0.5);
        float st = smoothstep(0.58, 0.72, fbm(vec2(q.x * 0.22, q.y * 0.6) + gSeed * 3.0));
        reb = mix(reb, vec3(0.48, 0.07, 0.07), st * band * 0.7 * eStain);
    }
    reb = max(reb, 0.0);

    vec3 pos = mix(reb, img, m);

    // highlights spilling over the gate edge into the rebate
    float halo = eBleed * hlE * exp(min(d, 0.0) / (bleedRadius * gSc * 0.7 + 0.001)) * (1.0 - m.r);
    vec3 haloCol = gBW ? vec3(0.7) : vec3(1.0, 0.4, 0.13);
    pos += halo * (0.45 + 0.9 * fbm3(fq * 2.5 + wv2 * 2.0 + 9.0)) * haloCol * 0.45;

    // gate glow: light from the image blooming out into the rebate
    if (eGlow > 0.0 && fKind < 1.5) {
        float gr = max(glowRadius, 0.02) * gSc;
        float gd = max(-d, 0.0);
        vec3 src = exposed ? max(eb, vec3(0.0)) : vec3(0.0);
        if (!exposed) {   // unexposed neighbours: the glow still comes from the exposed frame 0
            vec2 l0 = q - vec2((hash11(gSeed) - 0.5) * fGap, 0.0) - fApOff;
            gd = max(apSDF(l0) + rough * edgeRough * roughK, 0.0);
            vec2 lc0 = clamp(l0, -fAp * 0.5 + 0.3 * gSc, fAp * 0.5 - 0.3 * gSc);
            src = max(blurFetch(imgUV(lc0, 0.0), 5.5) * expo, vec3(0.0));
        }
        float gw = exp(-gd / gr) * 0.75 + exp(-gd / (gr * 3.5)) * 0.25;
        vec3 gc = gBW ? vec3(1.0) : eGlowCol * glowTint;
        pos += eGlow * gw * luma(src) * gc * (1.0 - 0.6 * m.r) * (0.75 + 0.5 * fbm3(fq * 1.5 + 4.0));
    }

    // ---- soundtrack (Academy print)
    if (fSound > 0.5 && showSound) {
        float st = soundTrack(q);
        if (st >= 0.0) pos = mix(pos, vec3(0.62, 0.80, 0.86), st * (1.0 - m.r));
    }

    // ---- edge print (latent factory exposure: adds light in the positive)
    if (showPrint && fPrint > 0.5 && fKind < 0.5) {
        float pm = edgePrint(q);
        gMirror = false;
        vec3 pc = ePrintCol * printTint * ePrintBright;
        pos += pc * pm * (1.0 - clamp(pos, 0.0, 1.0));
    }

    // ---- light leak: per-layer saturation gives red > orange > yellow > white
    if (leakAmt > 0.0) {
        float ext = (fKind < 0.5) ? fPitch : fAp.x;
        float x0 = leakPos * ext * 0.5;
        float sp = max(leakSpread, 0.02);
        float aw = sp * fAp.x * 0.35;
        float wn = fbm3(q / (gSc * 6.0) + 31.0 + gSeed);
        float along = exp(-pow((q.x - x0 + (wn - 0.5) * aw * 1.4) / aw, 2.0));
        float hw = (fKind < 0.5) ? fFilmW * 0.5 : fAp.y * 0.5 + 3.0;
        float dTop = hw - q.y;
        float dBot = hw + q.y;
        float de = (leakEdge == 1) ? dTop : ((leakEdge == 2) ? dBot : min(dTop, dBot));
        float across = (leakEdge == 3) ? 1.0 : exp(-max(de, 0.0) / (sp * hw * 0.9));
        float Lk = leakAmt * along * across * (0.5 + 1.0 * fbm3(q / (gSc * 3.0) + 7.0 + gSeed)) * 3.0;
        vec3 lcol = 1.0 - exp(-Lk * vec3(2.4, 0.95, 0.32) * leakTint);
        if (gBW) lcol = vec3(1.0 - exp(-Lk * 0.9));
        pos += lcol * (1.0 - clamp(pos, 0.0, 1.0));
    }

    // ---- grain (physical size, so small formats look grainier)
    if (grain > 0.0) {
        float cell = max(0.011 * grainSize, gMmpp * 0.85);
        vec2 gq = q / cell + (animate ? hash22(vec2(gFr, 1.0)) * 500.0 : vec2(0.0)) + gSeed;
        vec3 g = vec3(vnoise(gq), vnoise(gq + vec2(37.2, 11.1)), vnoise(gq + vec2(-19.7, 53.3)));
        g += 0.5 * vec3(vnoise(gq * 2.13 + 3.0), vnoise(gq * 2.13 + 41.0), vnoise(gq * 2.13 - 77.0));
        g = (g - 0.75) * 1.6;
        float gs = gBW ? 0.0 : grainSat;
        g = mix(vec3(dot(g, vec3(0.3333))), g, gs);
        float Lp = clamp(luma(pos), 0.0, 1.0);
        float gm = 0.3 + 2.4 * Lp * (1.0 - Lp);
        pos += grain * 0.16 * g * gm * sqrt(clamp(0.011 * grainSize / cell, 0.0, 1.0)) * m;   // image area only
    }

    // ---- process: scanned/inverted positive, or the raw negative on a lightbox
    vec3 filmC = pos;
    if (process == 3) filmC = vec3(0.86, 0.50, 0.28) * exp(-2.3 * max(pos, 0.0)) + vec3(0.01, 0.006, 0.004);
    if (process == 4) filmC = vec3(0.80, 0.81, 0.83) * exp(-2.8 * max(pos, 0.0)) + vec3(0.01);

    // ---- film material, perforations, sheet notches, slide mount
    vec3 bg = eBg;
    float filmA = 1.0;
    float holeA = 0.0;
    float perfD = 1e5;
    float es = 1e5;
    vec3 col;
    float edgeMatte = 0.0;   // film material that is not image

    if (fKind < 0.5) {
        float side = (q.y > 0.0) ? 1.0 : -1.0;
        es = abs(q.y) - fFilmW * 0.5 + (vnoise(vec2(q.x * 0.6, side * 5.0 + gSeed)) - 0.5) * 0.02 * gSc;
        filmA = 1.0 - smoothstep(-aa, aa, es);
        if (eCut) {
            float xl = -cutHalf + (hash11(gSeed + 1.7) - 0.5) * 0.8 + q.y * (hash11(gSeed + 2.9) - 0.5) * 0.03
                       + (vnoise(vec2(q.y * 3.0, 1.0 + gSeed)) - 0.5) * 0.04;
            float xr =  cutHalf + (hash11(gSeed + 3.3) - 0.5) * 0.8 + q.y * (hash11(gSeed + 4.1) - 0.5) * 0.03
                       + (vnoise(vec2(q.y * 3.0, 7.0 + gSeed)) - 0.5) * 0.04;
            float cd = max(xl - q.x, q.x - xr);
            es = max(es, cd);
            filmA = 1.0 - smoothstep(-aa, aa, es);
        }
        if (fPerfType > 0.5) {
            float px = mod(q.x - fPerfPhase + 0.5 * fPerfPitch, fPerfPitch) - 0.5 * fPerfPitch;
            float cy = fFilmW * 0.5 - fPerfEdge - fPerf.y * 0.5;
            float ly = (fPerfType < 1.5) ? abs(q.y) - cy : q.y + cy;
            perfD = sdRoundBox(vec2(px, ly), fPerf * 0.5, fPerfRad);
            holeA = 1.0 - smoothstep(-aa, aa, perfD);
        }
    } else if (fKind < 1.5) {
        vec2 hs = vec2(fSheetLen, fFilmW) * 0.5;
        es = sdRoundBox(q, hs, 1.2);
        // ISO notch code on the short edge (V, U, square)
        float nV = abs(q.x - hs.x) + abs(q.y - (hs.y - 4.0)) - 1.6;
        float nU = length(q - vec2(hs.x, hs.y - 8.0)) - 1.1;
        float nS = sdRoundBox(q - vec2(hs.x, hs.y - 11.5), vec2(1.0, 0.9), 0.1);
        es = max(es, -min(nV, min(nU, nS)));
        filmA = 1.0 - smoothstep(-aa, aa, es);
    }

    if (fKind < 1.5) {
        vec3 holeC = (ePerfFill == 0) ? vec3(0.0) : ((ePerfFill == 1) ? vec3(1.0) : bg);
        col = mix(bg, filmC, filmA);
        col = mix(col, holeC, holeA * filmA);
        edgeMatte = filmA * (1.0 - holeA) * (1.0 - clamp(m.r, 0.0, 1.0));
        // light refracting off the cut edges of the base (perfs + film edge)
        float rimW = 0.022 * sqrt(gSc) + aa;
        if (fPerfType > 0.5) {
            float r0 = exp(-abs(perfD) / rimW);
            float r1 = exp(-abs(perfD + rimW * 1.8) / rimW) * (1.0 - holeA);
            float rn = 0.6 + 0.8 * vnoise(q * 6.0 / gSc + gSeed);
            col += perfRim * filmA * rn * (r0 * vec3(1.0, 0.52, 0.22) * 0.8 + r1 * vec3(0.18, 0.42, 0.22) * 0.5);
        }
        // light through the perforations blooming into the base
        if (ePerfGlow > 0.0 && fPerfType > 0.5) {
            float pg = exp(-max(perfD, 0.0) / (0.16 * sqrt(gSc) + aa)) * 0.7 + exp(-max(perfD, 0.0) / (0.55 * sqrt(gSc))) * 0.3;
            col += ePerfGlow * pg * (1.0 - holeA) * filmA * luma(holeC) * ePerfGlowCol * glowTint * 0.6;
        }
        col += edgeRim * exp(-abs(es) / rimW) * vec3(1.0, 0.72, 0.45) * 0.5 * (0.6 + 0.8 * vnoise(vec2(q.x * 2.0, q.y) + gSeed));
    } else {
        // slide mount
        vec2 hsM = vec2(25.0);
        float ms = sdRoundBox(q, hsM, 2.0);
        float mountA = 1.0 - smoothstep(-aa, aa, ms);
        float openA = smoothstep(-aa, aa, -sdf);
        float dout = max(sdf, 0.0);
        vec3 mc = mountColour * (0.93 + 0.1 * fbm(q * 2.5 + gSeed));
        mc *= 1.0 + 0.06 * smoothstep(0.0, 0.25, dout) * (1.0 - smoothstep(0.8, 1.5, dout));     // raised lip
        mc *= 1.0 - 0.12 * (1.0 - smoothstep(0.0, 0.35, dout));                                    // die-cut bevel
        mc *= 1.0 - 0.08 * smoothstep(-3.0, 0.0, ms);                                              // outer edge rolloff
        // printed mount text (upright on screen)
        vec2 t = pScreen;
        float ink = 0.0;
        ink = max(ink, textMask(vec2(t.x - 16.0, t.y + 19.0), 3.2, -1, max(float(frameNum), 0.0), 0.15, 0.75));
        ink = max(ink, textMask(vec2(t.x + 21.0, t.y + 19.5), 1.8, 5, 0.0, 0.15, 0.7));
        ink = max(ink, textMask(vec2(t.x + 21.0, t.y - 20.0), 1.8, 6, 0.0, 0.15, 0.7));
        ink = max(ink, textMask(vec2(t.x + 21.0 - strW(6, 0.0, 1.8) - 1.8, t.y - 20.0), 1.8, -1, 26.0, 0.15, 0.7));
        mc = mix(mc, vec3(0.12, 0.11, 0.12), ink * 0.85);
        vec3 film = filmC * (1.0 - 0.6 * exp(-max(-sdf, 0.0) / 0.22));   // mount thickness shadow
        vec3 bgS = bg * (1.0 - 0.35 * exp(-max(ms, 0.0) / 1.2));
        col = mix(bgS, mix(mc, film, openA), mountA);
        edgeMatte = mountA * (1.0 - openA);
    }

    // ---- dust, hair and scratches
    float edgeNear = (fKind < 1.5) ? (1.0 - m.r) : 0.5;
    float dens = eDust * (1.0 + eGrime * 2.5 * edgeNear);
    float dA = 0.0;
    dA = max(dA, dustLayer(q, 0.55, dens * 0.10, 0.006, 0.035, dirtSeed + 1.0));
    dA = max(dA, dustLayer(q + 0.27, 0.37, dens * 0.12, 0.004, 0.015, dirtSeed + 2.0));
    dA = max(dA, dustLayer(q + 3.1, 2.1, dens * 0.10, 0.02, 0.09, dirtSeed + 3.0));
    dA = max(dA, hairs(q, (animate ? floor(gFr / 6.0) : 0.0) + gSeed));
    dA = max(dA, scratches(q, gSeed + 5.0));
    bool darkDirt = (process >= 2);
    if (invertDirt) darkDirt = !darkDirt;
    vec3 dirtC = darkDirt ? vec3(0.015, 0.012, 0.01) : vec3(0.93, 0.94, 0.95);
    col = mix(col, dirtC, clamp(dA, 0.0, 1.0));

    // ---- scanner illumination falloff
    vec2 sv = (gl_FragCoord.xy / res - 0.5) * 2.0;
    sv.x *= res.x / res.y * 0.6;
    col *= 1.0 - eScanVig * 0.35 * dot(sv, sv);

    float alpha = clamp(edgeMatte, 0.0, 1.0);
    if (invertAlpha) alpha = 1.0 - alpha;
    gl_FragColor = vec4(max(col, 0.0), alpha);
}
