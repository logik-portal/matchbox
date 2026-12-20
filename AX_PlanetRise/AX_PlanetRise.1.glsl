#version 120

uniform float adsk_result_w, adsk_result_h;
uniform sampler2D bgTex, surfTex;

uniform float rise, sunAngle, travel, revealAngle, sunSize;
uniform float planetX, planetY, planetR;
uniform int surfSource, mapType;
uniform float spin, tilt, mapScale, surfGain, nightFill, clouds, terminatorWarm;
uniform float atmosGain, atmosHeight, atmosSpread, rimGain, warmth;
uniform vec3 atmosColour, sunColour;
uniform float warmVar, planetSize;
uniform float sunGain, glowGain, rayGain, rayCount, rayLength, flareGain;
uniform float starGain, starDensity, exposure, grain, adsk_time;
uniform bool rolloff;

const float PI = 3.14159265359;

float hash(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}
float hash3(vec3 p) {
    p = fract(p * 0.1031);
    p += dot(p, p.yzx + 33.33);
    return fract((p.x + p.y) * p.z);
}
float noise(vec3 p) {
    vec3 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(mix(hash3(i), hash3(i + vec3(1,0,0)), f.x),
                   mix(hash3(i + vec3(0,1,0)), hash3(i + vec3(1,1,0)), f.x), f.y),
               mix(mix(hash3(i + vec3(0,0,1)), hash3(i + vec3(1,0,1)), f.x),
                   mix(hash3(i + vec3(0,1,1)), hash3(i + vec3(1,1,1)), f.x), f.y), f.z);
}
float fbm(vec3 p) {
    float v = 0.0, a = 0.5;
    for (int i = 0; i < 6; i++) {
        v += a * noise(p);
        p = p * 2.03 + vec3(1.7, 9.2, 3.1);
        a *= 0.5;
    }
    return v;
}

float stars(vec2 p, float cells) {
    vec2 g = p * cells, id = floor(g), f = fract(g) - 0.5;
    if (hash(id) > starDensity * 0.25) return 0.0;
    vec2 o = vec2(hash(id + 7.1), hash(id + 3.7)) - 0.5;
    float d = length(f - o * 0.7) / cells * adsk_result_h;
    return exp(-d * d * 1.2) * pow(hash(id + 11.3), 3.0);
}

float hexagon(vec2 p, float r) {
    p = abs(p);
    return max(p.x * 0.866 + p.y * 0.5, p.y) - r;
}

