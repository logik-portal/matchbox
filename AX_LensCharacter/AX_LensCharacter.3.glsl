#version 120
// AX_LensCharacter pass 3 - generated for Autodesk Flame Matchbox
uniform float adsk_result_w, adsk_result_h;
uniform sampler2D adsk_results_pass2;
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
    float rad = softRadius(L, uv);
    if (rad < 0.5 || L.view == 1) { gl_FragColor = texture2D(adsk_results_pass2, uv); return; }
    vec2 q = (uv - L.c) * res;
    vec2 dr = length(q) > 1e-3 ? normalize(q) : vec2(1.0, 0.0);
    vec2 dt = vec2(-dr.y, dr.x);
    float sw = L.swirl * clamp(length(toLens(L, uv)), 0.0, 1.5);
    vec3 acc = vec3(0.0);
    for (int i = 0; i < 96; i++) {
        float fi = float(i) + 0.5;
        float rr = sqrt(fi / 96.0) * rad;
        float a = fi * 2.39996323;
        vec2 o = vec2(cos(a), sin(a)) * rr;
        float orad = dot(o, dr) / (1.0 + sw);          // swirl: cat's-eye / sagittal field curvature
        float otan = dot(o, dt) * (1.0 + 0.5 * sw);
        o = dr * orad + dt * otan;
        o.y *= 1.0 + L.oval;                           // anamorphic oval kernel
        acc += toLin(L, texture2D(adsk_results_pass2, uv + o / res).rgb);
    }
    gl_FragColor = vec4(fromLin(L, acc / 96.0), 1.0);
}
