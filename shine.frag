#version 440
// Luz suave que recorre el nombre durante el arranque.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float sweep;
};
layout(binding = 1) uniform sampler2D source;
void main()
{
    vec4 ink = texture(source, qt_TexCoord0);
    float d = qt_TexCoord0.x + (qt_TexCoord0.y - 0.5) * 0.14 - sweep;
    float light = exp(-d * d / 0.02);
    fragColor = vec4(ink.rgb * (0.6 + 0.4 * light), ink.a) * qt_Opacity;
}
