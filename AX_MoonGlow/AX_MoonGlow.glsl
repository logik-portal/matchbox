#version 120
// =============================================================================
//  AX_MoonGlow v4  -  Autodesk Flame Matchbox
//
//  Inputs
//    Front : Background plate - moon, glow and clouds go on top
//    Back  : Moon texture wrapped onto a lit sphere
//              (lat-long map, or a flat photo with the disc filling the frame height)
//    Matte : Cloud alpha (white = cloud)
//
//  Works best on scene-linear plates.
// =============================================================================

uniform sampler2D front;   // background
uniform sampler2D back;    // moon texture
uniform sampler2D matte;   // cloud alpha
uniform float adsk_result_w, adsk_result_h;
uniform float adsk_time;

// --- Moon
uniform vec2  moonCenter;
uniform float moonRadius;
uniform float moonGain;
uniform vec3  moonTint;
uniform float phase;          // 0 new .. 1 full
uniform float litAngle;
uniform float earthshine;
uniform int   mapMode;        // 0 lat-long sphere, 1 flat photo
uniform float spin;
uniform float tilt;
uniform float texScale;       // >1 enlarges the texture on the sphere
uniform int   outputMode;     // 0 comp, 1 elements only, 2 no clouds
uniform int   alphaMode;      // 0 moon+glow minus clouds, 1 moon+glow+clouds, 2 holdout

// --- Glow
uniform float glowIntensity;
uniform float glowSpread;     // aureole radius in moon radii
uniform float glowSoftness;   // 0 = hard-edged aureole, 1 = very soft
uniform float haze;           // glow in clear sky
uniform vec3  innerColor;
uniform vec3  outerColor;
uniform float chromaAmount;
uniform float chromaPosition;
uniform float noiseAmount;
uniform float noiseSize;
uniform float noiseSpeed;     // 0 = static
uniform float noiseSoftness;

// --- Clouds
uniform float cloudDensity;
uniform float cloudLight;
uniform float cloudSpread;
uniform float silverLining;
uniform float shadowStrength;
uniform float glowOverCloud;
uniform float iridescence;

// --- Fixed look settings (exposed in v3, now baked in)
const float TERMINATOR_SOFT = 0.04;
const float LIMB_BLOOM      = 0.8;
const float CHROMA_WIDTH    = 0.4;
const float WARM_REACH      = 2.6;
const float SHADOW_LENGTH   = 0.1;    // frame heights
const float GLOW_ALPHA_GAIN = 2.0;
const vec3  CLOUD_AMBIENT   = vec3(0.006, 0.007, 0.009);

const float PI  = 3.14159265359;
const float TAU = 6.28318530718;
const int   SHADOW_STEPS = 24;
const vec3  LUMA = vec3(0.2126, 0.7152, 0.0722);

// -----------------------------------------------------------------------------

// The cloud alpha is treated as true coverage: 1 = fully opaque.
float cloudAt(vec2 uv) { return clamp(texture2D(matte, uv).r * cloudDensity, 0.0, 1.0); }

// Estimated optical thickness: coverage averaged over two rings. Cloud
// interiors read ~1 (thick), edges and wisps read low (thin).
float cloudThickness(vec2 uv, vec2 A, float r)
{
    float sum = cloudAt(uv) * 2.0;
    float wsum = 2.0;
    for (int i = 0; i < 10; i++) {
        float a = TAU * (float(i) + 0.5) / 10.0;
        vec2  o = vec2(cos(a), sin(a)) / A;
        sum += cloudAt(uv + o * r) + cloudAt(uv + o * r * 2.2);
        wsum += 2.0;
    }
    return sum / wsum;
}
vec3  normLuma(vec3 c) { return c / max(dot(c, LUMA), 1e-4); }

float aureole(float x, float s)
{
    float k = mix(4.0, 1.0, clamp(glowSoftness, 0.0, 1.0));   // edge hardness
    return exp(-pow(max(x, 0.0) / max(s, 1e-3), k) * 1.5);
}
float limbBloom(float x, float s) { return exp(-max(x, 0.0) / (0.06 * max(s, 1e-3))); }
float warmTail(float x, float s)
{
    float u = max(x, 0.0) / max(s * WARM_REACH, 1e-3);
    return exp(-u * u);
}
vec3 glowTint(float x, float s, float amt)
{
    float u = x / max(s, 1e-3);
    float t = smoothstep(chromaPosition - CHROMA_WIDTH, chromaPosition + CHROMA_WIDTH, u);
    vec3  c = mix(normLuma(innerColor), normLuma(outerColor), t);
    return mix(vec3(1.0), c, clamp(amt, 0.0, 1.5));
}

float hash3(vec3 p)
{
    p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
    p *= 17.0;
    return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}
