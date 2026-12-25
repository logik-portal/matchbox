#version 120
uniform float adsk_result_w, adsk_result_h;
uniform sampler2D front;
uniform float radius, softness, inset;
uniform bool use_hole, use_hole2, use_notch, use_island, invert_matte;
uniform float hole_size, hole_x, hole_gap;
uniform float hole2_size, hole2_x, hole2_gap;
uniform float notch_w, notch_h, notch_round;
uniform float island_w, island_h, island_gap;
uniform int top_edge, output_mode, edge_mode;
uniform float tf_scale, tf_x, tf_y;
uniform float alpha_w, alpha_h;

float roundBox(vec2 p, vec2 halfSize, float r)
{
    r = clamp(r, 0.0, min(halfSize.x, halfSize.y));
    vec2 q = abs(p) - halfSize + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void main()
{
    vec2 res = vec2(adsk_result_w, adsk_result_h);
    // global transform: the whole shape (corners, cutouts, inset) is drawn in a
    // scaled space, so every radius shrinks in proportion with the frame
    float s = max(tf_scale * 0.01, 0.0001);
    vec2 off = vec2(tf_x, tf_y) * 0.01 * res;
    vec2 p = (gl_FragCoord.xy - 0.5 * res - off) / s;
    float unit = min(res.x, res.y) * 0.01;   // 1% of the short side

    // final step: resize only the rectangle. Radii and cutouts keep their size,
    // so corners stay circular and the front is never stretched.
    vec2 sc = max(vec2(alpha_w, alpha_h) * 0.01, 0.0001);
    float d = roundBox(p, (0.5 * res - inset * unit) * sc, radius * unit);

    // turn coordinates so cutouts can sit on any edge
    vec2 q = p, size = res;
    if (top_edge == 1) { q = vec2(p.y, -p.x); size = res.yx; }
    else if (top_edge == 2) { q = vec2(-p.y, p.x); size = res.yx; }
    else if (top_edge == 3) { q = -p; }
    vec2 sq = (top_edge == 1 || top_edge == 2) ? sc.yx : sc;
    size *= sq;
    float top = 0.5 * size.y - inset * unit * sq.y;

    float cut = 1000000.0;
    if (use_hole) {
        float r = 0.5 * hole_size * unit;
        vec2 c = vec2(hole_x * 0.01 * size.x, top - hole_gap * unit - r);
        cut = min(cut, length(q - c) - r);
    }
    if (use_hole2) {
        float r = 0.5 * hole2_size * unit;
        vec2 c = vec2(hole2_x * 0.01 * size.x, top - hole2_gap * unit - r);
        cut = min(cut, length(q - c) - r);
    }
    if (use_notch) {
        // extends past the top so only the lower corners look rounded
        vec2 h = vec2(0.5 * notch_w, notch_h) * unit;
        cut = min(cut, roundBox(q - vec2(0.0, top), h, 0.5 * h.y));

        // concave shoulders where the notch meets the top edge
        float rf = min(notch_round * unit, 0.5 * h.y);
        if (rf > 0.0) {
            vec2 s = vec2(abs(q.x), q.y - top);       // mirrored left/right
            vec2 lo = vec2(h.x - 2.0, -rf), hi = vec2(h.x + rf, rf);
            vec2 b = abs(s - 0.5 * (lo + hi)) - 0.5 * (hi - lo);
            float box = length(max(b, 0.0)) + min(max(b.x, b.y), 0.0);
            float circle = length(s - vec2(h.x + rf, -rf));
            cut = min(cut, max(box, rf - circle));
        }
    }
    if (use_island) {
        vec2 h = 0.5 * vec2(island_w, island_h) * unit;
        vec2 c = vec2(0.0, top - island_gap * unit - h.y);
        cut = min(cut, roundBox(q - c, h, h.y));
    }
    d = max(d, -cut);
    d *= s;   // back to output pixels so softness stays pixel accurate

    float soft = 0.75 + softness;
    float a = 1.0 - smoothstep(-soft, soft, d);
    if (invert_matte) a = 1.0 - a;

    // front follows the same transform
    vec2 uv = p / res + 0.5;
    float inside = 1.0;
    if (edge_mode == 0) {                                       // black
        inside = step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0);
    } else if (edge_mode == 1) {                                // mirror edges
        uv = 1.0 - abs(mod(uv, 2.0) - 1.0);
    } else if (edge_mode == 3) {                                // repeat
        uv = fract(uv);
    }                                                           // 2 = repeat last (clamp)
    vec3 col = texture2D(front, clamp(uv, 0.5 / res, 1.0 - 0.5 / res)).rgb * inside;
    if (output_mode == 1) col *= a;
    else if (output_mode == 2) col = vec3(a);
    gl_FragColor = vec4(col, a);
}
