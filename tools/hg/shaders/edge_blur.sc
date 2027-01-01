// The inner flight area stays sharp. Bias opposite sides of the same
// circular kernel towards red and blue for a small radial lens shift.
vec2 p = v_texcoord0 * 2.0 - 1.0;
float edge = smoothstep(0.56, 1.35, length(p));
if (edge > 0.0 && uCompositingParams[1].y > 0.0) {
    vec2 radius = vec2_splat(uCompositingParams[1].y * edge) / uResolution.xy;
    vec2 radial = normalize(p * uResolution.xy);
    float dispersion = clamp(uCompositingParams[1].z, 0.0, 1.0);
    vec3 sum = texture2D(u_color, v_texcoord0).rgb;
    float weight = 1.0;
    // Sample both sides of each radius to keep the image centre and
    // neutral colours stationary. Pair weights always sum to two.
    for (int i = 0; i < 10; ++i) {
        float r2 = (float(i) + 0.5) * 0.1;
        float angle = float(i) * 2.39996323;
        vec2 tap = sqrt(r2) * vec2(cos(angle), sin(angle));
        float shift = dot(tap, radial) * dispersion;
        vec3 a = texture2D(u_color, v_texcoord0 + tap * radius).rgb;
        vec3 b = texture2D(u_color, v_texcoord0 - tap * radius).rgb;
        float w = 1.0 - 0.65 * r2;
        sum += w * (a + b + (a - b) * vec3(shift, 0.0, -shift));
        weight += 2.0 * w;
    }
    color = mix(color, ApplyToneMapping(sum / weight, uAAAParams[1].x), 0.96 * edge);
}
