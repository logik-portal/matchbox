#version 120
uniform float adsk_result_w, adsk_result_h;
uniform sampler2D matte1;
uniform sampler2D matte2;
uniform sampler2D matte3;
uniform sampler2D matte4;
uniform sampler2D matte5;

vec2 res = vec2(adsk_result_w, adsk_result_h);
vec2 clampUV(vec2 p) { return clamp(p, 0.5 / res, 1.0 - 0.5 / res); }

vec2 centre(sampler2D tex)
{
    vec2 sum = vec2(0.0);
    float total = 0.0;
    for (int y = 0; y < 90; y++) {
        for (int x = 0; x < 160; x++) {
            vec2 p = (vec2(float(x), float(y)) + 0.5) / vec2(160.0, 90.0);
            float m = clamp(texture2D(tex, p).r, 0.0, 1.0);
            sum += p * m;
            total += m;
        }
    }
    return total > 0.0 ? sum / total : vec2(0.5);
}

void main()
{
    vec2 c = vec2(0.5);
    if (gl_FragCoord.y < 1.0) {
        int i = int(gl_FragCoord.x);
        if (i == 0) c = centre(matte1);
        if (i == 1) c = centre(matte2);
        if (i == 2) c = centre(matte3);
        if (i == 3) c = centre(matte4);
        if (i == 4) c = centre(matte5);
    }
    gl_FragColor = vec4(c, 0.0, 1.0);
}
