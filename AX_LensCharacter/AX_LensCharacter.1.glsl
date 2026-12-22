#version 120
// AX_LensCharacter pass 1 - generated for Autodesk Flame Matchbox
uniform float adsk_result_w, adsk_result_h;
uniform int lens_preset;
uniform float preset_amount;
uniform int working_space;
uniform int view;
uniform bool use_distortion;
uniform float distortion;
uniform float y_ratio;
uniform float mustache;
uniform bool use_soft;
uniform float softness;
uniform float softness_start;
uniform float softness_power;
uniform bool use_vignette;
uniform float vignette;
uniform float vignette_size;
uniform float vignette_falloff;
uniform bool use_streaks;
uniform float streak_amount;
uniform float streak_length;
uniform float streak_threshold;
uniform bool use_glare;
uniform float veil;
uniform float glare_size;
uniform vec3 streak_tint;
uniform bool use_ca;
uniform float ca;
uniform bool use_warmth;
uniform float warmth;
uniform vec2 center;
uniform float swirl;
uniform float oval;
uniform sampler2D front;
void lensPreset(int id, out float dist, out float yr, out float must, out float ca, out float vig,
    out float vfall, out float soft, out float start, out float swirl, out float oval, out float veil,
    out float warm, out float streak, out float slen, out vec3 tint) {
    if (id == 0) { // Custom (sliders only)
        dist = 0.0000; yr = 1.0000; must = 0.0000; ca = 0.0000; vig = 0.0000; vfall = 2.0000; soft = 0.0000; start = 0.4000;
        swirl = 0.0000; oval = 0.0000; veil = 0.0000; warm = 0.0000; streak = 0.0000; slen = 1.0000; tint = vec3(0.5000, 0.6500, 1.0000);
    }
    else if (id == 1) { // Zeiss Master Prime (clinical)
        dist = 0.0200; yr = 1.0000; must = 0.0000; ca = 0.3000; vig = 0.1000; vfall = 2.0000; soft = 0.6000; start = 0.5000;
        swirl = 0.0000; oval = 0.0000; veil = 0.0000; warm = 0.0000; streak = 0.0000; slen = 1.0000; tint = vec3(0.5000, 0.6500, 1.0000);
    }
    else if (id == 2) { // Leica Summilux-C (rectilinear)
        dist = 0.0000; yr = 1.0000; must = 0.0000; ca = 0.2000; vig = 0.1500; vfall = 2.0000; soft = 0.8000; start = 0.5000;
        swirl = 0.0000; oval = 0.0000; veil = 0.0000; warm = 0.0000; streak = 0.0000; slen = 1.0000; tint = vec3(0.5000, 0.6500, 1.0000);
    }
    else if (id == 3) { // Zeiss Super Speed MkII (80s)
        dist = 0.0500; yr = 1.0000; must = 0.0000; ca = 1.0000; vig = 0.4000; vfall = 2.0000; soft = 2.5000; start = 0.3500;
        swirl = 0.0000; oval = 0.0000; veil = 0.0800; warm = -0.0500; streak = 0.0000; slen = 1.0000; tint = vec3(0.5000, 0.6500, 1.0000);
    }
    else if (id == 4) { // Cooke Speed Panchro (vintage)
        dist = 0.0600; yr = 1.0000; must = 0.0000; ca = 1.0000; vig = 0.4500; vfall = 1.6000; soft = 3.0000; start = 0.3000;
        swirl = 0.3000; oval = 0.0000; veil = 0.1500; warm = 0.2500; streak = 0.0000; slen = 1.0000; tint = vec3(0.5000, 0.6500, 1.0000);
    }
    else if (id == 5) { // Canon K35 (warm, pastel)
        dist = 0.0500; yr = 1.0000; must = 0.0000; ca = 0.8000; vig = 0.3500; vfall = 2.0000; soft = 2.0000; start = 0.3500;
        swirl = 0.0000; oval = 0.0000; veil = 0.2200; warm = 0.3500; streak = 0.1200; slen = 0.5000; tint = vec3(1.0000, 0.7500, 0.4500);
    }
    else if (id == 6) { // Helios 44-2 (swirl)
        dist = 0.0300; yr = 1.0000; must = 0.0000; ca = 1.5000; vig = 0.5000; vfall = 2.0000; soft = 8.0000; start = 0.2000;
        swirl = 1.0000; oval = 0.0000; veil = 0.1500; warm = 0.1000; streak = 0.0000; slen = 1.0000; tint = vec3(0.5000, 0.6500, 1.0000);
    }
    else if (id == 7) { // Petzval (extreme swirl)
        dist = 0.0000; yr = 1.0000; must = 0.0000; ca = 1.0000; vig = 0.6000; vfall = 1.5000; soft = 14.0000; start = 0.1500;
        swirl = 1.6000; oval = 0.0000; veil = 0.1000; warm = 0.0000; streak = 0.0000; slen = 1.0000; tint = vec3(0.5000, 0.6500, 1.0000);
    }
    else if (id == 8) { // Kowa Anamorphic (amber flare)
        dist = 0.1200; yr = 0.6000; must = 0.0000; ca = 1.5000; vig = 0.4000; vfall = 2.0000; soft = 4.0000; start = 0.3000;
        swirl = 0.0000; oval = 1.0000; veil = 0.2000; warm = 0.2000; streak = 0.6000; slen = 1.0000; tint = vec3(1.0000, 0.6000, 0.2500);
    }
    else if (id == 9) { // Panavision C-Series
        dist = 0.2500; yr = 0.7000; must = 0.0000; ca = 1.5000; vig = 0.3500; vfall = 2.0000; soft = 3.0000; start = 0.3500;
        swirl = 0.0000; oval = 1.0000; veil = 0.1000; warm = 0.0000; streak = 0.8000; slen = 1.0000; tint = vec3(0.3500, 0.5500, 1.0000);
    }
    else if (id == 10) { // LOMO Round-Front
        dist = 0.3500; yr = 0.6000; must = 0.1000; ca = 2.5000; vig = 0.4500; vfall = 2.0000; soft = 6.0000; start = 0.3300;
        swirl = 0.0000; oval = 1.0000; veil = 0.2000; warm = 0.0000; streak = 1.2000; slen = 1.3000; tint = vec3(0.2500, 0.5000, 1.0000);
    }
    else if (id == 11) { // Atlas Orion (blue streak)
        dist = 0.1800; yr = 0.7000; must = 0.0000; ca = 1.0000; vig = 0.3000; vfall = 2.0000; soft = 3.0000; start = 0.3500;
        swirl = 0.0000; oval = 1.0000; veil = 0.1500; warm = 0.0000; streak = 1.0000; slen = 1.8000; tint = vec3(0.2000, 0.4500, 1.0000);
    }
    else if (id == 12) { // Hawk V-Lite (clean anamorphic)
        dist = 0.0600; yr = 0.8000; must = 0.0000; ca = 0.5000; vig = 0.2500; vfall = 2.0000; soft = 1.5000; start = 0.4000;
        swirl = 0.0000; oval = 1.0000; veil = 0.0500; warm = 0.0000; streak = 0.3000; slen = 1.0000; tint = vec3(0.6000, 0.7000, 1.0000);
    }
    else if (id == 13) { // Cooke Anamorphic SF (saddle)
        dist = 0.1500; yr = -0.3000; must = 0.0000; ca = 1.0000; vig = 0.3500; vfall = 2.0000; soft = 3.0000; start = 0.3500;
        swirl = 0.0000; oval = 1.0000; veil = 0.1200; warm = 0.1000; streak = 0.9000; slen = 1.0000; tint = vec3(0.4500, 0.6500, 1.0000);
    }
    else { dist = 0.0; yr = 1.0; must = 0.0; ca = 0.0; vig = 0.0; vfall = 2.0; soft = 0.0; start = 0.4; swirl = 0.0; oval = 0.0; veil = 0.0; warm = 0.0; streak = 0.0; slen = 1.0; tint = vec3(0.5, 0.65, 1.0); }
}

