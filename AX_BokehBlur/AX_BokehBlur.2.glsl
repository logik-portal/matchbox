#version 120
// AX_BokehBlur  -  pass 2 / 7  :  horizontal prefilter + light centroid (x)
// rgb = prefiltered plate, a = energy-weighted x offset to the nearest
// bright light, so later passes know where each light really sits.

uniform sampler2D adsk_results_pass1;
uniform float adsk_result_w, adsk_result_h;
uniform float blurSize;
uniform float blurAmount;
uniform int   quality;

float energy(vec3 c) { float l = dot(c, vec3(0.2126, 0.7152, 0.0722)); return l * l * l + 1e-6; }

void main() {
    vec2  res = vec2(adsk_result_w, adsk_result_h);
    vec2  uv  = gl_FragCoord.xy / res;
    float N   = 64.0 * pow(4.0, float(quality));
    float Rg  = blurSize * res.x / 1920.0 * max(blurAmount / 100.0, 0.0);
    float sig = clamp(0.9 * Rg * sqrt(3.14159 / N), 0.0, 32.0);

    vec4 center = texture2D(adsk_results_pass1, uv);
    if (sig < 0.3) { gl_FragColor = vec4(center.rgb, 0.0); return; }

    vec3 acc = vec3(0.0); float ws = 0.0; float ex = 0.0; float es = 0.0;
    for (int i = -12; i <= 12; i++) {
        float t  = float(i) / 4.0;
        float w  = exp(-0.5 * t * t);
        float tp = uv.x + t * sig / res.x;
        if (tp < 0.0 || tp > 1.0) continue;
        float dx = t * sig;
        vec3  c  = texture2D(adsk_results_pass1, uv + vec2(dx / res.x, 0.0)).rgb;
        float e  = energy(c) * w;
        acc += c * w; ws += w;
        ex  += e * dx; es += e;
    }
    gl_FragColor = vec4(acc / max(ws, 1e-6), ex / es);
}
