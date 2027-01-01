$input a_position, a_normal, a_texcoord0, a_texcoord1, a_texcoord2, a_tangent, a_bitangent, a_indices, a_weight
$output vWorldPos, vNormal, vStonePosition, vStoneWeights, vStoneEdge, vTexCoord0, vTexCoord1, vTangent, vBinormal, vLinearShadowCoord0, vLinearShadowCoord1, vLinearShadowCoord2, vLinearShadowCoord3, vSpotShadowCoord, vProjPos, vPrevProjPos

// HARFANG(R). Released under GPL/LGPL/Commercial Licence, see licence.txt for details.
#include <forward_pipeline.sh>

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

void main() {
#if DEPTH_ONLY == 1 && USE_BASE_COLOR_OPACITY_MAP
    vTexCoord0 = a_texcoord0;
#endif
	vec4 position = vec4(a_position, 1.0);
#if ENABLE_SKINNING
	ivec4 bones = ivec4(a_indices * 256.0);
	mat4 model = u_model[bones.x] * a_weight.x + u_model[bones.y] * a_weight.y
		+ u_model[bones.z] * a_weight.z + u_model[bones.w] * a_weight.w;
#else
	mat4 model = u_model[0];
#endif
	vec4 world = FoliageWorld(model, position, uFoliageMotion.x);
	gl_Position = mul(u_viewProj, world);

#if DEPTH_ONLY != 1
	vWorldPos = world.xyz;
	// Cofactors transform normals correctly under non-uniform scale.
	vec3 x = mul(model, vec4(1.0, 0.0, 0.0, 0.0)).xyz;
	vec3 y = mul(model, vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	vec3 z = mul(model, vec4(0.0, 0.0, 1.0, 0.0)).xyz;
	vec3 n = a_normal * 2.0 - 1.0;
	vec3 normal = normalize(n.x * cross(y, z) + n.y * cross(z, x) + n.z * cross(x, y));
	vNormal = dot(x, cross(y, z)) < 0.0 ? -normal : normal;
#if USE_NORMAL_MAP
	vTangent = mul(model, vec4(a_tangent * 2.0 - 1.0, 0.0)).xyz;
	vBinormal = mul(model, vec4(a_bitangent * 2.0 - 1.0, 0.0)).xyz;
#endif
#if USE_BASE_COLOR_OPACITY_MAP || USE_OCCLUSION_ROUGHNESS_METALNESS_MAP || USE_NORMAL_MAP || USE_SELF_MAP
	vTexCoord0 = a_texcoord0;
#endif
#if USE_AMBIENT_MAP
	vTexCoord1 = a_texcoord1;
    // Scale object coordinates to metres. Moving platforms carry the grain with them.
    vStonePosition = a_position * vec3(length(x), length(y), length(z));
    vStoneWeights = (n*n) * (n*n);
    // UV2 holds the triangle corner index and tagged convex edge bits.
    // Inactive edges get a constant coordinate with zero derivatives.
    vec3 corner = 1.0 - step(vec3_splat(0.5), abs(vec3_splat(a_texcoord2.x) - vec3(0.0, 1.0, 2.0)));
    vec3 mask = mod(floor(max(a_texcoord2.y - 8.0, 0.0) / vec3(1.0, 2.0, 4.0)), vec3_splat(2.0));
    vStoneEdge = mix(vec3_splat(1.0), corner, mask);
#endif

#if SLOT0_SHADOWS || SLOT1_SHADOWS
	vec4 receiver = vec4(world.xyz + 0.01 * vNormal, 1.0);
#endif
#if SLOT0_SHADOWS
	vLinearShadowCoord0 = mul(uLinearShadowMatrix[0], receiver);
	vLinearShadowCoord1 = mul(uLinearShadowMatrix[1], receiver);
	vLinearShadowCoord2 = mul(uLinearShadowMatrix[2], receiver);
	vLinearShadowCoord3 = mul(uLinearShadowMatrix[3], receiver);
#endif
#if SLOT1_SHADOWS
	vSpotShadowCoord = mul(uSpotShadowMatrix, receiver);
#endif
#if FORWARD_PIPELINE_AAA_PREPASS
#if ENABLE_SKINNING
	mat4 previous = uPreviousModel[bones.x] * a_weight.x + uPreviousModel[bones.y] * a_weight.y
		+ uPreviousModel[bones.z] * a_weight.z + uPreviousModel[bones.w] * a_weight.w;
#else
	mat4 previous = uPreviousModel[0];
#endif
	vProjPos = mul(uViewProjUnjittered, world);
	vPrevProjPos = mul(uPreviousViewProjection, FoliageWorld(previous, position, uFoliageMotion.y));
#endif
#endif
}
