#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;
    vec4 a;        // x, y del centro, semiancho, semialto
    vec4 b;
    float fuse;    // distancia de fusión, px
    vec4 ink;
};
// Dos formas redondeadas que se funden como gotas: la cápsula de avisos y su origen.
float box(vec2 p, vec4 s) {
    float r = min(s.z, s.w);
    vec2 q = abs(p - s.xy) - s.zw + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}
void main() {
    vec2 p = qt_TexCoord0 * size;
    float da = box(p, a), db = box(p, b);
    float k = max(fuse, 0.001);
    float h = max(k - abs(da - db), 0.0) / k;
    float d = min(da, db) - h * h * k * 0.25;
    float cover = clamp(0.5 - d, 0.0, 1.0);
    float rim = 1.0 - smoothstep(0.0, 1.6, abs(d + 0.8));
    vec3 color = ink.rgb + vec3(0.22 * rim * (1.0 - qt_TexCoord0.y * 0.6));
    fragColor = vec4(color, ink.a) * (cover * qt_Opacity);
}
