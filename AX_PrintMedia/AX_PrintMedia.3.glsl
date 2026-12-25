#version 120
// AX_PrintMedia - pass 3: the sheet itself
// r = relief height   g = fibre texture 0..1
// b = distance inside the paper edge   a = distance inside the printed skin
uniform float adsk_result_w, adsk_result_h, adsk_result_pixelratio, adsk_time, sizeAmt, rotAmt;
uniform float foldAmt, edgeAmt, wearAmt, ageAmount;
uniform int seed, hold, treatment, binding, ageLook;
uniform bool useEdges, useMagazine, useFolds, useDamage, useAge;
// fixed settings
const vec2 sheetPos = vec2(0.0);
const float gutterDepth = 0.8;
const float gutterWidth = 75.0;
const int edgeTop = 6;
const int edgeBottom = 6;
const int edgeLeft = 6;
const int edgeRight = 6;
const float tearScale = 1.0;
const float toothPitch = 9.0;
const float nicks = 0.4;
const float foldV = 0.0;
const float crumpleScale = 230.0;
const float fibreScale = 1.4;
// what the panel controls feed. Each effect goes neutral when its button is off
#define sheetScale (useEdges ? sizeAmt : 100.0)
#define sheetRot (useEdges ? rotAmt : 0.0)
#define spine (useMagazine ? binding : 0)
#define waviness (useFolds ? foldAmt * 0.005000 : 0.0)
#define cornerWear (useEdges ? edgeAmt * 0.060000 : 0.0)
#define tearSize (useEdges ? edgeAmt * 0.340000 : 0.0)
#define tearRough (useEdges ? edgeAmt * 0.006000 : 0.0)
#define tearCore (useEdges ? edgeAmt * 0.080000 : 0.0)
#define toothDepth (useEdges ? edgeAmt * 0.040000 : 0.0)
#define cutWobble (useEdges ? edgeAmt * 0.040000 : 0.0)
#define foldH (useFolds ? foldAmt * 0.006000 : 0.0)
#define crumple (useFolds ? foldAmt * 0.002500 : 0.0)
#define curl (useFolds ? foldAmt * 0.003500 : 0.0)
#define creases aged(useDamage, wearAmt * 0.008, vec3(0.45, 0.10, 0.20), vec3(0.90, 0.10, 1.00))
#define chips aged(useDamage, wearAmt * 0.005, vec3(0.80, 0.15, 0.40), vec3(0.25, 0.10, 0.70))
#define rips aged(useDamage, wearAmt * 0.008, vec3(0.50, 0.10, 0.20), vec3(0.50, 0.00, 0.90))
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

// "Match Treatment" picks the edge each kind of page usually has
int pickEdge(int style, int side) {
    if (!useEdges) return 0;
    if (style != 6) return style;
    if (treatment > 0) return (side == 3 && spine == 0) ? 4 : 2;   // ripped from the spine, trimmed elsewhere
    return side == 1 ? 1 : (side == 3 ? 2 : 4);
}

