#version 120
uniform float adsk_result_w, adsk_result_h;
uniform sampler2D front, adsk_results_pass2, adsk_results_pass4, adsk_results_pass5;
uniform vec3 move1;
uniform float scale1, gam1;
uniform vec3 move2;
uniform float scale2, gam2;
uniform vec3 move3;
uniform float scale3, gam3;
uniform vec3 move5;
uniform float scale5, gam5;
uniform vec3 move4;
uniform float scale4, gam4;

vec2 res = vec2(adsk_result_w, adsk_result_h);
vec2 clampUV(vec2 p) { return clamp(p, 0.5 / res, 1.0 - 0.5 / res); }

vec3 slipped(int layer, vec2 offset, vec2 xform, float gam)
{
    vec2 piv = texture2D(adsk_results_pass5, vec2(float(layer) + 0.5, 0.5) / res).rg * res;
    vec2 p = gl_FragCoord.xy - offset - piv;
    float a = radians(xform.y);
    float c = cos(a), s = sin(a);
    p = vec2(c * p.x + s * p.y, -s * p.x + c * p.y) / max(xform.x * 0.01, 0.001);
    vec2 uv = 1.0 - abs(mod((p + piv) / res, 2.0) - 1.0);   // mirrored edges
    vec3 col = texture2D(front, clampUV(uv)).rgb;
    float y = dot(col, vec3(0.2126, 0.7152, 0.0722));
    if (y > 0.000001)
        col *= pow(y, 1.0 / max(gam, 0.01)) / y;
    return col;
}

void main()
{
    vec2 st = gl_FragCoord.xy / res;
    vec4 a = texture2D(adsk_results_pass2, st);
    vec3 col = texture2D(front, st).rgb;
    float alpha = 0.0;
    float m;

    m = clamp(a.r, 0.0, 1.0);
    if (m > 0.0)
        col = mix(col, slipped(0, move1.xy * 0.01 * res, vec2(scale1, move1.z), gam1), m);
    alpha = m + alpha * (1.0 - m);

    m = clamp(a.g, 0.0, 1.0);
    if (m > 0.0)
        col = mix(col, slipped(1, move2.xy * 0.01 * res, vec2(scale2, move2.z), gam2), m);
    alpha = m + alpha * (1.0 - m);

    m = clamp(a.b, 0.0, 1.0);
    if (m > 0.0)
        col = mix(col, slipped(2, move3.xy * 0.01 * res, vec2(scale3, move3.z), gam3), m);
    alpha = m + alpha * (1.0 - m);

    m = clamp(a.a, 0.0, 1.0);
    if (m > 0.0)
        col = mix(col, slipped(3, move4.xy * 0.01 * res, vec2(scale4, move4.z), gam4), m);
    alpha = m + alpha * (1.0 - m);

    m = clamp(texture2D(adsk_results_pass4, st).r, 0.0, 1.0);
    if (m > 0.0)
        col = mix(col, slipped(4, move5.xy * 0.01 * res, vec2(scale5, move5.z), gam5), m);
    alpha = m + alpha * (1.0 - m);

    gl_FragColor = vec4(col, alpha);
}
