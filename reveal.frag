#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;
    vec2 center;
    float progress;
    float dots;
    vec4 rim;
};
layout(binding = 1) uniform sampler2D source;
// La imagen vieja se abre desde «center» y deja ver lo nuevo. Con dots > 0 el hueco
// avanza como una matriz de puntos (estilo Nothing).
void main() {
    vec2 p = qt_TexCoord0 * size;
    float far = length(max(center, size - center)) + 8.0;
    float radius = progress * (far + 60.0);
    float d = distance(p, center) - radius;
    float keep = smoothstep(-1.5, 1.5, d);
    if (dots > 0.0) {
        float cell = 16.0;
        vec2 grid = (floor(p / cell) + 0.5) * cell;
        float amount = clamp((radius - distance(grid, center)) / 110.0, 0.0, 1.0);
        keep = smoothstep(-1.0, 1.0, distance(p, grid) - amount * cell * 0.75);
    }
    float glow = exp(-(d * d) / 900.0) * (1.0 - progress) * step(0.001, progress);
    vec4 color = texture(source, qt_TexCoord0) * keep;
    color.rgb += rim.rgb * glow * 0.9;
    color.a = clamp(color.a + glow * 0.9, 0.0, 1.0);
    fragColor = color * qt_Opacity;
}