float vnoise(vec3 x)
{
    vec3 i = floor(x);
    vec3 f = fract(x);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(mix(hash3(i + vec3(0,0,0)), hash3(i + vec3(1,0,0)), f.x),
                   mix(hash3(i + vec3(0,1,0)), hash3(i + vec3(1,1,0)), f.x), f.y),
               mix(mix(hash3(i + vec3(0,0,1)), hash3(i + vec3(1,0,1)), f.x),
                   mix(hash3(i + vec3(0,1,1)), hash3(i + vec3(1,1,1)), f.x), f.y), f.z);
}
float fbm(vec3 x, float softness)
{
    float gain = mix(0.6, 0.12, clamp(softness, 0.0, 1.0));
    float a = 0.5, sum = 0.0, norm = 0.0;
    for (int i = 0; i < 6; i++) {
        sum += a * vnoise(x); norm += a; a *= gain;
        x = x * 2.03 + vec3(17.1, 9.7, 3.3);
    }
    return sum / norm;
}

vec3 rotX(vec3 v, float a) { float c = cos(a), s = sin(a); return vec3(v.x, c*v.y - s*v.z, s*v.y + c*v.z); }
vec3 rotY(vec3 v, float a) { float c = cos(a), s = sin(a); return vec3(c*v.x + s*v.z, v.y, -s*v.x + c*v.z); }

vec3 moonTexture(vec3 n, vec2 q)
{
    if (mapMode == 1) {
        // flat photo: disc centred, filling the texture's height
        float asp = adsk_result_w / adsk_result_h;
        return texture2D(back, vec2(0.5) + vec2(q.x / asp, q.y) * 0.5 / max(texScale, 0.01)).rgb;
    }
    vec3 m = rotY(rotX(n, radians(tilt)), radians(spin));
    float lon = atan(m.x, m.z);
    float lat = asin(clamp(m.y, -1.0, 1.0));
    // u1 jumps at the back of the sphere, u2 (same position mod 1) jumps at
    // the front. Use u2 only where u1 has its jump, for seam-free mips.
    float u1 = lon / TAU + 0.5;
    float u2 = fract(u1 + 0.5) - 0.5;
    float u  = fwidth(u1) > fwidth(u2) + 0.0001 ? u2 : u1;
    // scale around the centre of the map; mirror vertically past the poles
    float sc = max(texScale, 0.01);
    vec2  t  = vec2(0.5) + (vec2(u, lat / PI + 0.5) - vec2(0.5)) / sc;
    t.y = 1.0 - abs(mod(t.y, 2.0) - 1.0);
    return texture2D(back, t).rgb;
}

