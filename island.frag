#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 dims;
    float head;
    float tail;
    float span;
    vec4 ink;
};
float capsule(vec2 p, float w, float r) {
    p.x = max(0.0, abs(p.x) - w);
    return length(p) - r;
}
void main() {
    vec2 point = (qt_TexCoord0 - vec2(0.0, 0.5)) * dims;
    float r = dims.y * 0.5 - 1.0;
    float w = max(1.0, span * 0.5 - r);
    float pull = min(abs(head - tail) / span, 1.0);
    float a = capsule(point - vec2(head, 0), w, r * (1.0 - 0.13 * pull));
    float b = capsule(point - vec2(tail, 0), w, r * (0.72 - 0.2 * pull));
    float k = r * (0.24 + pull);
    float h = max(k - abs(a - b), 0.0) / k;
    float d = min(a, b) - 0.25 * h * h * k;
    float rim = 1.0 - smoothstep(0.0, 1.4, abs(d));
    vec3 gloss = vec3(0.24 * rim + 0.10 * (1.0 - qt_TexCoord0.y));
    fragColor = vec4(ink.rgb + gloss, 1.0) * (qt_Opacity * clamp(0.5 - d, 0.0, 1.0));
}
