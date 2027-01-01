#if USE_AMBIENT_MAP
    vec3 surfaceAtlas = texture2D(uAmbientMap, vTexCoord1).rgb;
    float stoneGrain = 0.0;
    if (uOpenPBRSpecular.w == 3.0) {
        // Convert barycentric coordinates to pixel distances. Keep a single
        // flat facet along the closest convex edge, even as the camera zooms.
        vec3 sx = dFdx(vStoneEdge);
        vec3 sy = dFdy(vStoneEdge);
        vec3 pixels = vStoneEdge / max(sqrt(sx*sx + sy*sy), vec3_splat(1e-7));
        float nearest = min(pixels.x, min(pixels.y, pixels.z));
        vec3 axis = nearest == pixels.x ? vec3(1,0,0) : (nearest == pixels.y ? vec3(0,1,0) : vec3(0,0,1));
        vec3 dx = dFdx(vWorldPos);
        vec3 dy = dFdy(vWorldPos);
        vec3 tangent = cross(dy, N) * dot(axis, sx) + cross(N, dx) * dot(axis, sy);
        tangent *= -sign(dot(dx, cross(dy, N)));
        tangent /= max(length(tangent), 1e-8);
        float bevel = 1.0 - smoothstep(1.3, 2.3, nearest);
        float angle = clamp(uStoneFinish.w, 0.0, 60.0) * 0.017453293;
        if (floor(uOpenPBRSpecularColor.w) != 10.0)
            N = normalize(N + tangent * (tan(angle) * bevel));
        // Triplanar blue noise stays continuous across UV1 seams. Use a
        // stationary tile with mip filtering, independent of the AAA frame.
        vec3 p = vStonePosition * uStoneFinish.z;
        vec3 samples = vec3(texture2D(uStoneNoise, p.yz).r,
                            texture2D(uStoneNoise, p.zx).g,
                            texture2D(uStoneNoise, p.xy).b);
        float noise = dot(samples - vec3_splat(0.5), vStoneWeights) / max(dot(vStoneWeights, vec3_splat(1.0)), 0.0001);
        float edge = smoothstep(0.52, 0.83, surfaceAtlas.g);
        if (floor(uOpenPBRSpecularColor.w) == 11.0) noise = 0.0;
        stoneGrain = uStoneFinish.x * noise * (1.0 - 0.93 * edge);
        orm.g = clamp(orm.g * (1.0 - uStoneFinish.y * edge) + stoneGrain * 0.37, 0.12, 1.0);
    }
#endif
