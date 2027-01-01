// One blue noise texel per output pixel. The AAA pipeline advances the
// frame. Alternate independent channels to break up the 64-pixel repeat.
if (uCompositingParams[1].x > 0.0) {
    vec2 pixel = floor(gl_FragCoord.xy);
    vec4 noise = texelFetch(uNoiseMap, ivec2(mod(pixel, vec2_splat(64.0))), 0);
    vec2 tile = mod(floor(pixel / 64.0), vec2_splat(2.0));
    vec2 row = mix(noise.xy, noise.zw, tile.y);
    float grain = mix(row.x, row.y, tile.x) - 0.5;
    color = saturate(color + vec3_splat(grain * uCompositingParams[1].x));
}
