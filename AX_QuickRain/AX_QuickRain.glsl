#version 120
// AX_QuickRain - camera-accurate rain for Autodesk Flame Matchbox
// Inputs: Front (plate), Holdout (optional matte of near objects)
//
// Every streak is a real drop crossing the shutter window:
//   length  = fall speed x shutter time x perspective   (linear in shutter angle / frame rate)
//   energy  = drop flux spread along that length        (longer streak = dimmer streak)
//   width   = drop size + lens defocus + optical softness

uniform sampler2D front, holdout;
uniform float split_m;
uniform float adsk_result_w, adsk_result_h, adsk_time;

uniform int   out_mode, colorspace, seed;
uniform bool  use_holdout, use_light;
uniform float mix_amt;
uniform float rain_rate, density, drop_size, near_m, far_m, holdout_m;
uniform float fps, shutter, speed, rain_angle, roll, time_offset;
uniform float focal, sensor, fstop, focus_m;
uniform float brightness, opacity, env_pickup, highlight, shimmer, cool;
uniform float fg_drops;
uniform float far_amount, far_var, patch_size, softness;
uniform float clumping, clump_size, haze, haze_light;
uniform float light_x, light_y, light_int, light_radius;
uniform int   quality;

#define PI 3.14159265
const float DMIN   = 0.5;     // mm, smallest drop considered
const float VIS    = 0.095;   // fraction of drops that are lit enough to be seen
const float FLUXK  = 88.0;     // radiance of a lit drop relative to the plate exposure
const float SKIRT  = 0.25;   // weight of the halation skirt
const float SKIRTW = 2.8;    // skirt width relative to the core
const float PSF    = 0.95;    // optical softness, pixels (sigma) at 1080 lines

float hash(vec3 p) {
    p = fract(p * vec3(.1031, .1030, .0973));
    p += dot(p, p.yxz + 33.33);
    return fract((p.x + p.y) * p.z);
}
float noise(vec3 p) {
    vec3 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    i = mod(i, 289.0);
    float a = mix(mix(hash(i), hash(i+vec3(1,0,0)), f.x), mix(hash(i+vec3(0,1,0)), hash(i+vec3(1,1,0)), f.x), f.y);
    float b = mix(mix(hash(i+vec3(0,0,1)), hash(i+vec3(1,0,1)), f.x), mix(hash(i+vec3(0,1,1)), hash(i+vec3(1,1,1)), f.x), f.y);
    return mix(a, b, f.z);
}
// logistic stand-in for the normal CDF: one edge of a soft box
float vnoise1(float x) {                       // 1D value noise, 0..1
    float i = floor(x), f = fract(x);
    f = f * f * (3.0 - 2.0 * f);
    return mix(hash(vec3(i, 3.1, 7.7)), hash(vec3(i + 1.0, 3.1, 7.7)), f);
}
float cdf(float z) { return 1.0 / (1.0 + exp(-1.702 * clamp(z, -14.0, 14.0))); }

vec3 toLin(vec3 c)   { return colorspace == 1 ? pow(max(c, 0.0), vec3(2.4)) : c; }
vec3 fromLin(vec3 c) { return colorspace == 1 ? pow(max(c, 0.0), vec3(1.0/2.4)) : c; }
vec3 plate(vec2 uv)  { return toLin(texture2D(front, clamp(uv, 0.001, 0.999)).rgb); }
float luma(vec3 c)   { return dot(c, vec3(.2126, .7152, .0722)); }
// Gunn-Kinzer terminal velocity (Atlas fit), m/s, d in mm
float termVel(float d) { return max(9.65 - 10.3 * exp(-0.6 * d), 1.0); }

// broad, vertically drawn-out patches of denser / thinner rain
float shafts(vec2 q, float t, float depth) {
    float f = 1.0 / max(patch_size, 0.02);
    vec3 c = vec3(q.x * f, q.y * f * 0.3 + t * 0.8 + depth * 7.3, t * 0.12 + depth * 3.1 + float(seed));
    c.x += 0.6 * (noise(c * 0.7 + 11.0) - 0.5);
    float n = 0.6 * noise(c) + 0.28 * noise(c * vec3(2.6, 2.0, 2.0)) + 0.12 * noise(c * vec3(6.1, 4.0, 4.0));
    float big = noise(vec3(c.x * 0.37 + 5.0, q.y * f * 0.1 + t * 0.2, c.z * 0.5));
    float d = smoothstep(0.30, 0.70, n) * (0.35 + 1.3 * smoothstep(0.25, 0.75, big));
    return mix(1.0, min(2.4 * d * d + 0.12, 2.8), far_var);
}

