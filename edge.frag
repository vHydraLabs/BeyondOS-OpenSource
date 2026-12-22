#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 surface;
    float flip;
    vec2 stepSize;
};
layout(binding = 1) uniform sampler2D source;

// Compact 5x5 low-pass filter using bilinear pairs.
vec4 blurStrip(vec2 pos, vec2 d) {
    vec2 x = vec2(d.x, 0.0);
    vec2 y = vec2(0.0, d.y);
    vec4 color = 4.0 * texture(source, pos);
    color += 2.0 * (texture(source, pos+x) + texture(source, pos-x)
                  + texture(source, pos+y) + texture(source, pos-y));
    color += texture(source, pos+x+y) + texture(source, pos-x-y)
           + texture(source, pos-x+y) + texture(source, pos+x-y);
    return color * 0.0625;
}

void main() {
    vec2 uv = qt_TexCoord0;
    float edge = mix(1.0 - uv.y, uv.y, flip);
    // Sample the extra four rows on each side of the strip at the seam.
    uv.y = (uv.y + 4.0 * stepSize.y) / (1.0 + 8.0 * stepSize.y);
    vec2 d = vec2(stepSize.x, stepSize.y / (1.0 + 8.0 * stepSize.y));
    vec4 blur = blurStrip(uv, d * (1.35 * edge));
    vec3 color = blur.rgb + surface.rgb * (1.0 - blur.a);
    float opacity = smoothstep(0.0, 0.85, edge) * qt_Opacity;
    // Premultiplied output: keep the real alpha so a transparent surface stays transparent, not black.
    float alpha = blur.a + surface.a * (1.0 - blur.a);
    fragColor = vec4(mix(color, surface.rgb, smoothstep(0.28, 1.0, edge) * surface.a), alpha) * opacity;
}
