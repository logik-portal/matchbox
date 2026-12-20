#version 120
uniform float adsk_result_w, adsk_result_h;
uniform sampler2D matte1;
uniform sampler2D matte2;
uniform sampler2D matte3;
uniform sampler2D matte4;
uniform float blur1;
uniform float blur2;
uniform float blur3;
uniform float blur4;

vec2 res = vec2(adsk_result_w, adsk_result_h);
vec2 clampUV(vec2 p) { return clamp(p, 0.5 / res, 1.0 - 0.5 / res); }

vec4 fetch(vec2 p) { return vec4(texture2D(matte1, p).r, texture2D(matte2, p).r, texture2D(matte3, p).r, texture2D(matte4, p).r); }

void main()
{
    vec2 st = gl_FragCoord.xy / res;
    vec2 d = vec2(1.0 / adsk_result_w, 0.0);
    vec4 r = max(vec4(blur1, blur2, blur3, blur4), vec4(0.0));
    vec4 sigma = max(r / 3.0, vec4(0.0001));
    float big = max(max(r.x, r.y), max(r.z, r.w));
    vec4 sum = fetch(st);
    vec4 total = vec4(1.0);
    for (int i = 1; i <= int(ceil(big)); i++) {
        float x = float(i);
        vec4 g = exp(-0.5 * x * x / (sigma * sigma)) * clamp(r - x + 1.0, 0.0, 1.0);
        sum += (fetch(clampUV(st + d * x)) + fetch(clampUV(st - d * x))) * g;
        total += 2.0 * g;
    }
    gl_FragColor = sum / total;
}