// Distance to one side after its edge treatment. s runs along the side,
// d is the straight distance inside it. x = paper, y = printed skin.
vec2 treatEdge(int sideStyle, int side, float s, float d, vec2 q, float id) {
    int style = pickEdge(sideStyle, side);
    if (style == 0) return vec2(10000.0);
    if (d > 60.0 + tearSize * 3.0 + toothDepth) return vec2(d);
    vec2 o = seedOffset() + id * 41.7;
    float sharp = (vnoise(q * 0.9 + o) - 0.5) * 0.9;
    if (style == 1) {
        // Press folder knife: pointed teeth with slightly uneven depth
        float t = s / max(toothPitch, 0.5) + (vnoise(vec2(s * 0.02, id) + o) - 0.5) * 0.35;
        float tri = abs(fract(t) - 0.5) * 2.0;
        float dep = toothDepth * (0.75 + 0.5 * hash12(vec2(floor(t), id) + o));
        float slope = 2.0 * dep / max(toothPitch, 0.5);
        float e = (d - dep * tri + sharp * 0.6) / sqrt(1.0 + slope * slope);
        return vec2(e, e - 0.35);
    }
    if (style == 2) {
        // Guillotine: almost straight
        float e = d + (vnoise(vec2(s * 0.006, id) + o) - 0.5) * cutWobble * 0.35 + sharp * 0.35;
        return vec2(e, e - 0.25);
    }
    if (style == 3) {
        // Scissors: straight runs that change direction at every snip
        float seg = 150.0, t = s / seg, i = floor(t), f = fract(t);
        float a = hash12(vec2(i, id) + o) - 0.5, b = hash12(vec2(i + 1.0, id) + o) - 0.5;
        float e = d - (mix(a, b, f) + 0.5) * cutWobble * 2.0;
        // small overshoot nick where the blades re-enter
        float n = step(0.55, hash12(vec2(i, id + 7.0) + o));
        e -= n * cutWobble * 0.45 * max(0.0, 1.0 - min(f, 1.0 - f) * seg / 7.0) * step(f, 0.5);
        return vec2(e + sharp * 0.4, e + sharp * 0.4 - 0.25);
    }
    if (style == 5) {
        // Handled: soft, furry, with random nicks
        float e = d + (fbm(q * 0.07 + o) - 0.5) * 5.0 + sharp * 1.4;
        float n = smoothstep(0.80 - 0.25 * nicks, 0.95, vnoise(vec2(s * 0.045, id * 3.0) + o));
        e -= n * nicks * 16.0;
        return vec2(e, e - 0.7 - 1.2 * vnoise(q * 0.3 + o));
    }
    // 4: torn. A slow wander, mid-size bites, then fibre-scale roughness.
    float fr = 0.012 / max(tearScale, 0.05);
    vec2 w = q + (vec2(vnoise(q * fr * 3.0 + o), vnoise(q * fr * 3.0 + o + 9.0)) - 0.5) * 18.0 * tearScale;
    float slow = fbm(w * fr * 0.55 + o) - 0.35;
    float bite = 1.0 - abs(2.0 * vnoise(w * fr * 1.7 + o + 5.0) - 1.0);
    float rough = fbm(q * 0.13 + o) - 0.5;
    float e = d - tearSize * (0.9 * slow + 0.45 * bite * bite) - rough * tearRough * stock(9.0, 5.5);
    e += (fbm(q * 0.55 + o + 3.0) - 0.5) * tearRough * stock(3.2, 1.6);
    // The printed skin peels back further than the pulp, by a varying amount
    float r = smoothstep(0.22, 0.78, fbm(w * fr * 1.3 + o + 21.0));
    float rim = tearCore * (0.12 + 1.5 * r * r) + (fbm(q * 0.22 + o + 31.0) - 0.5) * tearCore * 0.9
              + (vnoise(q * 0.8 + o) - 0.5) * 1.6 * step(0.001, tearCore);
    return vec2(e, e - max(rim, 0.25));
}

// Rounds the corner where two treated sides meet
float corner(float a, float b, float r) {
    if (a < r && b < r) return r - length(vec2(r - a, r - b));
    return min(a, b);
}

