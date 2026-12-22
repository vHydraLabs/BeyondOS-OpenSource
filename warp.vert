#version 440
layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec2 qt_TexCoord0;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;
    float radius;
    vec2 lag;       // px que se atrasan los bordes respecto del centro (gelatina)
    float genie;    // 0..1 cuánto se succiona hacia «target»
    vec2 target;    // punto destino, en coordenadas del elemento
    float ripple;   // amplitud de la ondulación líquida, px
    float phase;
};
void main() {
    qt_TexCoord0 = qt_MultiTexCoord0;
    vec2 uv = qt_MultiTexCoord0;
    vec4 v = qt_Vertex;
    vec2 c = uv - 0.5;
    float edge = dot(c, c) * 2.0;
    v.xy -= lag * edge;
    v.x += sin(uv.y * 9.0 + phase) * ripple * (1.0 - abs(c.x));
    v.y += sin(uv.x * 7.0 + phase * 1.3) * ripple * 0.6;
    if (genie > 0.0) {
        // Las filas más cercanas al destino se van primero y se afinan antes de caer.
        float toward = target.y >= size.y * 0.5 ? uv.y : 1.0 - uv.y;
        float squeeze = smoothstep(0.0, 1.0, clamp(genie * 2.0 - (1.0 - toward), 0.0, 1.0));
        float fall = smoothstep(0.0, 1.0, clamp(genie * 1.7 - (1.0 - toward) * 0.7, 0.0, 1.0));
        v.x = mix(v.x, target.x + (v.x - size.x * 0.5) * 0.08, squeeze);
        v.y = mix(v.y, target.y, fall);
    }
    gl_Position = qt_Matrix * v;
}
