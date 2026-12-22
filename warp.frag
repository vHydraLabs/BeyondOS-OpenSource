#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;
    float radius;
    vec2 lag;
    float genie;
    vec2 target;
    float ripple;
    float phase;
};
layout(binding = 1) uniform sampler2D source;
// Misma máscara redondeada que roundcard.frag, aplicada a la malla deformada.
void main() {
    vec2 p = (qt_TexCoord0 - 0.5) * size;
    vec2 q = abs(p) - (size * 0.5 - vec2(radius));
    float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
    float alpha = 1.0 - smoothstep(-1.0, 0.5, d);
    fragColor = texture(source, qt_TexCoord0) * (alpha * qt_Opacity);
}
