#version 440

// Rounded slanted card from an exact signed distance field
// Build: qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o slanted-card.frag.qsb slanted-card.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float pad;
    float bodyWidth;
    float cardHeight;
    float skew;
    float cornerRadius;
    float outlineWidth;
    float outlineOpacity;
    float shadowStrength;
    vec2 effectSize;
    vec4 outlineColor;
};

layout(binding = 1) uniform sampler2D source;

float segmentDistance(vec2 p, vec2 a, vec2 b) {
    vec2 e = b - a;
    vec2 w = p - a;
    vec2 c = w - e * clamp(dot(w, e) / max(dot(e, e), 1e-5), 0.0, 1.0);
    return length(c);
}

void main() {
    vec2 p = qt_TexCoord0 * effectSize - vec2(pad);
    float H = max(cardHeight, 1.0);
    float B = max(bodyWidth, 0.0);
    float S = max(skew, 0.0);
    float k = S / H;
    float L = sqrt(1.0 + k * k);
    float rr = clamp(cornerRadius, 0.0, min(H * 0.5 - 0.5, B / (2.0 * L) - 0.5));
    rr = max(rr, 0.0);

    // Inner sharp parallelogram, inset by the corner radius
    vec2 tl = vec2(S + rr * (L - k), rr);
    vec2 tr = vec2(S + B - rr * (L + k), rr);
    vec2 br = vec2(B - rr * (L - k), H - rr);
    vec2 bl = vec2(rr * (L + k), H - rr);

    float hL = (p.x + k * p.y - (S + rr * L)) / L;
    float hR = (S + B - rr * L - p.x - k * p.y) / L;
    float hT = p.y - rr;
    float hB = (H - rr) - p.y;
    float inside = min(min(hL, hR), min(hT, hB));
    float sdInner;
    if (inside >= 0.0) {
        sdInner = -inside;
    } else {
        float d0 = segmentDistance(p, tl, tr);
        float d1 = segmentDistance(p, tr, br);
        float d2 = segmentDistance(p, br, bl);
        float d3 = segmentDistance(p, bl, tl);
        sdInner = min(min(d0, d1), min(d2, d3));
    }
    float d = sdInner - rr;

    float fw = max(fwidth(d), 0.0001);
    float cov = clamp(0.5 - d / fw, 0.0, 1.0);
    float inner = clamp(0.5 - (d + outlineWidth) / fw, 0.0, 1.0);
    float band = max(cov - inner, 0.0);
    float oa = clamp(band * outlineOpacity, 0.0, 1.0);

    vec2 uv = clamp(p / vec2(B + S, H), 0.0, 1.0);
    vec4 src = texture(source, uv);
    vec3 srcRgb = src.a > 0.001 ? src.rgb / src.a : src.rgb;
    vec3 col = mix(srcRgb, outlineColor.rgb, oa);

    float shadowRange = max(pad - 1.5, 1.0);
    float sh = shadowStrength * pow(clamp(1.0 - max(d, 0.0) / shadowRange, 0.0, 1.0), 2.0);
    float alpha = cov + sh * (1.0 - cov);
    fragColor = vec4(col * cov, alpha) * qt_Opacity;
}
