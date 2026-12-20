#version 120

uniform sampler2D Back;
uniform float adsk_result_w, adsk_result_h, adsk_time;

uniform vec2  source_pos;
uniform float source_width, speed, density;
uniform float height, spread, curl, detail, wind, fps, seed;
uniform float gusts, wind_turb;
uniform vec3  steam_colour;
uniform bool  over_back;

float hash(vec3 p)
{
    p = fract(p * 0.3183099 + vec3(0.11, 0.17, 0.13));
    p *= 17.0;
    return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 p)
{
    vec3 i = floor(p), f = fract(p);
    f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    return mix(mix(mix(hash(i),                 hash(i + vec3(1,0,0)), f.x),
                   mix(hash(i + vec3(0,1,0)),   hash(i + vec3(1,1,0)), f.x), f.y),
               mix(mix(hash(i + vec3(0,0,1)),   hash(i + vec3(1,0,1)), f.x),
                   mix(hash(i + vec3(0,1,1)),   hash(i + vec3(1,1,1)), f.x), f.y), f.z);
}

float fbm(vec3 p)
{
    float sum = 0.0, amp = 0.5;
    for (int i = 0; i < 4; i++) {
        sum += amp * noise(p);
        p = p * 2.03 + vec3(7.1, 3.7, 5.3);
        amp *= 0.5;
    }
    return sum / 0.9375;
}

void main()
{
    vec2 res = vec2(adsk_result_w, adsk_result_h);
    vec2 uv = gl_FragCoord.xy / res;
    vec2 p = (uv - source_pos) * vec2(res.x / res.y, 1.0);

    float t = adsk_time / max(fps, 1.0) * speed;
    float len = max(height, 0.01);
    float h = p.y / len;
    float a = 0.0;

    if (h > 0.0 && h < 1.0) {
        // gusts are carried upward with the steam, so the column snakes and kinks
        float phase = t * 0.7 - h * 1.8;
        float gust = (fbm(vec3(phase * 1.6, seed + 21.0, 0.5)) - 0.5) * 3.0;

        // drift builds up with the age of the steam
        float lift = pow(h, 1.5);
        float drift = wind * len * lift * max(1.0 + gusts * gust, 0.0)
                    + gusts * gust * len * 0.15 * h;
        p.x -= drift;

        float y = p.y - t * 0.14;   // coordinate that rises with the steam

        // small shared turbulence, stronger higher up: feathers the edges
        vec3 e = vec3(p.x * 14.0, y * 10.0, t * 0.5 + seed);
        vec2 turb = vec2(fbm(e), fbm(e + vec3(4.7, 1.9, 8.2))) - 0.5;
        vec2 r = vec2(p.x, y) + turb * 0.09 * curl * h;

        // larger eddies tear the steam apart, more so in stronger wind
        vec3 w = vec3(p.x * 4.0 - wind * t * 0.4, y * 5.0, t * 0.45 + seed + 31.0);
        vec2 eddy = vec2(fbm(w), fbm(w + vec3(2.4, 6.1, 3.9))) - 0.5;
        r += eddy * wind_turb * (0.08 + 0.25 * min(abs(wind), 1.5)) * len * lift;

        float d = 0.0;
        for (int i = 0; i < 7; i++) {
            float id = float(i) * 17.31 + seed * 3.17;
            float origin = (hash(vec3(id, 1.0, 2.0)) - 0.5) * source_width;

            // each strand meanders on its own path
            float sway = fbm(vec3(r.y * 5.0, id, t * 0.22)) - 0.5;
            float centre = origin * (1.0 + spread * h * 2.0)
                         + sway * curl * len * (0.04 + 0.55 * h);

            float thick = 0.01 + (0.012 + 0.03 * spread) * h;
            float x = (r.x - centre) / thick;
            float profile = 0.75 * exp(-x * x) + 0.25 * exp(-abs(x) * 0.7);

            // lighter strands are carried further, so they peel away
            centre += drift * (hash(vec3(id, 5.0, 3.0)) - 0.5) * 0.8;

            // strands appear and break up along their length
            float life = smoothstep(0.38, 0.68,
                         fbm(vec3(r.y * 6.0, id + 9.0, t * 0.35)));

            d += profile * life * sqrt(0.008 / thick);
        }

        // erode into fine threads, stretched vertically
        float thread = fbm(vec3(r.x * 45.0, r.y * 14.0, t * 0.6 + seed));
        d *= mix(1.0, smoothstep(0.25, 0.75, thread) * 1.8, detail * smoothstep(0.0, 0.5, h));

        // faint soft haze around the strands
        float width = source_width * 0.5 + 0.02 + spread * h * len * 0.3;
        float haze = exp(-pow(r.x / width, 2.0)) * smoothstep(0.3, 0.8, fbm(e * 0.35)) * 0.15;

        float fade = smoothstep(0.0, 0.25, h) * pow(1.0 - h, 1.8 + min(abs(wind), 2.0) * 0.6);
        d = (d + haze) * fade;

        a = 1.0 - exp(-max(d, 0.0) * density * 1.2);
    }

    vec3 back = over_back ? texture2D(Back, uv).rgb : vec3(0.0);
    vec3 col = back * (1.0 - a) + steam_colour * a;
    gl_FragColor = vec4(col, a);
}
