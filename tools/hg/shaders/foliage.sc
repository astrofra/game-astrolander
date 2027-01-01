// Current and previous simulation times, sway per metre, local growth axis (Y or Z).
uniform vec4 uFoliageMotion;

vec4 FoliageWorld(mat4 model, vec4 position, float seconds) {
    vec4 world = mul(model, position);
    if (uFoliageMotion.z > 0.0) {
        float aquatic = uFoliageMotion.w;
        vec3 up = vec3(0.0, 1.0 - aquatic, aquatic);
        float h = max(0.0, dot(position.xyz, up));
        // Ease the bend in above the pivot. Keep buried vertices stationary.
        float flex = h * smoothstep(0.0, 1.6, h);
        vec3 axis = mul(model, vec4(up, 0.0)).xyz;
        float phase = dot(GetT(model), vec3(0.23, 0.071, 0.17));
        float t = seconds * mix(1.7, 1.1, aquatic);
        float sway = 0.76 * sin(t + phase - 0.22 * h)
                   + 0.24 * sin(2.3 * t + 1.7 * phase + 0.57 * world.x - 0.43 * h);
        // Keep the displacement in the flight plane, including rotated plants.
        world.xy += vec2(axis.y, -axis.x) * (flex * uFoliageMotion.z * sway);
    }
    return world;
}