float encodeSlot(float v, float lo, float hi, out float l) {
    float n = clamp((v - lo) / (hi - lo), 0.0, 1.0);
    float h = floor(n * 255.0) / 255.0;
    l = clamp((n - h) * 255.0, 0.0, 1.0);
    return h;
}
void main() {
    vec2 res = vec2(adsk_result_w, adsk_result_h);
    vec2 uv = gl_FragCoord.xy / res;
    vec2 fc = floor(gl_FragCoord.xy);
    if (fc.y > 0.5 || fc.x > 12.5) { gl_FragColor = texture2D(front, uv); return; }
    float dist, yr, must, pca, vig, vfall, soft, start, pswirl, poval, pveil, warm, streak, slen; vec3 tint;
    lensPreset(lens_preset, dist, yr, must, pca, vig, vfall, soft, start, pswirl, poval, pveil, warm, streak, slen, tint);
    float a = preset_amount;
    float v[26];
    v[0] = use_distortion ? dist * a + distortion : 0.0;
    v[1] = yr + y_ratio;
    v[2] = use_distortion ? must * a + mustache : 0.0;
    v[3] = use_ca ? pca * a + ca : 0.0;
    v[4] = use_vignette ? clamp(vig * a + vignette, 0.0, 1.0) : 0.0;
    v[5] = max(vfall + vignette_falloff, 0.3);
    v[6] = vignette_size;
    v[7] = use_soft ? max(soft * a + softness, 0.0) : 0.0;
    v[8] = clamp(start + softness_start, 0.0, 0.95);
    v[9] = softness_power;
    v[10] = max(pswirl * a + swirl, 0.0);
    v[11] = max(poval * a + oval, 0.0);
    v[12] = use_glare ? clamp(pveil * a + veil, 0.0, 1.0) : 0.0;
    v[13] = glare_size;
    v[14] = use_warmth ? warm * a + warmth : 0.0;
    v[15] = use_streaks ? max(streak * a + streak_amount, 0.0) : 0.0;
    v[16] = slen * streak_length;
    v[17] = streak_threshold;
    vec3 t = (abs(streak_tint.r - 1.0) + abs(streak_tint.g - 1.0) + abs(streak_tint.b - 1.0) > 0.001) ? streak_tint : tint;
    v[18] = t.r; v[19] = t.g; v[20] = t.b;
    v[21] = center.x; v[22] = center.y;
    v[23] = float(view);
    v[24] = float(working_space);
    v[25] = 0.0;
    float lo0 = -4.0, hi0 = 4.0;
    float lo1 = -4.0, hi1 = 4.0;
    float lo2 = -2.0, hi2 = 2.0;
    float lo3 = -60.0, hi3 = 60.0;
    float lo4 = 0.0, hi4 = 1.0;
    float lo5 = 0.0, hi5 = 10.0;
    float lo6 = 0.0, hi6 = 4.0;
    float lo7 = 0.0, hi7 = 300.0;
    float lo8 = 0.0, hi8 = 1.0;
    float lo9 = 0.0, hi9 = 8.0;
    float lo10 = 0.0, hi10 = 6.0;
    float lo11 = 0.0, hi11 = 4.0;
    float lo12 = 0.0, hi12 = 1.0;
    float lo13 = 0.0, hi13 = 2000.0;
    float lo14 = -4.0, hi14 = 4.0;
    float lo15 = 0.0, hi15 = 20.0;
    float lo16 = 0.0, hi16 = 20.0;
    float lo17 = 0.0, hi17 = 60.0;
    float lo18 = 0.0, hi18 = 4.0;
    float lo19 = 0.0, hi19 = 4.0;
    float lo20 = 0.0, hi20 = 4.0;
    float lo21 = -2.0, hi21 = 3.0;
    float lo22 = -2.0, hi22 = 3.0;
    float lo23 = 0.0, hi23 = 8.0;
    float lo24 = 0.0, hi24 = 4.0;
    int k = int(fc.x);
    vec4 o = vec4(0.0);
    float l0, l1;
    if (k == 0) { o.r = encodeSlot(v[0], lo0, hi0, l0); o.g = l0; o.b = encodeSlot(v[1], lo1, hi1, l1); o.a = l1; }
    if (k == 1) { o.r = encodeSlot(v[2], lo2, hi2, l0); o.g = l0; o.b = encodeSlot(v[3], lo3, hi3, l1); o.a = l1; }
    if (k == 2) { o.r = encodeSlot(v[4], lo4, hi4, l0); o.g = l0; o.b = encodeSlot(v[5], lo5, hi5, l1); o.a = l1; }
    if (k == 3) { o.r = encodeSlot(v[6], lo6, hi6, l0); o.g = l0; o.b = encodeSlot(v[7], lo7, hi7, l1); o.a = l1; }
    if (k == 4) { o.r = encodeSlot(v[8], lo8, hi8, l0); o.g = l0; o.b = encodeSlot(v[9], lo9, hi9, l1); o.a = l1; }
    if (k == 5) { o.r = encodeSlot(v[10], lo10, hi10, l0); o.g = l0; o.b = encodeSlot(v[11], lo11, hi11, l1); o.a = l1; }
    if (k == 6) { o.r = encodeSlot(v[12], lo12, hi12, l0); o.g = l0; o.b = encodeSlot(v[13], lo13, hi13, l1); o.a = l1; }
    if (k == 7) { o.r = encodeSlot(v[14], lo14, hi14, l0); o.g = l0; o.b = encodeSlot(v[15], lo15, hi15, l1); o.a = l1; }
    if (k == 8) { o.r = encodeSlot(v[16], lo16, hi16, l0); o.g = l0; o.b = encodeSlot(v[17], lo17, hi17, l1); o.a = l1; }
    if (k == 9) { o.r = encodeSlot(v[18], lo18, hi18, l0); o.g = l0; o.b = encodeSlot(v[19], lo19, hi19, l1); o.a = l1; }
    if (k == 10) { o.r = encodeSlot(v[20], lo20, hi20, l0); o.g = l0; o.b = encodeSlot(v[21], lo21, hi21, l1); o.a = l1; }
    if (k == 11) { o.r = encodeSlot(v[22], lo22, hi22, l0); o.g = l0; o.b = encodeSlot(v[23], lo23, hi23, l1); o.a = l1; }
    if (k == 12) { o.r = encodeSlot(v[24], lo24, hi24, l0); o.g = l0; }
    gl_FragColor = o;
}
