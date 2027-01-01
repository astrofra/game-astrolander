$input vTexCoord0, v_viewRay

// HARFANG(R) Copyright (C) 2022 Emmanuel Julien, NWNC HARFANG. Released under GPL/LGPL/Commercial Licence, see licence.txt for details.
#include <forward_pipeline.sh>

SAMPLER2D(u_color, 0);
SAMPLER2D(u_attr0, 1);
SAMPLER2D(u_attr1, 2);
SAMPLER2D(u_noise, 3);
SAMPLERCUBE(u_probe, 4);
SAMPLER2D(u_depthTex, 5);           // input: minimum depth pyramid

#define sample_count uAAAParams[1].z

#define uv_ratio vec2_splat(uAAAParams[0].y)

#include <aaa_utils.sh>
#include <hiz_trace.sh>

// Return premultiplied screen radiance and confidence. OpenPBR provides the
// roughness-filtered environment for every ray that misses or hits a back face.
void main() {
    vec2 uv = GetAttributeTexCoord(vTexCoord0, vec2(textureSize(u_attr0, 0).xy));
    vec4 attr = texture2D(u_attr0, uv);
    if (dot(attr.xyz, attr.xyz) < 0.5) {
        gl_FragColor = vec4_splat(0.0);
        return;
    }
    vec3 n = normalize(attr.xyz);
    vec3 origin = GetRayOrigin(uMainProjection, v_viewRay, attr.w);
    vec3 ray = reflect(normalize(origin), n);
    vec3 axis = abs(ray.z) < 0.98 ? vec3(0,0,1) : vec3(0,1,0);
    vec3 right = normalize(cross(ray, axis));
    vec3 up = cross(ray, right);
    float rough = pow(saturate(texture2D(u_attr1, uv).z), 2.5);
    vec4 noise = texture2D(u_noise, mod(gl_FragCoord.xy, vec2_splat(64.0)) / 64.0);
    vec4 sum = vec4_splat(0.0);
    for (int i = 0; i < int(sample_count); ++i) {
        float spread = rough * (float(i) + noise.y) / sample_count;
        for (int j = 0; j < int(sample_count); ++j) {
            float angle = (float(j) + noise.w) * (2.0 * 3.141592 / sample_count);
            vec3 dir = normalize(ray + spread * (right * cos(angle) + up * sin(angle)));
            if (dot(n, dir) <= 0.0)
                continue;
            vec2 pixel;
            vec3 hitPoint;
            float weight = TraceScreenRay(origin + n * 0.045, dir, uMainProjection, 4.0, 192, pixel, hitPoint);
            if (weight <= 0.0)
                continue;
            vec4 hit = texelFetch(u_attr0, ivec2(pixel), 0);
            if (dot(hit.xyz, dir) >= 0.0 || hitPoint.z > ComputeRayLogDepth(uMainProjection, hitPoint))
                continue;
            vec2 hitUV = pixel * uv_ratio / uResolution.xy;
            vec2 velocity = texelFetch(u_attr1, ivec2(pixel * uv_ratio), 0).xy;
#if !BGFX_SHADER_LANGUAGE_GLSL
            velocity.y = -velocity.y;
#endif
            vec2 prevUV = hitUV - 0.5 * velocity;
            if (any(lessThan(prevUV, vec2_splat(0.0))) || any(greaterThan(prevUV, vec2_splat(1.0))))
                continue;
            vec3 radiance = texture2DLod(u_color, prevUV, 0.0).rgb;
            sum += weight * vec4(clamp(radiance, vec3_splat(0.0), vec3_splat(8.0)), 1.0);
        }
    }
    gl_FragColor = sum / (sample_count * sample_count);
}
