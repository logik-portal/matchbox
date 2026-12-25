#version 120
// AX_BokehBlur  -  pass 6 / 7  :  light noise cleanup and blend back to the
// untouched plate where nothing is blurred. Values are left scene-linear.

uniform sampler2D front;
uniform sampler2D matte;
uniform sampler2D adsk_results_pass1;
uniform sampler2D adsk_results_pass5;
uniform float adsk_result_w, adsk_result_h;
uniform float blurSize;
uniform float blurAmount;
uniform int   quality;

#define coreWhite 0.45

void main() {
    vec2  res  = vec2(adsk_result_w, adsk_result_h);
    vec2  uv   = gl_FragCoord.xy / res;
    float Rmax = blurSize * res.x / 1920.0;
    float N    = 64.0 * pow(4.0, float(quality));
    float coc  = texture2D(adsk_results_pass1, uv).a * Rmax;
    vec3  sharp = texture2D(front, uv).rgb;

    vec4 b5  = texture2D(adsk_results_pass5, uv);
    vec3 bok = b5.rgb;
    float bA = b5.a;

    // tiny disc filter at the per-pixel sample spacing (only big blurs)
    float rad = 0.45 * coc * sqrt(3.14159 / N) * smoothstep(4.0, 12.0, coc);
    if (rad > 0.4) {
        vec4 acc = b5 * 1.5; float ws = 1.5;
        for (int i = 0; i < 6; i++) {
            float a = float(i) * 1.0471976 + 0.5;
            acc += texture2D(adsk_results_pass5, uv + vec2(cos(a), sin(a)) * rad / res);
            ws  += 1.0;
        }
        bok = acc.rgb / ws;
        bA  = acc.a / ws;
    }

    // overlapping hot discs drift toward white like a sensor
    float lum = dot(bok, vec3(0.2126, 0.7152, 0.0722));
    bok = mix(bok, vec3(lum), coreWhite * smoothstep(0.9, 4.0, lum));

    float t = smoothstep(0.35, 1.5, coc);
    float sharpA = texture2D(matte, uv).r;
    float outA   = clamp(mix(sharpA, bA, t), 0.0, 1.0);

    gl_FragColor = vec4(max(mix(sharp, bok, t), 0.0), outA);
}
