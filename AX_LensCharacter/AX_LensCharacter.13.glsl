#version 120
// AX_LensCharacter pass 13 - generated for Autodesk Flame Matchbox
uniform float adsk_result_w, adsk_result_h;
uniform sampler2D adsk_results_pass2, adsk_results_pass3, adsk_results_pass6, adsk_results_pass12;
uniform sampler2D adsk_results_pass1;
float prm(float i, float lo, float hi) {
    vec2 res = vec2(adsk_result_w, adsk_result_h);
    vec4 t = texture2D(adsk_results_pass1, vec2(floor(i / 2.0) + 0.5, 0.5) / res);
    vec2 hl = (mod(i, 2.0) < 0.5) ? t.rg : t.ba;
    return lo + (hl.x + hl.y / 255.0) * (hi - lo);
}
struct Lens { float dist, yr, must, ca, vig, vfall, vsize, soft, start, spow, swirl, oval, veil, gsize, warm, streak, slen, thr; vec3 tint; vec2 c; int view, space; };
Lens getLens() {
    Lens L;
    L.dist = prm(0.0, -4.0, 4.0);
    L.yr = prm(1.0, -4.0, 4.0);
    L.must = prm(2.0, -2.0, 2.0);
    L.ca = prm(3.0, -60.0, 60.0);
    L.vig = prm(4.0, 0.0, 1.0);
    L.vfall = prm(5.0, 0.0, 10.0);
    L.vsize = prm(6.0, 0.0, 4.0);
    L.soft = prm(7.0, 0.0, 300.0);
    L.start = prm(8.0, 0.0, 1.0);
    L.spow = prm(9.0, 0.0, 8.0);
    L.swirl = prm(10.0, 0.0, 6.0);
    L.oval = prm(11.0, 0.0, 4.0);
    L.veil = prm(12.0, 0.0, 1.0);
    L.gsize = prm(13.0, 0.0, 2000.0);
    L.warm = prm(14.0, -4.0, 4.0);
    L.streak = prm(15.0, 0.0, 20.0);
    L.slen = prm(16.0, 0.0, 20.0);
    L.thr = prm(17.0, 0.0, 60.0);
    L.tint = vec3(prm(18.0, 0.0, 4.0), prm(19.0, 0.0, 4.0), prm(20.0, 0.0, 4.0));
    L.c = vec2(prm(21.0, -2.0, 3.0), prm(22.0, -2.0, 3.0));
    L.view = int(floor(prm(23.0, 0.0, 8.0) + 0.5));
    L.space = int(floor(prm(24.0, 0.0, 4.0) + 0.5));
    return L;
}
vec2 aspv() { return vec2(adsk_result_w / adsk_result_h, 1.0); }
float halfDiag() { return length(aspv() * 0.5); }
vec2 toLens(Lens L, vec2 uv) { return (uv - L.c) * aspv() / halfDiag(); }
vec2 fromLens(Lens L, vec2 q) { return q * halfDiag() / aspv() + L.c; }
float pxScale() { return adsk_result_w / 1920.0; }
float softRadius(Lens L, vec2 uv) {
    float r = length(toLens(L, uv));
    float t = clamp(max(r - L.start, 0.0) / 0.45, 0.0, 2.5);
    return 1.5 * L.soft * pxScale() * pow(t, L.spow);
}
// Video (display-referred Rec709) work is done in approximate linear light, then re-encoded.
vec3 toLin(Lens L, vec3 c) { return L.space == 0 ? pow(max(c, vec3(0.0)), vec3(2.4)) : c; }
vec3 fromLin(Lens L, vec3 c) { return L.space == 0 ? pow(max(c, vec3(0.0)), vec3(1.0 / 2.4)) : c; }

void main() {
    vec2 res = vec2(adsk_result_w, adsk_result_h);
    vec2 uv = gl_FragCoord.xy / res;
    Lens L = getLens();
    if (L.view == 1) { gl_FragColor = texture2D(adsk_results_pass2, uv); return; }
    vec3 c = toLin(L, texture2D(adsk_results_pass3, uv).rgb);
    vec3 glare = toLin(L, texture2D(adsk_results_pass12, uv).rgb);
    c = mix(c, glare, L.veil * 0.5) + glare * L.veil * 0.12;          // veiling glare
    float sgain = 0.35 * pow(max(L.streak, 0.0), 1.5);                // gentle, natural slider response
    vec3 streaks = texture2D(adsk_results_pass6, uv).rgb * sgain * L.tint;
    c += streaks;                                                    // anamorphic streaks
    c *= vec3(1.0 + 0.2 * L.warm, 1.0, 1.0 - 0.2 * L.warm) / (1.0 + 0.02 * abs(L.warm));  // coating warmth
    float r = length(toLens(L, uv));
    float rr = r * 1.25 / max(L.vsize, 0.05);
    float v = 1.0 / pow(1.0 + pow(rr, L.vfall), 2.0);
    c *= mix(1.0, v, L.vig);                                         // natural vignette (linear light)
    vec3 col = fromLin(L, c);
    if (L.view == 3) col = fromLin(L, texture2D(adsk_results_pass6, uv).rgb * max(sgain, 0.35) * L.tint);
    if (L.view == 2) {
        float t = clamp(softRadius(L, uv) / max(1.5 * L.soft * pxScale(), 1e-3), 0.0, 1.0);
        col = mix(col * 0.3, vec3(1.0, 0.3 + 0.7 * (1.0 - t), 0.0), t * 0.8);
    }
    gl_FragColor = vec4(col, 1.0);
}