// Short rips running in from one side. Returns the distance to the nearest slit
float ripSide(float s, float d, float id) {
    float best = 10000.0, cell = 230.0;
    vec2 o = seedOffset() + id * 19.0 + 300.0;
    float c = floor(s / cell);
    for (int i = -1; i <= 1; i++) {
        float k = c + float(i);
        vec2 r = hash22(vec2(k, id) + o);
        if (hash12(vec2(k, id + 40.0) + o) > rips * 0.55) continue;
        float len = (18.0 + 95.0 * r.x * r.x) * (0.7 + 0.3 * min(rips, 2.0));
        float path = (k + 0.2 + 0.6 * r.y) * cell + d * (r.x - 0.5) * 0.9
                   + (fbm(vec2(d * 0.05, k * 7.0) + o) - 0.5) * 16.0 + (vnoise(vec2(d * 0.5, k) + o) - 0.5) * 1.6;
        float open = 2.4 * (0.35 + r.y) * max(1.0 - d / len, 0.0);
        best = min(best, length(vec2(s - path, max(d - len, 0.0))) - open);
    }
    return best;
}
// Creases from being carried, plus turned-down corners
float handlingCreases(vec2 q, vec2 hs) {
    vec2 o = seedOffset() + 410.0;
    float h = 0.0;
    vec2 w = q + (vec2(vnoise(q * 0.02 + o), vnoise(q * 0.02 + o + 30.0)) - 0.5) * 9.0;
    for (int i = 0; i < 9; i++) {
        float fi = float(i);
        vec2 r = hash22(vec2(fi, 1.0) + o), r2 = hash22(vec2(fi, 2.0) + o);
        vec2 c = (r - 0.5) * 2.0 * hs;
        float an = r2.x * 3.1415927, len = 60.0 + 230.0 * r2.y;
        if (i < 3) {
            // corner fold: a diagonal that cuts the corner off
            vec2 sg = vec2(r.x < 0.5 ? -1.0 : 1.0, r.y < 0.5 ? -1.0 : 1.0);
            float cut = 38.0 + 75.0 * r2.y;
            c = sg * (hs - cut * 0.5);
            an = atan(sg.x, -sg.y) + (r2.x - 0.5) * 0.5;
            len = cut * 1.2;
        }
        vec2 dir = vec2(cos(an), sin(an)), v = w - c;
        float a = dot(v, dir), b = dot(v, vec2(-dir.y, dir.x));
        float end = 1.0 - smoothstep(len * 0.45, len, abs(a));
        h += (hash12(vec2(fi, 3.0) + o) < 0.5 ? -1.0 : 1.0) * end * (0.9 * exp(-abs(b) / 1.8) + 1.4 * exp(-abs(b) / 12.0));
    }
    return h;
}

// Crumple: upper envelope of random tilted facets, so creases are sharp but continuous
float facets(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    float h = -10.0;
    for (int y = -2; y <= 2; y++) for (int x = -2; x <= 2; x++) {
        vec2 g = vec2(float(x), float(y));
        vec2 rnd = hash22(i + g), tilt = hash22(i + g + 57.0) - 0.5;
        vec2 r = f - g - rnd;
        h = max(h, 0.45 * rnd.x + dot(tilt, r) * 1.1 - dot(r, r) * 0.8);
    }
    return h;
}

