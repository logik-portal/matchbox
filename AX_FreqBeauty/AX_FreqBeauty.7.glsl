#version 120
uniform float adsk_result_w, adsk_result_h;
uniform sampler2D front;
uniform sampler2D adsk_results_pass4;
uniform sampler2D adsk_results_pass2;
uniform sampler2D adsk_results_pass6;
uniform int view;

void main()
{
    vec2 st = gl_FragCoord.xy / vec2(adsk_result_w, adsk_result_h);
    vec3 src = texture2D(front, st).rgb;
    float m = clamp(texture2D(adsk_results_pass4, st).r, 0.0, 1.0);

    vec3 low = texture2D(adsk_results_pass2, st).rgb;
    vec3 high = (src - low) * 0.5 + 0.5;
    vec3 base = mix(low, texture2D(adsk_results_pass6, st).rgb, m);

    // linear light: base + 2 * blend - 1
    vec3 col = base + 2.0 * high - 1.0;

    if (view == 1) col = base;
    else if (view == 2) col = high;
    else if (view == 3) col = vec3(m);

    gl_FragColor = vec4(col, m);
}
