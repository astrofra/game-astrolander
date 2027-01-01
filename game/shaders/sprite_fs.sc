$input v_texcoord0
#include <bgfx_shader.sh>

uniform vec4 u_color;
uniform vec4 u_mode;
SAMPLER2D(u_tex, 0);

void main() {
	vec4 texel = texture2D(u_tex, v_texcoord0);
	gl_FragColor = mix(texel, vec4_splat(1.0), u_mode.x) * u_color;
}
