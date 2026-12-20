// AX_SteamyGlass - pass 3: chromatic aberration (after glass texture, before post blur)
uniform sampler2D adsk_results_pass2;
uniform sampler2D matte;
uniform float adsk_result_w;
uniform float adsk_result_h;
uniform bool matteDrivesBlur;
uniform bool invertMatte;
uniform int caMode;        // 0 = off, 1 = linear, 2 = radial
uniform float caAmount;    // pixels of red/blue separation
uniform float caAngle;     // degrees, linear mode

float getMatte(vec2 uv) {
    float m = texture2D(matte, uv).r;
    return invertMatte ? 1.0 - m : m;
}

void main() {
    vec2 res = vec2(adsk_result_w, adsk_result_h);
    vec2 uv = gl_FragCoord.xy / res;
    vec4 base = texture2D(adsk_results_pass2, uv);

    if (caMode == 0 || abs(caAmount) < 0.001) {
        gl_FragColor = base;
        return;
    }

    float scale = matteDrivesBlur ? getMatte(uv) : 1.0;
    vec2 dirPx;
    if (caMode == 1) {
        float a = radians(caAngle);
        dirPx = vec2(cos(a), sin(a));
    } else {
        // Radial: separation grows from the frame centre to the corners
        vec2 p = (uv - 0.5) * res;
        float halfDiag = 0.5 * length(res);
        dirPx = p / halfDiag;
    }
    vec2 off = dirPx * caAmount * scale / res;

    float r = texture2D(adsk_results_pass2, uv + off).r;
    float b = texture2D(adsk_results_pass2, uv - off).b;
    gl_FragColor = vec4(r, base.g, b, 1.0);
}
