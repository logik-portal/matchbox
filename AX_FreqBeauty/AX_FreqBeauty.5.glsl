#version 120
uniform float adsk_result_w, adsk_result_h;
uniform sampler2D adsk_results_pass2;
uniform sampler2D adsk_results_pass4;
uniform float low_blur;

vec4 fetch(vec2 p)
{
    vec2 px = 0.5 / vec2(adsk_result_w, adsk_result_h);
    p = clamp(p, px, 1.0 - px);
    float w = clamp(texture2D(adsk_results_pass4, p).r, 0.0, 1.0) + 0.0001;
    return vec4(texture2D(adsk_results_pass2, p).rgb * w, w);
}

void main()
{
    vec2 st = gl_FragCoord.xy / vec2(adsk_result_w, adsk_result_h);
    vec2 d = vec2(1.0 / adsk_result_w, 0.0);
    float r = max(low_blur, 0.0);
    float sigma = max(r / 3.0, 0.0001);
    vec4 sum = fetch(st);
    float total = 1.0;
    for (int i = 1; i <= int(ceil(r)); i++) {
        float x = float(i);
        float g = exp(-0.5 * x * x / (sigma * sigma)) * clamp(r - x + 1.0, 0.0, 1.0);
        sum += (fetch(st + d * x) + fetch(st - d * x)) * g;
        total += 2.0 * g;
    }
    gl_FragColor = sum / total;
}
