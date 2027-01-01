#if USE_AMBIENT_MAP
    vec3 surfaceAtlas = texture2D(uAmbientMap, vTexCoord1).rgb;
    float stoneGrain = 0.0;
    if (uOpenPBRSpecular.w == 3.0) {
        // Independent channels at two scales, fixed to the mesh and mip filtered.
        vec3 p = vStonePosition * uStoneFinish.z;
        vec3 fine = p * 2.5;
        vec3 w = vStoneWeights / max(dot(vStoneWeights, vec3_splat(1.0)), 0.0001);
        vec3 coarseNoise = texture2D(uStoneNoise, p.yz).rgb * w.x
                         + texture2D(uStoneNoise, p.zx).gbr * w.y
                         + texture2D(uStoneNoise, p.xy).brg * w.z;
        vec3 fineNoise = texture2D(uStoneNoise, fine.yz).gbr * w.x
                       + texture2D(uStoneNoise, fine.zx).brg * w.y
                       + texture2D(uStoneNoise, fine.xy).rgb * w.z;
        vec3 noise = mix(coarseNoise, fineNoise, 0.5) - vec3_splat(0.5);
        float strength = floor(uOpenPBRSpecularColor.w) == 11.0 ? 0.0 : uStoneFinish.x;

        // Convert barycentric coordinates to pixel distances. Keep a single
        // flat facet along the closest convex edge, even as the camera zooms.
        vec3 sx = dFdx(vStoneEdge);
        vec3 sy = dFdy(vStoneEdge);
        vec3 pixels = vStoneEdge / max(sqrt(sx*sx + sy*sy), vec3_splat(1e-7));
        float nearest = min(pixels.x, min(pixels.y, pixels.z));
        vec3 axis = nearest == pixels.x ? vec3(1,0,0) : (nearest == pixels.y ? vec3(0,1,0) : vec3(0,0,1));
        vec3 dx = dFdx(vWorldPos);
        vec3 dy = dFdy(vWorldPos);
        vec3 tx = cross(dy, N);
        vec3 ty = cross(N, dx);
        float det = dot(dx, tx);
        vec3 tangent = tx * dot(axis, sx) + ty * dot(axis, sy);
        tangent *= -sign(det);
        tangent /= max(length(tangent), 1e-8);
        // Vary the width before curvature attenuates the grain on polished edges.
        float width = 2.8 + clamp(4.0 * strength * noise.x, -0.75, 0.75);
        float bevel = 1.0 - smoothstep(width - 0.5, width + 0.5, nearest);
        float angle = clamp(uStoneFinish.w, 0.0, 60.0) * 0.017453293;
        if (floor(uOpenPBRSpecularColor.w) == 10.0 || angle == 0.0) bevel = 0.0;
        N = normalize(N + tangent * (tan(angle) * bevel));
        float edge = smoothstep(0.52, 0.83, surfaceAtlas.g);
        float finish = strength * (1.0 - 0.93 * edge);
        stoneGrain = finish * noise.x;
        // Project the local noise vector into the world-space tangent plane.
        // Both the AAA prepass and the colour pass see the same microrelief.
        vec3 slope = tx * dot(noise, dFdx(vStonePosition)) + ty * dot(noise, dFdy(vStonePosition));
        slope *= sign(det) / max(abs(det), 1e-8);
        // Polish the microrelief faster than the pigment. Even a low-resolution
        // curvature atlas cannot leave a noisy normal on the flat 45-degree facet.
        float relief = strength * (1.0 - edge) * (1.0 - edge) * (1.0 - bevel);
        if (floor(uOpenPBRSpecularColor.w) == 12.0) relief = 0.0;
        N = normalize(N + slope * (0.64 * relief));
        orm.g = clamp(orm.g * (1.0 - uStoneFinish.y * edge) + 0.95 * relief * noise.x, 0.12, 1.0);
    }
#endif
