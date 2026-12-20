#version 120

// AX_skyGrad - cloudless sky generator for Autodesk Flame Matchbox

uniform float adsk_result_w, adsk_result_h;

uniform float time_of_day;
uniform float exposure;
uniform float saturation;
uniform int   output_space;
uniform bool  dither;

uniform float horizon;
uniform float sky_height;
uniform float tilt;
uniform int   below_mode;

uniform float haze_amount;
uniform float haze_height;
uniform float glow_amount;
uniform float glow_width;
uniform float sun_x;

vec3 rgb(float r, float g, float b) { return vec3(r, g, b) / 255.0; }

vec3 toLinear(vec3 c)
{
    vec3 lo = c / 12.92;
    vec3 hi = pow((max(c, 0.0) + 0.055) / 1.055, vec3(2.4));
    return mix(lo, hi, step(vec3(0.04045), c));
}

vec3 toSRGB(vec3 c)
{
    c = max(c, 0.0);
    vec3 lo = c * 12.92;
    vec3 hi = 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055;
    return mix(lo, hi, step(vec3(0.0031308), c));
}

// Clock time to sun elevation (degrees). Extra slider travel around sunrise/sunset.
float sunElevation(float t)
{
    float h = 12.0 - abs(t - 12.0);
    if (h < 4.0)  return mix(-30.0, -18.0, h / 4.0);
    if (h < 5.0)  return mix(-18.0, -10.0, h - 4.0);
    if (h < 5.5)  return mix(-10.0,  -4.0, (h - 5.0) * 2.0);
    if (h < 6.0)  return mix( -4.0,   0.0, (h - 5.5) * 2.0);
    if (h < 7.0)  return mix(  0.0,   5.0, h - 6.0);
    if (h < 8.0)  return mix(  5.0,  12.0, h - 7.0);
    if (h < 10.0) return mix( 12.0,  35.0, (h - 8.0) * 0.5);
    return mix(35.0, 65.0, (h - 10.0) * 0.5);
}

// Palette keys, stored as display (sRGB) values. s0 = horizon, s4 = zenith.
void skyKey(int i, out float el, out vec3 s0, out vec3 s1, out vec3 s2,
            out vec3 s3, out vec3 s4, out vec3 gc, out float ga)
{
    if (i == 0) {          // night
        el = -18.0;
        s0 = rgb(22,31,52);    s1 = rgb(16,25,46);    s2 = rgb(11,18,37);
        s3 = rgb(8,13,29);     s4 = rgb(5,8,20);      gc = rgb(45,52,80);    ga = 0.15;
    } else if (i == 1) {   // nautical twilight
        el = -10.0;
        s0 = rgb(98,84,108);   s1 = rgb(62,72,112);   s2 = rgb(36,55,97);
        s3 = rgb(21,36,74);    s4 = rgb(12,22,50);    gc = rgb(195,95,70);   ga = 0.35;
    } else if (i == 2) {   // civil twilight / blue hour
        el = -4.0;
        s0 = rgb(214,128,104); s1 = rgb(160,136,158); s2 = rgb(91,121,168);
        s3 = rgb(49,83,139);   s4 = rgb(27,51,100);   gc = rgb(255,122,55);  ga = 0.70;
    } else if (i == 3) {   // sunrise / sunset
        el = 0.0;
        s0 = rgb(240,135,72);  s1 = rgb(226,166,130); s2 = rgb(152,165,187);
        s3 = rgb(88,128,176);  s4 = rgb(49,84,137);   gc = rgb(255,132,38);  ga = 0.90;
    } else if (i == 4) {   // golden hour
        el = 5.0;
        s0 = rgb(240,180,112); s1 = rgb(228,200,162); s2 = rgb(156,186,208);
        s3 = rgb(94,145,198);  s4 = rgb(56,101,163);  gc = rgb(255,182,82);  ga = 0.75;
    } else if (i == 5) {   // low sun
        el = 12.0;
        s0 = rgb(220,210,192); s1 = rgb(188,208,222); s2 = rgb(134,180,222);
        s3 = rgb(86,143,207);  s4 = rgb(51,103,175);  gc = rgb(255,226,172); ga = 0.45;
    } else if (i == 6) {   // mid morning / afternoon
        el = 35.0;
        s0 = rgb(203,221,235); s1 = rgb(166,203,235); s2 = rgb(113,171,228);
        s3 = rgb(70,134,208);  s4 = rgb(42,98,178);   gc = rgb(255,244,224); ga = 0.28;
    } else {               // noon
        el = 65.0;
        s0 = rgb(195,218,238); s1 = rgb(150,193,235); s2 = rgb(98,159,224);
        s3 = rgb(58,121,201);  s4 = rgb(32,86,167);   gc = rgb(248,250,255); ga = 0.22;
    }
}

vec3 slope(vec3 a, vec3 b)
{
    // harmonic mean: smooth tangent with no overshoot
    return mix(vec3(0.0), 2.0 * a * b / (a + b + vec3(1e-6) * sign(a + b)),
               step(vec3(1e-8), a * b));
}

vec3 hermite(vec3 p0, vec3 p1, vec3 m0, vec3 m1, float len, float u)
{
    float u2 = u * u, u3 = u2 * u;
    return (2.0*u3 - 3.0*u2 + 1.0) * p0 + (u3 - 2.0*u2 + u) * len * m0
         + (-2.0*u3 + 3.0*u2) * p1 + (u3 - u2) * len * m1;
}