void main(void)
{
    vec2  res    = vec2(adsk_result_w, adsk_result_h);
    vec2  uv     = gl_FragCoord.xy / res;
    float aspect = adsk_result_w / adsk_result_h;
    vec2  A      = vec2(aspect, 1.0);

    vec2  p = uv * A;
    vec2  c = moonCenter * A;
    float R = max(moonRadius, 1e-4);

    // ------------------------------------------------------------ moon sphere --
    vec2  q    = (p - c) / R;
    float rr   = length(q);
    float aa   = 1.5 / (R * adsk_result_h);
    float mask = 1.0 - smoothstep(1.0 - aa, 1.0, rr);
    float nz   = sqrt(max(1.0 - rr * rr, 0.0));

    float ang = radians(litAngle);
    vec2  ld  = vec2(cos(ang), sin(ang));
    vec3  nl  = vec3(dot(q, ld), dot(q, vec2(-ld.y, ld.x)), nz);

    float ph    = clamp(phase, 0.0, 1.0);
    float alpha = acos(clamp(2.0 * ph - 1.0, -1.0, 1.0));
    float ndl   = dot(nl, vec3(sin(alpha), 0.0, cos(alpha)));
    float lit   = smoothstep(-TERMINATOR_SOFT, TERMINATOR_SOFT, ndl);

    float mu0   = max(ndl, 0.0);
    float shade = lit * mix(1.0, clamp(2.0 * mu0 / (mu0 + max(nz, 1e-3)), 0.0, 1.5), 0.8);
    float earth = earthshine * (1.0 - lit) * (0.6 + 0.4 * nz);

    vec3 tex     = moonTexture(vec3(q, nz), q);
    vec3 moonCol = (tex * moonTint * shade + tex * earth * vec3(0.85, 0.92, 1.0)) * moonGain * mask;

    // ------------------------------------------------------------------ glow --
    // Glow distance is always measured from the real disc (no offset circle).
    // A crescent is handled by weighting the glow toward the lit side.
    float s   = glowSpread;
    float gx0 = max(rr - 1.0, 0.0);
    vec2  dirC = rr > 1e-4 ? q / rr : ld;
    float lw   = dot(dirC, ld);
    float angW = mix(1.0, 0.2 + 0.8 * pow(0.5 + 0.5 * lw, 2.0), 1.0 - ph);
    angW = mix(angW, 1.0, smoothstep(0.0, 1.5 * s, gx0));     // directional only near the moon
    float bright = mix(0.15, 1.0, pow(ph, 1.3));

    float gx = gx0, nMod = 0.0;
    if (noiseAmount > 0.0) {
        vec3  np = vec3(q * (1.0 / max(noiseSize, 0.01)) * 0.35, adsk_time * noiseSpeed * 0.02);
        float n  = fbm(np, noiseSoftness) * 2.0 - 1.0;
        float ew = smoothstep(0.1 * s, 0.8 * s, gx0);
        gx   = max(gx0 + n * noiseAmount * s * ew, 0.0);
        nMod = n * noiseAmount * ew;
    }
    float nGain = max(1.0 + 0.8 * nMod, 0.0);

    vec3  tintG   = glowTint(gx, s, chromaAmount) * moonTint;
    float gProf   = (aureole(gx, s) + LIMB_BLOOM * limbBloom(gx, s) + 0.06 * warmTail(gx, s)) * angW * nGain;
    vec3  glowRaw = tintG * gProf * glowIntensity * bright * haze;

    // --------------------------------------------------------------- clouds --
    float cover = cloudAt(uv);
    float Tc    = 1.0 - cover;                       // what shows through the cloud

    // How much of the moon disc is actually visible (cloud sampled over the disc)
    float vis = 1.0 - cloudAt(moonCenter);
    for (int i = 0; i < 8; i++) {
        float a = TAU * float(i) / 8.0;
        vis += 1.0 - cloudAt(moonCenter + vec2(cos(a), sin(a)) * R * 0.7 / A);
    }
    vis /= 9.0;
    float glowVis = mix(1.0, vis, 0.85);              // hidden moon -> much less glow

    // Thickness: thick cores transmit little light, thin edges glow
    float thick = cover > 0.001 ? cloudThickness(uv, A, R * 0.45) : 0.0;
    float trans = exp(-thick * 2.8);
    float rim   = clamp(cover * (1.0 - thick) * 2.5, 0.0, 1.0);

    // Side shadowing: march toward the lit part of the moon
    vec2  lc   = c + ld * R * (1.0 - ph) * 0.5;
    vec2  toC  = lc - p;
    float dist = length(toC);
    float L    = min(dist, SHADOW_LENGTH);
    vec2  dir  = dist > 1e-6 ? (toC / dist) / A : vec2(0.0);
    float acc  = 0.0;
    for (int i = 0; i < SHADOW_STEPS; i++) {
        float t = L * (float(i) + 0.5) / float(SHADOW_STEPS);
        acc += cloudAt(uv + dir * t);
    }
    float optical = (acc / float(SHADOW_STEPS)) * (L / SHADOW_LENGTH) * shadowStrength;
    float shadowT = mix(exp(-optical), 1.0, 0.04);

    float cs    = s * cloudSpread;
    float cProf = (aureole(gx, cs) + 0.35 * warmTail(gx, s) + 0.5 * LIMB_BLOOM * limbBloom(gx, s)) * angW * nGain;
    vec3  cTint = glowTint(gx, cs * 0.8, chromaAmount) * moonTint;

    float iw   = iridescence * rim * exp(-gx / (0.5 * max(s, 1e-3)));
    vec3  irid = 0.5 + 0.5 * cos(TAU * (gx / max(0.6 * s, 1e-3) + thick * 1.5 + vec3(0.0, 0.33, 0.67)));
    cTint *= max(vec3(1.0) + iw * (irid - 0.5), 0.0);

    // light through the cloud (dark cores) + bright silver-lined edges
    float lightAmt = mix(trans, 1.0, 0.08) * shadowT * (1.0 + silverLining * rim);
    vec3 cloudLit = cTint * cProf * lightAmt * cover * cloudLight * glowIntensity * bright;
    vec3 ambient  = CLOUD_AMBIENT * cover;

    // the disc (lit or dark) hides most of the glow behind it
    float behind  = 1.0 - 0.85 * mask;
    vec3 hazeGlow = glowRaw * glowVis * mix(Tc, 1.0, glowOverCloud) * behind;

    // ------------------------------------------------------------- composite --
    vec3 bg    = texture2D(front, uv).rgb * (1.0 - mask);
    vec3 light = ambient + moonCol * Tc + hazeGlow + cloudLit;
    vec3 outc;
    if (outputMode == 1)      outc = light;
    else if (outputMode == 2) outc = bg + moonCol + glowRaw * behind;
    else                      outc = bg * Tc + light;

    // ----------------------------------------------------------------- alpha --
    float a;
    if (alphaMode == 0) {
        float gA = clamp(dot(glowRaw * glowVis * behind, LUMA) * GLOW_ALPHA_GAIN, 0.0, 1.0);
        a = (1.0 - (1.0 - mask) * (1.0 - gA)) * Tc;
    } else {
        float gA = clamp(dot(hazeGlow + cloudLit, LUMA) * GLOW_ALPHA_GAIN, 0.0, 1.0);
        float el = 1.0 - (1.0 - mask * Tc) * (1.0 - cover) * (1.0 - gA);
        a = alphaMode == 2 ? 1.0 - el : el;
    }
    gl_FragColor = vec4(outc, clamp(a, 0.0, 1.0));
}
