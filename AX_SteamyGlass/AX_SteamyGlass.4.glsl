// AX_SteamyGlass - pass 4: post blur, levels, matte mix
uniform sampler2D adsk_results_pass3;
uniform sampler2D front;
uniform sampler2D matte;
uniform float adsk_result_w;
uniform float adsk_result_h;
uniform bool matteDrivesBlur;
uniform bool invertMatte;
uniform float blur2;
uniform float blackLift;
uniform float highlights;
uniform float mixAmount;
uniform int overlayMode;       // 0 = off, 1 = screen, 2 = add, 3 = blend (colour on top)
uniform float overlayAmount;
uniform vec3 overlayColor;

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
    float m = getMatte(uv);
    float scale = matteDrivesBlur ? m : 1.0;

    vec3 frost = gaussian2D(adsk_results_pass3, uv, 1.0 / res, blur2 * scale);

    // Black lift: 0 maps to blackLift, 1 stays at 1
    frost = frost * (1.0 - blackLift) + blackLift;

    // Highlights: gain weighted toward the bright end (-1 darkens, +1 brightens)
    float luma = dot(frost, vec3(0.2126, 0.7152, 0.0722));
    frost *= max(1.0 + highlights * smoothstep(0.4, 1.0, luma), 0.0);

    float k = clamp(m * mixAmount, 0.0, 1.0);
    vec4 orig = texture2D(front, uv);
    vec3 result = mix(orig.rgb, frost, k);

    // Overlay: lay the alpha (tinted) over the finished image
    vec3 ov = k * overlayColor * overlayAmount;
    if (overlayMode == 1) {
        result = 1.0 - (1.0 - result) * (1.0 - ov);   // screen
    } else if (overlayMode == 2) {
        result = result + ov;                         // add
    } else if (overlayMode == 3) {
        // Blend: overlay colour laid on top, masked by the alpha
        result = mix(result, overlayColor, clamp(k * overlayAmount, 0.0, 1.0));
    }

    gl_FragColor = vec4(result, k);
}
