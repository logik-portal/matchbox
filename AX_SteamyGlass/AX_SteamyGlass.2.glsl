// AX_SteamyGlass - pass 2: glass texture (random per-cell pixel scatter)
uniform sampler2D adsk_results_pass1;
uniform sampler2D matte;
uniform float adsk_result_w;
uniform float adsk_result_h;
uniform bool matteDrivesBlur;
uniform bool invertMatte;
uniform float adsk_time;
uniform float diffuseAmount;
uniform float grainSize;
uniform float seed;
uniform bool animateGrain;

float getMatte(vec2 uv) {
    float m = texture2D(matte, uv).r;
    return invertMatte ? 1.0 - m : m;
}

float hash(vec2 p) {
    return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void main() {
    vec2 res = vec2(adsk_result_w, adsk_result_h);
    vec2 uv = gl_FragCoord.xy / res;
    float scale = matteDrivesBlur ? getMatte(uv) : 1.0;

    vec2 cell = floor(gl_FragCoord.xy / max(grainSize, 1.0));
    float t = animateGrain ? adsk_time : 0.0;
    vec2 s = cell + vec2(seed * 13.1 + t * 7.3, seed * 5.7 + t * 3.1);

    float angle  = hash(s) * 6.2831853;
    float radius = sqrt(hash(s + 31.7)) * diffuseAmount * scale;
    vec2 offset = vec2(cos(angle), sin(angle)) * radius / res;

    gl_FragColor = vec4(texture2D(adsk_results_pass1, uv + offset).rgb, 1.0);
}
