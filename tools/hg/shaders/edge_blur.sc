// Four bilinear taps at the periphery, with an untouched centre.
vec2 p = v_texcoord0 * 2.0 - 1.0;
float edge = smoothstep(0.65, 1.38, length(p));
if (edge > 0.0 && uCompositingParams[1].y > 0.0) {
    vec2 d = vec2_splat(uCompositingParams[1].y * edge) / uResolution.xy;
    vec3 ring = texture2D(u_color, v_texcoord0 + d).rgb
              + texture2D(u_color, v_texcoord0 - d).rgb
              + texture2D(u_color, v_texcoord0 + vec2(d.x, -d.y)).rgb
              + texture2D(u_color, v_texcoord0 + vec2(-d.x, d.y)).rgb;
    color = mix(color, ring * 0.25, edge * 0.74);
}