void main() {
    vec2 res = vec2(adsk_result_w, adsk_result_h);
    vec2 p = gl_FragCoord.xy;
    vec2 uv = p / res;
    vec3 bg = toLin(texture2D(front, uv).rgb);
    vec3 clean = bg;
    float hold = use_holdout ? clamp(texture2D(holdout, uv).r, 0.0, 1.0) : 0.0;
    float u = res.y / 1080.0;

    // A drop is a wide-angle lens: it shows an average of the whole environment
    vec3 env = vec3(0.0);
    for (int i = 0; i < 16; i++) {
        float fi = float(i);
        vec2 s = vec2(fract(.5 + fi * .7548777), fract(.5 + fi * .5698403));
        env += plate(vec2(s.x, 0.25 + 0.75 * s.y));
    }
    env /= 16.0;
    // ...plus bright sources just behind it (lamps, windows, sky)
    vec3 glint = vec3(0.0);
    for (int i = 0; i < 12; i++) {
        float fi = float(i) + 0.5;
        float a = fi * 2.399963;
        float r = sqrt(fi / 12.0) * 0.07 * res.y;
        vec3 c = plate(uv + vec2(cos(a), sin(a)) * r / res);
        glint += c * smoothstep(0.35, 1.0, luma(c));
    }
    glint /= 12.0;

    vec3 lightTerm = vec3(0.0);
    if (use_light) {
        vec2 lp = vec2(light_x, light_y);
        float d = length((uv - lp) * vec2(res.x / res.y, 1.0)) / max(light_radius, 0.01);
        vec3 lc = max(plate(lp), vec3(0.6));
        lightTerm = lc * light_int / (1.0 + d * d);
    }

    vec3 tint = mix(vec3(1.0), vec3(0.86, 0.95, 1.12), cool);
    vec3 dropCol = (env * env_pickup + glint * highlight + vec3(0.12) * env_pickup + lightTerm) * brightness * tint;

    float fpx = res.x * focal / sensor;
    float T = shutter / 360.0 / max(fps, 1.0);                 // exposure time, s
    float time = (adsk_time + time_offset) / max(fps, 1.0) * speed;

    // rain direction + camera roll: rotate so streaks are vertical in rp
    float ang = radians(roll + rain_angle);
    float ca = cos(ang), sa = sin(ang);
    vec2 rp = mat2(ca, sa, -sa, ca) * (p - 0.5 * res) + 0.5 * res;
    vec2 sq = rp / res.y;

    // Marshall-Palmer drop size distribution
    float lam = 4.1 * pow(max(rain_rate, 0.1), -0.21);
    float nPhys = 8000.0 / lam * exp(-lam * DMIN);             // drops per m^3
    float nVol = nPhys * density * VIS;                        // ...that are lit and visible

    float zn = max(near_m, 0.1);
    float zf = max(far_m, zn * 1.5);
    int layers = quality == 0 ? 32 : (quality == 1 ? 56 : 96);
    float nl = float(layers);
    float lr = log(zf / zn);
    float sp = PSF * u;                                        // optical softness sigma, px

    float fgT = 1.0, bgT = 1.0;                  // transmission in front of / behind split
    vec3 fgA = vec3(0.0), bgA = vec3(0.0);       // premultiplied rain

    // front to back
    for (int i = 0; i < 96; i++) {
        if (i >= layers) break;
        float fi = float(i);
        float sd = float(seed) * 17.0 + fi;
        float Z = zn * exp(lr * (fi + hash(vec3(sd, 1.7, 9.2))) / nl);
        if (use_holdout && Z > holdout_m && hold >= 0.999) break;
        float vis = (use_holdout && Z > holdout_m) ? 1.0 - hold : 1.0;
        float dz = Z * lr / nl;
        float ppm = fpx / Z;                                   // pixels per metre
        float zt = log(Z / zn) / lr;                           // 0 near .. 1 far

        // thin-lens defocus, blur-circle radius in pixels
        float coc = 0.5 * (focal * focal / max(fstop, 0.7)) / max(focus_m * 1000.0 - focal, 1.0)
                    * abs(Z - focus_m) / Z * res.x / sensor;
        coc = min(coc, 0.05 * res.y);

        // layer bounds: the biggest, fastest drop sets the cell size
        float rmax  = 0.0016 * drop_size * ppm;
        float bmax  = 0.8 * sqrt(rmax * rmax + coc * coc);
        float xext  = bmax * 1.6 + 3.6 * sp * SKIRTW;
        float lam_p = nVol * dz / (ppm * ppm);                 // lit drops per px^2
        float chT   = max(2.2 * (0.5 * 6.5 * T * ppm + bmax + 3.6 * sp * SKIRTW), 10.0);
        float cw    = max(1.0 / max(lam_p * chT, 1e-7), 2.0 * xext + 1.0);

        // world-space sheets of denser rain, and screen-space patches that take over with distance
        float qx0 = rp.x + hash(vec3(sd, 4.4, 2.0)) * 977.0;
        float col = floor(qx0 / cw);
        float cm = mod(col, 289.0);

        // one size class per column so its fall speed is consistent
        float D = min(DMIN - log(max(hash(vec3(cm, sd, 11.0)), 1e-4)) / lam, 5.0);
        float V = termVel(D) * (0.95 + 0.10 * hash(vec3(cm, sd, 31.0)));
        float lenC = V * T * ppm;                              // streak length, px
        float rdC = 0.0005 * D * 1.15 * drop_size * ppm;
        float bC = 0.8 * sqrt(rdC * rdC + coc * coc);
        float ch = max(2.2 * (0.5 * lenC * 1.12 + bC * 1.6 + 3.6 * sp * SKIRTW), 10.0);

        float fall = mod(V * ppm * time, ch * 289.0);
        float qy = rp.y + fall + hash(vec3(cm, sd, 41.0)) * ch;
        float row = floor(qy / ch);
        float pc = min(lam_p * cw * ch, 1.0);

        for (int k = -1; k <= 1; k++) {
            float rw = mod(row + float(k), 289.0);
            vec3 id = vec3(cm, rw, sd);
            float yc = (row + float(k) + hash(id + 5.3)) * ch;
            float dy = qy - yc;

            float d  = D * (0.85 + 0.30 * hash(id + 7.7));
            float len = lenC * (0.60 + 0.80 * hash(id + 8.8));
            float rd = 0.0005 * d * drop_size * ppm;           // drop radius on sensor, px
            float b  = max(0.8 * sqrt(rd * rd + coc * coc), 0.03);
            float h  = 0.5 * len + b;
            if (abs(dy) > h + 4.0 * sp * SKIRTW + 0.6 * b) continue;

            float xc = col * cw + xext + hash(id + 13.1) * max(cw - 2.0 * xext, 0.0);
            float tilt = (hash(id + 19.9) - 0.5) * 0.07 + (hash(vec3(cm, sd, 61.0)) - 0.5) * 0.05;
            float dx = qx0 - xc - tilt * dy;
            if (abs(dx) > b + 4.0 * sp * SKIRTW + 0.6 * b) continue;

            // local density: sheets, distant patchiness, lens-near drops
            float wx = (xc - 0.5 * res.x) / ppm;
            vec3 np = vec3(wx / clump_size, Z / (clump_size * 1.5), time * 0.25 + float(seed));
            float n = 0.65 * noise(np) + 0.35 * noise(np * 2.7);
            float sheet = mix(1.0, smoothstep(0.25, 0.75, n) * 2.0, clumping);
            float farF = smoothstep(0.35, 0.9, zt);
            float patchF = mix(1.0, shafts(sq, time, fi * 0.37), far_var * farF);
            float nearF = 1.0 - smoothstep(0.0, 0.22, zt);
            float local = pc * sheet * patchF * mix(1.0, far_amount, smoothstep(0.10, 0.95, zt)) * mix(1.0, fg_drops, nearF);
            if (hash(id + 29.3) > local) continue;

            // cross and along profiles: box (drop + defocus) softened by the optics
            // (a defocused drop has a round, soft-edged disc, so its edges soften with its size)
            float se = sqrt(sp * sp + 0.09 * b * b);
            float S1 = (cdf((dx + b) / se) - cdf((dx - b) / se)) / (2.0 * b);
            float A1 = cdf((dy + h) / se) - cdf((dy - h) / se);
            float se2 = se * SKIRTW;                           // soft halation skirt around every streak
            float S2 = (cdf((dx + b) / se2) - cdf((dx - b) / se2)) / (2.0 * b);
            float A2 = cdf((dy + h) / se2) - cdf((dy - h) / se2);
            float SA = (1.0 - SKIRT) * S1 * A1 + SKIRT * S2 * A2;   // two round blobs, never a cross

            // energy: the drop's flux spread over the streak => 1/length
            float flux = PI * rd * rd * FLUXK;
            float a = flux * SA / (len + 2.0 * b);

            // drop-to-drop glint variation, and breakup along the streak: drops are only bright
            // while lit and wobbling, so a streak reads as a string of dashes of varying strength
            float glit = 0.22 + 1.45 * pow(hash(id + 47.0), 2.0);
            float per = (18.0 + 40.0 * hash(id + 51.0)) * u;
            float nb = vnoise1(dy / per + hash(id + 37.0) * 91.0 + 0.5 * float(k));
            float mod_ = mix(1.0, 0.12 + 1.5 * smoothstep(0.28, 0.72, nb), shimmer);

            a = (1.0 - exp(-a * opacity * glit * mod_)) * vis;
            if (Z < split_m) { fgA += fgT * a * dropCol; fgT *= 1.0 - a; }
            else             { bgA += bgT * a * dropCol; bgT *= 1.0 - a; }
        }
    }

    // unresolved rain: extinction from the same size distribution, patchy across the frame
    float dm = DMIN + 1.0 / lam;
    float ext = nPhys * density * PI * 0.25 * dm * dm * 1e-6;  // 1/m
    float path = mix(zf * 4.0, min(holdout_m, zf * 4.0), hold);
    float patchv = 0.65 * shafts(sq * 0.6, time * 0.6, 4.0) + 0.35 * shafts(sq * 1.7, time, 5.0);
    float hz = clamp((1.0 - exp(-ext * path * haze)) * patchv, 0.0, 0.9);
    vec3 hazeCol = (env * 1.0 + lightTerm * 0.35) * haze_light * tint;

    // forward scattering: the plate loses a little sharpness where rain is thick
    float rad = softness * hz * 0.03 * res.y;
    if (rad > 0.3) {
        vec3 sum = bg;
        float rot = hash(vec3(p, 1.0)) * 6.2831;
        for (int i = 0; i < 12; i++) {
            float fi = float(i) + 0.5;
            float an = fi * 2.399963 + rot;
            sum += plate(uv + vec2(cos(an), sin(an)) * sqrt(fi / 12.0) * rad / res);
        }
        bg = mix(bg, sum / 13.0, clamp(rad, 0.0, 1.0));
    }

    // BG rain (with haze) over the plate, then FG rain on top
    vec3 bgRain = bgA + bgT * hz * hazeCol;
    float bgThru = bgT * (1.0 - hz);
    vec3 comp = fgA + fgT * (bgRain + bgThru * bg);

    vec3 premult = fgA + fgT * bgRain;           // all rain
    float alpha = clamp(1.0 - fgT * bgThru, 0.0, 1.0);
    if (out_mode == 2) { premult = fgA;    alpha = 1.0 - fgT; }
    if (out_mode == 3) { premult = bgRain; alpha = 1.0 - bgThru; }

    vec3 o;
    float outA = 1.0;                            // pictures (full comp, matte view) are fully opaque
    if (out_mode == 0)      o = fromLin(mix(clean, comp, mix_amt));
    else if (out_mode == 4) o = vec3(alpha * mix_amt);
    else { o = fromLin(premult * mix_amt); outA = alpha * mix_amt; }   // rain-only passes: premultiplied, coverage in alpha

    // never hand a NaN or infinity back to the host (it shows as black)
    if (!(o.r == o.r) || !(o.g == o.g) || !(o.b == o.b) || !(outA == outA)) { o = clean; outA = 1.0; }
    gl_FragColor = vec4(clamp(o, 0.0, 1000.0), clamp(outA, 0.0, 1.0));
}
