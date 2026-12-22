#version 120
// =============================================================================
//  AX_Fingerprint  -  Matchbox for Autodesk Flame
//
//  Procedurally generates random fingerprint alphas at the resolution of the
//  Front input. Every print is built from scratch:
//    * outline      : fingertip-shaped superellipse with noisy, feathered edge
//    * ridge flow   : arch / tented arch / loop / whorl / double loop fields
//                     (cores and deltas emerge from the field construction)
//    * minutiae     : spiral-phase points -> real ridge endings & bifurcations
//    * detail       : pores, ridge breaks, flexion creases, smudges
//    * impression   : pressure variation, partial prints, per-print opacity
//
//  The matte is sent to the Matchbox matte output (MatteProvider) and, by
//  default, to RGB as well.
// =============================================================================

uniform sampler2D front;
uniform float adsk_result_w;
uniform float adsk_result_h;

// --- Generate ---------------------------------------------------------------
uniform float seed;
uniform int   pattern;      // 0 random, 1 arch, 2 tented arch, 3 loop L, 4 loop R, 5 whorl, 6 double loop
uniform int   count;
uniform float scatter;
uniform int   outputMode;   // 0 matte, 1 front, 2 front * matte

// --- Transform --------------------------------------------------------------
uniform vec2  center;       // normalised 0-1
uniform float size;         // print height as a fraction of frame height
uniform float rotation;     // degrees
uniform float variation;    // per-print randomness of size / rotation / opacity

// --- Ridges -----------------------------------------------------------------
uniform float ridgeCount;   // ridges across the height of a print
uniform float ridgeWidth;   // fraction of the ridge period that is inked
uniform float distortion;
uniform float detail;       // minutiae, breaks, pores, creases
uniform bool  invertRidges;

// --- Impression -------------------------------------------------------------
uniform float pressureVar;
uniform float edge;         // outline feather + irregularity
uniform float partial;
uniform float smudge;
uniform float opacity;

// --- Derived (fixed or driven by the macro controls above) ------------------
#define printAspect 0.72
#define softness    0.05
#define invertMatte false
#define freqVar     (distortion * 0.83)
#define sizeVar     (variation * 0.6)
#define rotVar      (180.0 * variation * variation)
#define opacityVar  min(variation * 1.2, 1.0)
#define minutiae    (detail)
#define breaks      (detail * 0.4)
#define pores       (detail * 0.8)
#define creases     (detail * 0.6)
#define edgeFeather (edge * 0.4)
#define edgeNoise   (edge)
#define grain       (pressureVar * 0.2)

#define MAX_PRINTS   64
#define MAX_MINUTIAE 48
#define PI  3.14159265
#define TAU 6.28318531

// -----------------------------------------------------------------------------
//  Hashing / noise (sin-free hashes for stability across GPUs)
// -----------------------------------------------------------------------------
float hash12(vec2 p)
{
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

vec2 hash22(vec2 p)
{
    vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.xx + p3.yz) * p3.zy);
}

// per-print random number: id = print index, k = parameter slot
float rnd(float id, float k)
{
    return hash12(vec2(seed * 13.731 + id * 91.17 + 3.1, k * 7.913 + id * 1.37 + 11.0));
}

