#version 440
layout(location = 0) in vec2 uv;
layout(location = 1) in vec2 screen;
layout(location = 2) in vec2 texel;
layout(location = 0) out vec4 fragColor;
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
    vec4 wash = mix(tint, tintEnd, uv.y);
    if (radius <= 0.0 && shine <= 0.0 && haze <= 0.0) {
        fragColor = wash * qt_Opacity;
        if (clearGlass < 0.5 && wash.a < 1.0)
            fragColor += vec4(texture(source, screen).rgb, 1.0) * ((1.0 - wash.a) * qt_Opacity);
        return;
    }
    vec2 halfSize = dims * 0.5;
    vec2 p = (uv - 0.5) * dims;
    float limit = min(halfSize.x, halfSize.y);
    float r = min(radius, limit);
    vec2 q = abs(p) - halfSize + r;
    vec2 m = max(q, 0.0);
    // Exact circular corner so it matches the rim and shadow shapes.
    float len = length(m);
    float d = len + min(max(q.x, q.y), 0.0) - r;
    vec2 n = len > 0.0 ? m / len :
             (q.x > q.y ? vec2(1.0, 0.0) : vec2(0.0, 1.0));
    n *= sign(p);
    float bevel = clamp(limit * 0.54, 5.0, 25.0);
    float edge = clamp(1.0 + d / bevel, 0.0, 1.0);
    // A rounded lens magnifies its centre slightly. Rays bend much more
    // near grazing angles. A small touch displacement follows the finger.
    // Bound the derivative at grazing angles so the rim cannot magnify a single texel into a streak.
    float slope = (1.0 - sqrt(max(0.16, 1.0 - 0.84 * edge * edge))) / 0.6;
    vec2 pressure = (touch - uv) * (press * 0.24 * bevel);
    vec2 offset = (n * slope * bevel * 1.10 + p * 0.035 + pressure) * bend * texel;
    vec3 color = vec3(0.0);
    if (clearGlass < 0.5 && wash.a < 1.0) {
        vec2 pos = screen - offset;
        if (haze > 0.0) {
            if (radius <= 0.0) {
                color = blurStrip(pos, texel * 1.35).rgb;
            } else {
                // A wider, prefiltered footprint keeps text moving underneath
                // from competing with the foreground label.
                vec2 d = texel * 1.85;
                vec2 s = vec2(d.x, -d.y);
                color = 0.25 * (texture(source, pos + d, haze).rgb + texture(source, pos - d, haze).rgb
                              + texture(source, pos + s, haze).rgb + texture(source, pos - s, haze).rgb);
            }
        } else {
            color = texture(source, pos).rgb;
        }
    }
    // Qt passes premultiplied color uniforms.
    color = color * (1.0 - wash.a) + wash.rgb;
    // Opposing catches of light along the curved rim, with a fine inner
    // shadow. Keep the material neutral even over saturated content.
    vec2 lightDir = normalize(vec2(-0.57, -0.82) + press * (touch - 0.5));
    float spec = dot(n, lightDir);
    float rim = 1.0 - smoothstep(0.2, 1.35, -d);
    float catchLight = spec * spec;
    float side = clamp(0.5 + dot(uv - 0.5, lightDir), 0.0, 1.0);
    float gloss = 0.065 * side * side;
    gloss += slope * (0.09 + 0.36 * catchLight) * (0.5 + abs(side - 0.5));
    gloss += rim * (0.13 + 0.77 * catchLight + 0.12 * spec);
    vec2 delta = (uv - touch) * dims / max(limit, 1.0);
    gloss += press * 0.2 / (1.0 + dot(delta, delta));
    float coverage = radius <= 0.0 ? 1.0 : clamp(0.5 - d, 0.0, 1.0);
    // Transparent lenses over the actual scene, without a second framebuffer.
    vec4 base = mix(vec4(color, 1.0), wash, clearGlass);
    base.rgb *= 1.0 - 0.42 * shine * edge * (1.0 - edge);
    float light = clamp(gloss * shine, 0.0, 1.0);
    // Onda de toque: un anillo de luz que sale desde el dedo y recorre el cristal.
    if (waveAmp > 0.0 && wave > 0.0 && wave < 1.0) {
        float reach = length(dims) * 1.05;
        float dist = length((uv - touch) * dims);
        float band = max(10.0, limit * 0.42);
        float ring = (dist - wave * reach) / band;
        float fill = (1.0 - smoothstep(wave * reach - band, wave * reach, dist)) * 0.10;
        light = clamp(light + (exp(-ring * ring) * 0.55 + fill) * (1.0 - wave) * waveAmp, 0.0, 1.0);
    }
    fragColor = vec4(base.rgb + light, base.a + (1.0 - base.a) * light) * (qt_Opacity * coverage);
}
