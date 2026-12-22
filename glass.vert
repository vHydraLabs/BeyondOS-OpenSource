#version 440
layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec2 uv;
layout(location = 1) out vec2 screen;
layout(location = 2) out vec2 texel;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 dims;
    float radius;
    float bend;
    vec4 tint;
    vec4 tintEnd;
    float shine;
    float press;
    vec2 touch;
    float zoom;
    float clearGlass;
    vec4 sampleArea;
    float haze;
    float wave;
    float waveAmp;
};
void main() {
    gl_Position = qt_Matrix * qt_Vertex;
    uv = qt_MultiTexCoord0;
    // Follow the item through scrolling, springs and nested transforms.
    screen = vec2(0.5) + vec2(0.5, -0.5) * gl_Position.xy / (gl_Position.w * max(0.5, zoom));
    texel = 0.5 * abs(vec2(qt_Matrix[0].x, qt_Matrix[1].y));
    if (sampleArea.z > 0.0) {
        screen = sampleArea.xy + uv * sampleArea.zw;
        texel = sampleArea.zw / max(dims, vec2(1.0));
    }
}
