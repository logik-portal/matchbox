// AX_SteamyGlass - pass 1: background (pre) blur
uniform sampler2D front;
uniform sampler2D matte;
uniform float adsk_result_w;
uniform float adsk_result_h;
uniform bool matteDrivesBlur;
uniform bool invertMatte;
uniform float blur1;

float getMatte(vec2 uv) {
    float m = texture2D(matte, uv).r;
    return invertMatte ? 1.0 - m : m;
}

const int SAMPLES = 256;

// 2D Gaussian blur in a single pass: samples a disc out to 3 sigma using a
// golden-angle spiral, weighted by a Gaussian. Equal in every direction.
vec3 gaussian2D(sampler2D tex, vec2 uv, vec2 px, float sigma) {
    if (sigma < 0.05) return texture2D(tex, uv).rgb;
    vec3 sum = vec3(0.0);
    float wsum = 0.0;
    float R = 3.0 * sigma;
    for (int i = 0; i < SAMPLES; i++) {
        float fi = float(i);
        float r = sqrt((fi + 0.5) / float(SAMPLES)) * R;
        float a = fi * 2.39996323;
        float w = exp(-0.5 * r * r / (sigma * sigma));
        sum += texture2D(tex, uv + vec2(cos(a), sin(a)) * r * px).rgb * w;
        wsum += w;
    }
    return sum / wsum;
}

void main() {
    vec2 res = vec2(adsk_result_w, adsk_result_h);
    vec2 uv = gl_FragCoord.xy / res;
    float scale = matteDrivesBlur ? getMatte(uv) : 1.0;
    gl_FragColor = vec4(gaussian2D(front, uv, 1.0 / res, blur1 * scale), 1.0);
}