float vnoise(vec2 p)
{
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    float a = hash12(i);
    float b = hash12(i + vec2(1.0, 0.0));
    float c = hash12(i + vec2(0.0, 1.0));
    float d = hash12(i + vec2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p)
{
    float s = 0.0;
    float a = 0.5;
    for (int i = 0; i < 4; i++) {
        s += a * vnoise(p);
        p = p * 2.03 + vec2(17.1, 9.7);
        a *= 0.5;
    }
    return s / 0.9375;
}

float smin(float a, float b, float k)
{
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

// -----------------------------------------------------------------------------
//  Ridge-flow helpers
//  A gently arched curve passes through the core. Distance to the whole curve
//  gives arch-like flow; distance to one half of it gives a loop opening to
//  that side. Combining with smin(inner, outer + D) produces the delta(s).
// -----------------------------------------------------------------------------
float curveDist(vec2 p, vec2 c, float h, float k, float tilt)
{
    float dx = p.x - c.x;
    float e  = exp(-k * dx * dx);
    float yc = c.y - h * (1.0 - e) + tilt * dx;
    float sl = -h * 2.0 * k * dx * e + tilt;
    return abs(p.y - yc) * inversesqrt(1.0 + sl * sl);
}

float halfCurveDist(vec2 p, vec2 c, float h, float k, float tilt, float side)
{
    if (side * (p.x - c.x) >= 0.0)
        return curveDist(p, c, h, k, tilt);
    return length(p - c);
}

// -----------------------------------------------------------------------------
//  One fingerprint.
//  u   : print-local coordinates, y in [-1, 1], x in [-aspect, aspect]
//  id  : print index
//  pix : size of one output pixel in u units (for analytic anti-aliasing)
// -----------------------------------------------------------------------------
float fingerprint(vec2 u, float id, float pix)
{
    float pa = max(printAspect, 0.05);

    // ---------- outline ----------
    vec2  m  = vec2(u.x / pa, u.y);
    float ex = (m.y < 0.0) ? 3.0 : 2.1;               // flatter toward the crease
    float dm = pow(pow(abs(m.x), ex) + pow(abs(m.y), ex), 1.0 / ex);
    vec2  eo = vec2(rnd(id, 10.0), rnd(id, 11.0)) * 97.0;
    float th = atan(m.y, m.x);
    dm += (fbm(vec2(cos(th), sin(th)) * 1.8 + eo) - 0.5) * edgeNoise * 0.5;
    dm += (vnoise(u * 7.0 + eo) - 0.5) * edgeNoise * 0.12;
    float mask = 1.0 - smoothstep(1.0 - edgeFeather - pix, 1.0 + pix, dm);

    // ---------- partial print (random cut) ----------
    if (partial > 0.0) {
        float ca  = rnd(id, 13.0) * TAU;
        vec2  cd  = vec2(cos(ca), sin(ca));
        float off = mix(1.3, -0.3, partial * rnd(id, 12.0));
        float ce  = dot(m, cd) + (vnoise(u * 3.0 + eo.yx) - 0.5) * 0.35;
        mask *= 1.0 - smoothstep(off - 0.15, off + 0.05, ce);
    }

    if (mask <= 0.001) return 0.0;

    // ---------- organic warp ----------
    vec2 wo = vec2(rnd(id, 14.0), rnd(id, 15.0)) * 89.0;
    vec2 w  = u + distortion * 0.12 *
              (vec2(fbm(u * 1.4 + wo), fbm(u * 1.4 + wo + vec2(31.7, 17.3))) - 0.5) * 2.0;

    // ---------- pattern type ----------
    int pt = pattern;
    if (pt == 0) {                                     // natural-ish distribution
        float r = rnd(id, 16.0);
        if      (r < 0.04) pt = 1;
        else if (r < 0.08) pt = 2;
        else if (r < 0.39) pt = 3;
        else if (r < 0.70) pt = 4;
        else if (r < 0.95) pt = 5;
        else               pt = 6;
    }

    float F    = max(ridgeCount, 1.0) * 0.5;           // ridges per unit
    vec2  core = vec2((rnd(id, 17.0) - 0.5) * 0.3 * pa, 0.08 + (rnd(id, 18.0) - 0.5) * 0.3);
    float h    = 0.25 + 0.25 * rnd(id, 19.0);
    float k    = 1.5 + 1.5 * rnd(id, 20.0);
    float tilt = (rnd(id, 21.0) - 0.5) * 0.2;
    float D    = (6.0 + 6.0 * rnd(id, 22.0)) / F;      // loop size, in ridges
    float f;
    float spiral = 0.0;

    if (pt == 1) {
        // plain arch: flatter toward the bottom
        float hh = h * (0.45 + 0.55 * smoothstep(-1.0, core.y + 0.3, w.y));
        float dx = w.x - core.x;
        float e  = exp(-k * dx * dx);
        float yc = core.y - hh * (1.0 - e) + tilt * dx;
        float sl = -hh * 2.0 * k * dx * e + tilt;
        f = (w.y - yc) * inversesqrt(1.0 + sl * sl);
    }
    else if (pt == 2) {
        // tented arch: sharp central thrust
        float hh = h * 1.1 * (0.3 + 0.7 * smoothstep(-1.0, core.y + 0.2, w.y));
        float dx = w.x - core.x;
        float ad = sqrt(dx * dx + 0.012);
        float kk = 1.2 * k;
        float e  = exp(-kk * ad);
        float yc = core.y - hh * (1.0 - e) + tilt * dx;
        float sl = -hh * kk * e * dx / ad + tilt;
        f = (w.y - yc) * inversesqrt(1.0 + sl * sl);
    }
    else if (pt == 3 || pt == 4) {
        // loop opening left (3) or right (4)
        float side = (pt == 3) ? -1.0 : 1.0;
        float L = curveDist(w, core, h, k, tilt);
        float I = halfCurveDist(w, core, h, k, tilt, side);
        f = smin(I, L + D, D * 0.35);
    }
    else if (pt == 5) {
        // whorl: concentric / spiral centre, two deltas
        vec2  dc = w - core;
        float I  = length(dc * vec2(0.85, 1.0));
        float L  = curveDist(w, core, h * 0.8, k, tilt);
        float Dw = D * 1.2;
        f = smin(I, L + Dw, Dw * 0.35);
        float sr = rnd(id, 27.0);
        float sdir = (sr < 0.33) ? 0.0 : ((sr < 0.66) ? 1.0 : -1.0);
        spiral = sdir * atan(dc.y, dc.x);
    }
    else {
        // double loop: two interlocking loops opening in opposite directions
        float ox = 0.05 + 0.05 * rnd(id, 28.0);
        float oy = (1.5 + rnd(id, 29.0)) / F;
        vec2  c1 = core + vec2(-ox,  oy);
        vec2  c2 = core + vec2( ox, -oy);
        float I1 = halfCurveDist(w, c1, h * 0.7, k, tilt, -1.0);
        float I2 = halfCurveDist(w, c2, h * 0.7, k, tilt,  1.0);
        float L  = curveDist(w, core, h, k, tilt);
        float Dd = D * 1.3;
        f = smin(min(I1, I2), L + Dd, Dd * 0.35);
    }

    // ---------- phase ----------
    float fv = 1.0 + (vnoise(w * 1.7 + wo.yx) - 0.5) * 0.3 * freqVar;
    float phase = TAU * F * fv * f + spiral;

    // minutiae: each +/-1 spiral-phase point creates a ridge ending/bifurcation
    int nm = int(minutiae * float(MAX_MINUTIAE) + 0.5);
    for (int j = 0; j < MAX_MINUTIAE; j++) {
        if (j >= nm) break;
        float fj = float(j);
        vec2  mp = (vec2(rnd(id, 100.0 + fj), rnd(id, 200.0 + fj)) * 2.0 - 1.0) * vec2(pa, 1.0) * 0.85;
        float sg = (rnd(id, 300.0 + fj) < 0.5) ? -1.0 : 1.0;
        vec2  dd = w - mp + vec2(1e-5);
        phase += sg * atan(dd.y, dd.x);
    }

    float v = 0.5 + 0.5 * cos(phase);

    // ---------- pressure ----------
    vec2  po  = vec2(rnd(id, 23.0), rnd(id, 24.0)) * 71.0;
    float pn  = fbm(u * 1.6 + po);
    float ctr = 1.0 - smoothstep(0.3, 1.1, dm);
    float p01 = clamp((pn - 0.5) * 1.8 + 0.5 + 0.3 * (ctr - 0.5), 0.0, 1.0);
    float localW  = clamp(ridgeWidth * mix(1.0, 0.35 + 1.1 * p01, pressureVar), 0.02, 0.98);
    float density = mix(1.0, smoothstep(0.05, 0.6, p01), pressureVar);

    // ---------- ridges (analytically anti-aliased) ----------
    float thr = 0.5 + 0.5 * cos(PI * localW);
    float aa  = 0.5 * PI * F * pix + softness * 0.3 + 1e-4;
    float ink = smoothstep(thr - aa, thr + aa, v);
    if (invertRidges) ink = 1.0 - ink;

    // ---------- ridge breaks / dots ----------
    if (breaks > 0.0) {
        float b  = breaks * 0.75;
        float bn = vnoise(w * F * 0.7 + po.yx);
        ink *= smoothstep(b - 0.1, b, bn);
    }

    // ---------- sweat pores ----------
    if (pores > 0.0) {
        vec2  pc   = w * F * 1.5 + eo;
        vec2  ip   = floor(pc);
        vec2  jp   = 0.25 + 0.5 * hash22(ip);
        float pd   = length(fract(pc) - jp);
        float pr   = 0.13;
        float paa  = F * 1.5 * pix + 0.02;
        float pore = (1.0 - smoothstep(pr - paa, pr + paa, pd)) * step(hash12(ip + 7.7), 0.55);
        ink *= 1.0 - pores * pore;
    }

    // ---------- flexion creases ----------
    if (creases > 0.0) {
        for (int j = 0; j < 6; j++) {
            float fj = float(j);
            if (rnd(id, 400.0 + fj) > creases) continue;
            vec2  cp  = (vec2(rnd(id, 410.0 + fj), rnd(id, 420.0 + fj)) * 2.0 - 1.0) * vec2(pa, 1.0) * 0.8;
            float ca  = (rnd(id, 430.0 + fj) - 0.5) * PI * 0.9;
            vec2  t   = vec2(cos(ca), sin(ca));
            vec2  nr  = vec2(-t.y, t.x);
            vec2  dd  = w - cp;
            float al  = dot(dd, t);
            float len = 0.1 + 0.35 * rnd(id, 440.0 + fj);
            float ac  = abs(dot(dd, nr) + (vnoise(vec2(al * 5.0, fj * 13.0)) - 0.5) * 0.08
                             + (vnoise(vec2(al * 23.0, fj * 7.0)) - 0.5) * 0.015);
            float tap = 1.0 - smoothstep(len * 0.4, len, abs(al));
            float wd  = (0.1 + 0.3 * rnd(id, 450.0 + fj)) / F * tap;
            float ln  = (1.0 - smoothstep(wd - pix, wd + pix, ac)) * tap;
            ink *= 1.0 - ln;
        }
    }

    // ---------- smudge ----------
    if (smudge > 0.0) {
        float sa = rnd(id, 25.0) * PI;
        vec2  sd = vec2(cos(sa), sin(sa));
        vec2  su = vec2(dot(u, sd), dot(u, vec2(-sd.y, sd.x)));
        float sm = smoothstep(0.45, 0.8, fbm(su * vec2(1.2, 7.0) + po));
        sm = max(sm, smoothstep(0.55, 0.85, fbm(u * 1.1 + eo.yx)));
        ink = mix(ink, localW * 0.7, sm * smudge);
    }

    float op = opacity * (1.0 - opacityVar * rnd(id, 26.0));
    return clamp(ink * density * mask * op, 0.0, 1.0);
}

// -----------------------------------------------------------------------------
void main()
{
    vec2  res = vec2(adsk_result_w, adsk_result_h);
    vec2  uv  = gl_FragCoord.xy / res;
    float fa  = res.x / res.y;
    vec2  P   = vec2(uv.x * fa, uv.y);                 // frame units, height = 1
    float pa  = max(printAspect, 0.05);

    int   n    = (count < 1) ? 1 : count;
    float keep = 1.0;

    for (int i = 0; i < MAX_PRINTS; i++) {
        if (i >= n) break;
        float id = float(i);

        vec2 C = vec2(center.x * fa, center.y);
        if (n > 1)
            C += (vec2(rnd(id, 1.0), rnd(id, 2.0)) - 0.5) * scatter * vec2(fa, 1.0);

        float s = max(size * (1.0 + (rnd(id, 3.0) * 2.0 - 1.0) * sizeVar), 1e-4);
        vec2  d = P - C;
        if (length(d) > s * 0.5 * max(1.0, pa) * 1.6) continue;   // outside this print

        float ang = radians(rotation + (rnd(id, 4.0) * 2.0 - 1.0) * rotVar);
        float cs = cos(ang);
        float sn = sin(ang);
        vec2  q  = vec2(cs * d.x + sn * d.y, -sn * d.x + cs * d.y) / (0.5 * s);

        float a = fingerprint(q, id, 2.0 / (res.y * s));
        keep *= 1.0 - a;
    }

    float alpha = 1.0 - keep;
    if (grain > 0.0)
        alpha *= 1.0 - grain * hash12(gl_FragCoord.xy + fract(seed * 0.0137) * 1000.0);
    if (invertMatte) alpha = 1.0 - alpha;

    vec4 src = texture2D(front, uv);
    vec3 rgb;
    if (outputMode == 0)      rgb = vec3(alpha);
    else if (outputMode == 1) rgb = src.rgb;
    else                      rgb = src.rgb * alpha;

    gl_FragColor = vec4(rgb, alpha);
}
