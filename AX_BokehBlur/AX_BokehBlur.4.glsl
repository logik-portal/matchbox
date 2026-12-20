#version 120
// AX_BokehBlur  -  pass 4 / 7  :  light centroid, combine x through the
// vertical filter. r = x offset, g = y offset (pixels) to the light centre.

uniform sampler2D adsk_results_pass2;
uniform sampler2D adsk_results_pass3;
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
    float cy  = texture2D(adsk_results_pass3, uv).a;

    if (sig < 0.3) { gl_FragColor = vec4(0.0); return; }

    float ex = 0.0; float es = 0.0;
    for (int i = -12; i <= 12; i++) {
        float t = float(i) / 4.0;
        float w = exp(-0.5 * t * t);
        float tp = uv.y + t * sig / res.y;
        if (tp < 0.0 || tp > 1.0) continue;
        vec4  s = texture2D(adsk_results_pass2, uv + vec2(0.0, t * sig / res.y));
        float e = energy(s.rgb) * w;
        ex += e * s.a; es += e;
    }
    gl_FragColor = vec4(ex / es, cy, 0.0, 1.0);
}
