#if USE_AMBIENT_MAP
    vec3 surfaceAtlas = texture2D(uAmbientMap, vTexCoord1).rgb;
    float stoneGrain = 0.0;
    if (uOpenPBRSpecular.w == 3.0) {
        // Triplanar blue noise stays continuous across UV1 seams. Use a
        // stationary tile with mip filtering, independent of the AAA frame.
        vec3 p = vStonePosition * uStoneFinish.z;
        vec3 samples = vec3(texture2D(uStoneNoise, p.yz).r,
                            texture2D(uStoneNoise, p.zx).g,
                            texture2D(uStoneNoise, p.xy).b);
        float noise = dot(samples - vec3_splat(0.5), vStoneWeights) / max(dot(vStoneWeights, vec3_splat(1.0)), 0.0001);
        float edge = smoothstep(0.52, 0.83, surfaceAtlas.g);
        stoneGrain = uStoneFinish.x * noise * (1.0 - 0.93 * edge);
        orm.g = clamp(orm.g * (1.0 - uStoneFinish.y * edge) + stoneGrain * 0.37, 0.12, 1.0);
    }
#endif
