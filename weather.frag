#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 dims;
    float phase;
    float kind;
    vec4 area;
};
layout(binding = 1) uniform sampler2D source;
layout(binding = 2) uniform sampler2D paper;
void main() {
    vec2 p = qt_TexCoord0 * dims;
    vec4 digits = texture(source, qt_TexCoord0);
    vec2 uv = qt_TexCoord0;
    vec2 delta = vec2(1.65) / max(dims, vec2(1.0));
    float below = texture(source, uv - vec2(0.0, delta.y)).a;
    if (digits.a < 0.002) {
        fragColor = vec4(0.0, 0.0, 0.0, below * 0.36 * qt_Opacity);
        return;
    }
    vec2 edge = vec2(texture(source, uv - vec2(delta.x,0)).a -
                     texture(source, uv + vec2(delta.x,0)).a,
                     below - texture(source, uv + vec2(0,delta.y)).a);
    vec2 refracted = area.xy + area.zw * (uv + edge * delta * 8.0);
    vec3 scene = texture(paper, clamp(refracted, 0.0, 1.0)).rgb;
    float light = 0.0;
    if (kind == 3.0) {
        float fog = sin(p.x * 0.029 + phase) + sin(p.y * 0.095 - phase * 0.65);
        light = smoothstep(-1.3, 1.8, fog);
    } else if (kind > 0.0) {
        bool snow = kind == 2.0;
        p.x += snow ? sin(p.y * 0.03 + phase) * 5.0 : p.y * 0.24;
        vec2 cell = snow ? vec2(12.0, 17.0) : vec2(7.0, 32.0);
        vec2 q = p / cell;
        float seed = fract(sin(floor(q.x) * 17.7) * 199.7);
        q.y -= phase * (0.57 + seed) * (snow ? 1.8 : 4.4);
        q.y += seed * 5.0;
        vec2 offset = (fract(q) - 0.5) * cell;
        offset.x += (seed - 0.5) * 3.0;
        offset.y *= snow ? 1.0 : 0.16;
        light = 1.0 - smoothstep(0.15, snow ? 2.2 : 1.45, length(offset));
    }
    float rim = dot(edge, vec2(-0.48,-0.8));
    float band = 1.0 - smoothstep(0.0,0.28,abs(uv.y + uv.x * 0.31 - 0.52));
    vec3 glass = mix(scene, vec3(1.0), 0.32 + 0.40 * band);
    glass = clamp(glass + rim * 0.42 + abs(rim) * 0.14 + light * 0.32, 0.0, 1.0);
    fragColor = vec4(glass * digits.a, digits.a) * qt_Opacity;
}