vec3 gradient(float h, vec3 s0, vec3 s1, vec3 s2, vec3 s3, vec3 s4)
{
    float x1 = 0.08, x2 = 0.22, x3 = 0.48, x4 = 1.0;
    vec3 d0 = (s1 - s0) / x1;
    vec3 d1 = (s2 - s1) / (x2 - x1);
    vec3 d2 = (s3 - s2) / (x3 - x2);
    vec3 d3 = (s4 - s3) / (x4 - x3);
    vec3 m1 = slope(d0, d1), m2 = slope(d1, d2), m3 = slope(d2, d3);

    h = clamp(h, 0.0, x4);
    if (h < x1) return hermite(s0, s1, d0, m1, x1, h / x1);
    if (h < x2) return hermite(s1, s2, m1, m2, x2 - x1, (h - x1) / (x2 - x1));
    if (h < x3) return hermite(s2, s3, m2, m3, x3 - x2, (h - x2) / (x3 - x2));
    return hermite(s3, s4, m3, vec3(0.0), x4 - x3, (h - x3) / (x4 - x3));
}

float hash(vec2 p)
{
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

void main()
{
    vec2 res = vec2(adsk_result_w, adsk_result_h);
    vec2 uv = gl_FragCoord.xy / res;
    float aspect = res.x / res.y;

    // horizon line, tilted around the frame centre
    float line = horizon + tan(radians(tilt)) * (uv.x - 0.5) * aspect;
    float signedH = (uv.y - line) / max(sky_height, 0.01);
    float h = max(signedH, 0.0);
    if (below_mode == 1) h = abs(signedH);            // reflection

    // blend the two palette keys around the current sun elevation
    float t = mod(time_of_day, 24.0);
    float elev = sunElevation(t);

    float eA, eB, gaA, gaB;
    vec3 a0, a1, a2, a3, a4, gcA, b0, b1, b2, b3, b4, gcB;
    int k = 0;
    for (int i = 0; i < 7; i++) {
        float e, g; vec3 c0, c1, c2, c3, c4, c5;
        skyKey(i, e, c0, c1, c2, c3, c4, c5, g);
        if (elev >= e) k = i;
    }
    skyKey(k,     eA, a0, a1, a2, a3, a4, gcA, gaA);
    skyKey(k + 1, eB, b0, b1, b2, b3, b4, gcB, gaB);
    float f = clamp((elev - eA) / (eB - eA), 0.0, 1.0);

    vec3 s0 = mix(a0, b0, f), s1 = mix(a1, b1, f), s2 = mix(a2, b2, f);
    vec3 s3 = mix(a3, b3, f), s4 = mix(a4, b4, f);
    vec3 glowCol = mix(gcA, gcB, f);
    float glowStr = mix(gaA, gaB, f);

    // dawn is cooler and pinker than dusk
    float lowSun = 1.0 - smoothstep(4.0, 20.0, abs(elev));
    float morning = (1.0 - smoothstep(10.0, 14.0, t)) * lowSun;
    s0 *= mix(vec3(1.0), vec3(0.97, 0.97, 1.08), morning);
    s1 *= mix(vec3(1.0), vec3(0.98, 0.96, 1.05), morning);
    glowCol *= mix(vec3(1.0), vec3(0.98, 0.99, 1.20), morning);
    glowStr *= 1.0 - 0.15 * morning;

    vec3 col = toLinear(gradient(h, s0, s1, s2, s3, s4));

    // haze: milky, slightly desaturated air sitting on the horizon
    vec3 hazeCol = toLinear(s0);
    float hazeLum = dot(hazeCol, vec3(0.2126, 0.7152, 0.0722));
    hazeCol = mix(hazeCol, vec3(hazeLum), 0.25) * 1.08;
    float haze = exp(-h / max(haze_height, 0.001));
    col = mix(col, hazeCol, clamp(haze * haze_amount, 0.0, 1.0));

    // glow: scattered light centred on the sun's horizontal position
    float dx = (uv.x - sun_x) * aspect / max(glow_width * aspect, 0.001);
    float spread = exp(-dx * dx);
    float wide = exp(-h / (haze_height * 1.8 + 0.02));
    float core = exp(-h / (haze_height * 0.6 + 0.01)) * exp(-dx * dx * 6.0);
    float glow = (wide * spread * 0.65 + core * 0.45) * glowStr * glow_amount;
    vec3 glowLin = toLinear(clamp(glowCol, 0.0, 1.0));
    col += glowLin * glow * max(1.0 - col, 0.0);

    // below the horizon
    float below = max(-signedH, 0.0);
    if (below_mode == 0)
        col *= mix(1.0, 0.12, smoothstep(0.0, 0.30, below));
    else if (below_mode == 1)
        col *= mix(1.0, 0.55, smoothstep(0.0, 0.004, below));

    // grade
    float lum = dot(col, vec3(0.2126, 0.7152, 0.0722));
    col = max(mix(vec3(lum), col, saturation), 0.0) * pow(2.0, exposure);

    vec3 result;
    if (output_space == 0) {                          // Rec.709 / sRGB video
        result = toSRGB(col);
    } else if (output_space == 1) {                   // scene-linear Rec.709
        result = col;
    } else {                                          // ACEScg
        result = vec3(dot(col, vec3(0.613097, 0.339523, 0.047379)),
                      dot(col, vec3(0.070194, 0.916354, 0.013452)),
                      dot(col, vec3(0.020616, 0.109570, 0.869815)));
    }

    // triangular dither, about one 10-bit code value, to prevent banding
    if (dither) {
        float n = hash(gl_FragCoord.xy) + hash(gl_FragCoord.xy + 71.7) - 1.0;
        float amp = 1.0 / 1023.0;
        if (output_space != 0) amp *= min(dot(result, vec3(0.333)) * 4.0, 1.0);
        result += n * amp;
    }

    // alpha: sky matte, anti-aliased at the horizon
    float matte = clamp((uv.y - line) * res.y + 0.5, 0.0, 1.0);

    gl_FragColor = vec4(result, matte);
}
