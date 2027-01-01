$input v_texcoord0
#include <bgfx_shader.sh>

uniform vec4 u_color;
uniform vec4 u_mode;
SAMPLER2D(u_tex, 0);

void main() {
	vec4 texel = texture2D(u_tex, v_texcoord0);
	if (u_mode.x == 2.0) {
		vec2 p = v_texcoord0 - vec2_splat(0.5);
		float y = abs(p.y);
		float edge = max(p.x + 1.1 * y - 0.46, -p.x - 0.12 - 0.58 * y);
		gl_FragColor = vec4(u_color.rgb, u_color.a * (1.0 - smoothstep(-0.02, 0.02, edge)));
	} else {
		gl_FragColor = mix(texel, vec4_splat(1.0), u_mode.x) * u_color;
	}
}
