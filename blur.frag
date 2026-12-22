#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 stepSize;
};
layout(binding = 1) uniform sampler2D source;
// Symmetric 13-tap Gaussian (sigma 3). Linear sampling combines adjacent
// weights, so each axis costs seven reads and all channels share one footprint.
vec4 pairAt(float distanceInTexels) {
    vec2 delta = stepSize * distanceInTexels;
    return texture(source, qt_TexCoord0 + delta) + texture(source, qt_TexCoord0 - delta);
}
void main() {
    vec4 color = texture(source, qt_TexCoord0) * 0.13702282;
    color += pairAt(1.45843) * 0.23933732;
    color += pairAt(3.40398) * 0.13944030;
    color += pairAt(5.35181) * 0.05271096;
    fragColor = color * qt_Opacity;
}
