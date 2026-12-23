shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Strands are cut out by the texture's alpha, so the fire's light is in the
// corners of the mesh.

#include "baked.gdshaderinc"

uniform sampler2D play : filter_linear_mipmap;
uniform sampler2D menu : filter_linear_mipmap;

varying vec3 warm;

void vertex() {
	vec3 f = mix(COLOR.rgb, CUSTOM0.rgb, view);
	warm = f * f * 4.0;
}

void fragment() {
	vec4 t = view <= 0.0 ? texture(play, UV) : texture(menu, UV);
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	ALBEDO = shown(t.rgb * t.rgb * 4.0 * lamps + warm * flame);
}
