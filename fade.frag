#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float topAmt;
    float botAmt;
    float band;   // fade length as a fraction of the height
};
layout(binding = 1) uniform sampler2D source;

void main() {
    vec2 uv = qt_TexCoord0;
    float t = mix(1.0, smoothstep(0.0, band, uv.y), topAmt);
    float b = mix(1.0, smoothstep(0.0, band, 1.0 - uv.y), botAmt);
    fragColor = texture(source, uv) * (t * b * qt_Opacity);
}
