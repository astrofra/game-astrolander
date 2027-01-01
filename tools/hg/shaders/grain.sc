// Screen-space monochrome noise in display space, after gamma and vignette.
vec2 pixel = floor(gl_FragCoord.xy) + uCompositingParams[1].z * vec2(5.588, 3.173);
float grain = fract(52.982 * fract(dot(pixel, vec2(0.06711056, 0.00583715)))) - 0.5;
color = saturate(color + vec3_splat(grain * uCompositingParams[1].x));