void main() {
    vec2 res = vec2(adsk_result_w, adsk_result_h);
    vec2 uv = gl_FragCoord.xy / res;
    float asp = res.x / res.y;
    float px = 1.0 / res.y;
    vec2 p = (uv - 0.5) * vec2(asp, 1.0);

    // Planet and sun geometry (units of frame height)
    vec2 C = vec2(planetX, planetY);
    float R = max(planetR, 0.05);
    float a = radians(sunAngle);
    vec2 dir = vec2(sin(a), cos(a));
    float rs = max(sunSize, 0.002);
    float t = clamp(rise, 0.0, 1.0);
    float h = mix(-0.15, travel, t);              // sun height above the limb
    float size = max(planetSize, 0.05);
    vec2 anchor = C + dir * R;          // sunrise point stays put while resizing
    R *= size;
    C = anchor - dir * R;
    vec2 S = C + dir * (R + h);

    float vis = smoothstep(-rs, rs * 1.5, h);     // how much disc has cleared
    float dawn = smoothstep(-0.15, 0.01, h);      // atmosphere lights up first

    float low = 1.0 - smoothstep(0.0, max(travel * 1.15, 0.03), h);  // 1 = sun at horizon
    vec2 d = p - C;
    float r = length(d);
    vec2 rd = d / max(r, 1e-5);
    float alt = r - R;
    float cover = 1.0 - smoothstep(-px, px, alt); // antialiased planet edge

    // Distance along the limb from the sunrise point
    float arc = acos(clamp(dot(rd, dir), -1.0, 1.0)) * R;
    float spread = max(atmosSpread * sqrt(size), 0.01) * mix(0.35, 1.0, dawn);
    float near = exp(-pow(arc / spread, 2.0));
    float wide = exp(-arc / (spread * 1.6));

    // ---------- Space ----------
    vec3 col = texture2D(bgTex, uv).rgb;
    float st = stars(p, 70.0) + stars(p + 13.1, 130.0) * 0.6;
    col += vec3(0.75, 0.85, 1.0) * st * starGain * (1.0 - 0.8 * vis * exp(-length(p - S) * 4.0));

    // ---------- Planet surface ----------
    if (cover > 0.0) {
        vec2 q = d / R;
        float nz = sqrt(max(1.0 - dot(q, q), 0.0));
        vec3 n = vec3(q, nz);

        // rotate for texturing only
        float tl = radians(tilt);
        vec3 m = vec3(n.x, n.y * cos(tl) - n.z * sin(tl), n.y * sin(tl) + n.z * cos(tl));
        float sp = radians(spin);
        m = vec3(m.x * cos(sp) + m.z * sin(sp), m.y, -m.x * sin(sp) + m.z * cos(sp));

        vec3 albedo;
        if (surfSource == 0) {
            vec2 st2;
            if (mapType == 0) {                   // lat-long (2:1) map
                st2 = vec2(atan(m.x, m.z) / (2.0 * PI) + 0.5,
                           asin(clamp(m.y, -1.0, 1.0)) / PI + 0.5);
                st2 = (st2 - 0.5) * mapScale + 0.5;
                st2.x = fract(st2.x);
            } else {                              // front projection of any image
                st2 = m.xy * 0.5 * mapScale + 0.5;
            }
            albedo = texture2D(surfTex, st2).rgb;
        } else {                                  // built-in ocean and land
            float land = smoothstep(0.50, 0.56, fbm(m * 3.0));
            vec3 ground = mix(vec3(0.09, 0.13, 0.07), vec3(0.28, 0.20, 0.12), fbm(m * 11.0));
            albedo = mix(vec3(0.015, 0.07, 0.17), ground, land);
        }

        // Light comes from behind; phase angle opens as the sun rises
        float phi = radians(mix(3.0, revealAngle, smoothstep(0.0, 1.0, t)));
        vec3 L = vec3(dir * sin(phi), -cos(phi));
        float ndl = dot(n, L);
        float day = smoothstep(-0.08, 0.45, ndl) * dawn;

        vec3 warm = mix(vec3(1.0), vec3(1.35, 0.68, 0.36),
                        terminatorWarm * (1.0 - smoothstep(0.0, 0.45, ndl)));

        // clouds, stretched into weather bands
        float cn = fbm(m * vec3(7.0, 13.0, 7.0) + 2.5 * fbm(m * 4.0));
        float cl = smoothstep(0.50, 0.78, cn) * clouds;

        vec3 surf = albedo * warm * day * surfGain * 1.5;
        surf = mix(surf, warm * day * 0.95 + atmosColour * day * 0.08, cl);
        surf += albedo * nightFill * vec3(0.5, 0.7, 1.0);

        // haze thickens toward the limb (aerial perspective)
        float fres = pow(1.0 - nz, 2.5);
        float litRim = max(wide * dawn, day);
        surf = mix(surf, atmosColour * 0.75, clamp(fres * litRim * atmosGain * 0.8, 0.0, 1.0));
        surf += atmosColour * pow(1.0 - nz, 8.0) * litRim * atmosGain * 0.6;

        col = mix(col, surf, cover);
    }

    // ---------- Atmosphere ----------
    float H = max(atmosHeight * sqrt(size), 0.001);
    float out_ = max(alt, 0.0);
    float inn = max(-alt, 0.0);
    float shell = alt > 0.0 ? exp(-out_ / H) : exp(-inn / (H * 0.5));
    float halo  = alt > 0.0 ? exp(-out_ / (H * 5.0)) : exp(-inn / (H * 1.5));
    float line  = exp(-pow((alt - H * 0.1) / (H * 0.4 + px), 2.0));
    float light = dawn * (near + wide * 0.45) + 0.04;

    // altitude in atmosphere thicknesses, with faint uneven haze layers
    float z = alt / H;
    float haze = noise(vec3(arc * 7.0, z * 0.35, 2.0)) - 0.5;
    float strata = noise(vec3(arc * 2.5, z * 1.8, 8.0)) - 0.5;

    // long light path low down strips blue first, then green
    float toSun = exp(-arc / (spread * 0.9));
    float depth = low * toSun * warmth * 2.6 * exp(-max(z + 0.2, 0.0) / 1.5)
                  * max(1.0 + warmVar * (haze * 1.6 + strata * 1.2), 0.0);
    vec3 trans = exp(-vec3(0.22, 1.0, 2.6) * depth);

    // blue scattering: bright and cyan low, deep indigo high up
    vec3 air = mix(atmosColour, vec3(0.45, 0.78, 1.0), 0.45 * exp(-out_ / (H * 0.8)));
    vec3 high = atmosColour * vec3(0.35, 0.45, 0.85);
    col += (air * shell * 0.85 + high * halo * 0.35) * mix(vec3(1.0), trans, 0.8)
           * light * atmosGain * (1.0 + strata * 0.25 * warmVar);

    // thin bright horizon, coloured by what survives the long path
    vec3 hot = mix(atmosColour, vec3(1.0), 0.7) * trans;
    col += hot * line * (near * 1.25 + wide * 0.35) * dawn * rimGain;

    // dust and aerosol band hugging the surface near the sun
    float band = exp(-pow((z - 0.15 - haze * 0.5 * warmVar) / 0.75, 2.0));
    float amber = low * warmth * dawn * exp(-arc / (spread * 0.6));
    col += trans * sunColour * band * amber * 0.75;
    // soft gold transition between the orange base and the blue
    col += vec3(0.55, 0.36, 0.14) * exp(-pow((z - 1.3) / 0.8, 2.0)) * amber * 0.35;

    // ---------- Sun ----------
    vec3 sunTint = sunColour * exp(-vec3(0.05, 0.35, 0.9) * low * warmth);
    vec2 sv = p - S;
    float sd = length(sv);
    float disc = (1.0 - smoothstep(rs - px * 1.5, rs + px * 1.5, sd)) * (1.0 - cover);
    col += sunTint * disc * sunGain * 3.0;

    // glare is a lens effect, so it spills over the planet edge
    float peek = smoothstep(-rs * 2.0, rs * 2.0, h);
    float power = mix(peek * 0.35, 1.0, vis) * sunGain;
    float core = exp(-pow(sd / (rs * 2.2), 2.0));
    float corona = exp(-sd / (rs * 4.0));
    float bloom = 1.0 / (1.0 + pow(sd / 0.22, 2.0));
    col += (sunTint * (core * 1.4 + corona * 0.55) +
            mix(sunTint, atmosColour, 0.7) * bloom * 0.30) * power * glowGain;
    col += vec3(1.0, 0.48, 0.16) * exp(-sd / 0.085) * warmth * (0.25 + low) * power * glowGain;

    // diffraction rays
    float ang = atan(sv.y, sv.x);
    float n1 = max(floor(rayCount), 2.0);
    float main_ = pow(abs(cos(ang * n1 * 0.5 + 0.3)), 180.0);
    float fine = pow(noise(vec3(cos(ang) * 28.0, sin(ang) * 28.0, 1.0)), 4.0);
    float fall = exp(-sd / max(rayLength, 0.01));
    col += mix(sunTint, atmosColour, smoothstep(0.0, 0.3, sd)) *
           (main_ * fall + fine * exp(-sd / (rayLength * 0.55 + 0.001)) * 0.8) *
           smoothstep(0.0, rs * 2.0, sd) * power * rayGain * vis;

    // hexagonal lens ghosts on the sun-to-centre axis
    vec2 axis = -S + vec2(-0.12, -0.05);
    for (int i = 0; i < 4; i++) {
        float fi = float(i);
        vec2 gp = S + axis * (0.55 + fi * 0.38);
        float gr = 0.028 + 0.022 * hash(vec2(fi, 4.0));
        float hx = hexagon(p - gp, gr);
        float g = (1.0 - smoothstep(-0.006, 0.004, hx)) * (0.6 + 0.4 * smoothstep(-gr, 0.0, hx));
        col += mix(atmosColour, sunTint, 0.2) * g * flareGain * vis * 0.09;
    }

    // ---------- Finish ----------
    col *= pow(2.0, exposure);
    if (rolloff) {
        vec3 over = max(col - 0.75, 0.0);
        col = min(col, vec3(0.75)) + 0.25 * (1.0 - exp(-over / 0.25));
    }
    col += (hash(gl_FragCoord.xy + fract(adsk_time * 0.137) * 917.0) - 0.5) * grain * 0.06;

    float matte = clamp(max(cover, (shell + halo * 0.3) * light * atmosGain + disc), 0.0, 1.0);
    gl_FragColor = vec4(col, matte);
}