void main() {
    vec2 q = toSheet(gl_FragCoord.xy), hs = sheetSize() * 0.5, o = seedOffset();

    vec2 T = treatEdge(edgeTop, 1, q.x, hs.y - q.y, q, 1.0);
    vec2 B = treatEdge(edgeBottom, 2, q.x, hs.y + q.y, q, 2.0);
    vec2 L = treatEdge(edgeLeft, 3, q.y, hs.x + q.x, q, 3.0);
    vec2 R = treatEdge(edgeRight, 4, q.y, hs.x - q.x, q, 4.0);
    vec2 lr = q.x < 0.0 ? L : R, tb = q.y < 0.0 ? B : T;
    float cr = cornerWear * (0.35 + 1.1 * hash12(sign(q) + 3.0 + o));
    float paper = corner(lr.x, tb.x, cr);
    float skin = min(corner(lr.y, tb.y, cr), paper);

    // Brittle paper: flakes lost along the edge, then rips running in
    if (chips > 0.0 && paper < 90.0) {
        float loss = smoothstep(0.50, 0.80, fbm(q * 0.021 + o + 240.0)) * 26.0 + smoothstep(0.55, 0.85, vnoise(q * 0.11 + o)) * 5.0;
        loss = chips * stock(1.0, 0.6) * (loss + (fbm(q * 0.35 + o) - 0.5) * 2.0);
        loss = max(loss, 0.0);
        paper -= loss;
        skin = min(skin - loss, paper - min(loss, 1.0) * (0.4 + 2.0 * vnoise(q * 0.4 + o + 60.0)));
    }
    if (rips > 0.0) {
        float rp = 10000.0;
        if (T.x < 9000.0) rp = min(rp, ripSide(q.x, hs.y - q.y, 1.0));
        if (B.x < 9000.0) rp = min(rp, ripSide(q.x, hs.y + q.y, 2.0));
        if (L.x < 9000.0) rp = min(rp, ripSide(q.y, hs.x + q.x, 3.0));
        if (R.x < 9000.0) rp = min(rp, ripSide(q.y, hs.x - q.x, 4.0));
        paper = min(paper, rp);
        skin = min(skin, rp - 0.4 - 2.6 * smoothstep(0.35, 0.75, vnoise(q * 0.16 + o + 80.0)));
    }

    // Fibre: short strands laid mostly along the web direction, over cloudy formation
    vec2 fq = q / max(fibreScale, 0.05) + o;
    float wa = (vnoise(fq * 0.05) - 0.5) * 2.4;
    vec2 a1 = vec2(cos(wa) * fq.x + sin(wa) * fq.y, -sin(wa) * fq.x + cos(wa) * fq.y);
    float fib = vnoise(a1 * vec2(0.85, 0.13)) * 0.34 + vnoise(a1.yx * vec2(0.62, 0.11) + 40.0) * 0.26
              + vnoise(fq * 1.15) * 0.25 + vnoise(fq * 0.33 + 11.0) * 0.15;
    fib = clamp((fib - 0.5) * 1.75 + 0.5, 0.0, 1.0);

    // Relief
    float h = 0.0;
    vec2 cw = q + (vec2(fbm(q * 0.006 + o), fbm(q * 0.006 + o + 50.0)) - 0.5) * 70.0;
    if (crumple > 0.0) {
        vec2 cp = cw / max(crumpleScale, 5.0);
        h += crumple * stock(1.0, 0.13) * crumpleScale * (0.30 * facets(cp + o)
           + 0.13 * facets(vec2(0.8 * cp.x + 0.6 * cp.y, -0.6 * cp.x + 0.8 * cp.y) * 2.1 + o + 19.0)
           + 0.045 * facets(cp * 4.7 + o + 33.0));
    }
    float fy = q.y + (vnoise(vec2(q.x * 0.012, 3.0) + o) - 0.5) * 3.0;
    float fx = q.x + (vnoise(vec2(q.y * 0.012, 8.0) + o) - 0.5) * 3.0;
    h -= foldH * stock(1.0, 0.2) * (7.0 * exp(-abs(fy) / 26.0) + 1.6 * exp(-abs(fy) / 3.0));
    h += foldV * (7.0 * exp(-abs(fx) / 26.0) + 1.6 * exp(-abs(fx) / 3.0));
    if (creases > 0.0) h += creases * stock(1.0, 0.7) * handlingCreases(q, hs);
    h += curl * 16.0 * exp(-max(paper, 0.0) / 42.0) * (0.35 + 1.1 * vnoise(q * 0.0045 + o + 77.0));

    if (treatment > 0) {
        // Coated stock buckles in long soft waves, and rolls down into the binding
        h += waviness * 26.0 * (fbm(q * vec2(0.0021, 0.0011) + o + 210.0) - 0.5);
        if (spine > 0) {
            float ds = spine == 1 ? q.x + hs.x : (spine == 2 ? hs.x - q.x : abs(q.x));
            h -= gutterDepth * gutterWidth * 0.55 * exp(-max(ds, 0.0) / max(gutterWidth, 1.0));
        }
    }

    gl_FragColor = vec4(h, fib, paper, skin);
}
