shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// The piano in any other finish than black. What is reflected stays as it is,
// and the color under it is lit by one more picture, which is black wherever
// there is no lacquer.

#include "baked.gdshaderinc"

uniform sampler2D play : filter_linear_mipmap;
uniform sampler2D menu : filter_linear_mipmap;
uniform sampler2D coat : filter_linear_mipmap;
uniform sampler2D grain : filter_linear_mipmap;
uniform vec3 dark = vec3(0.0);
uniform vec3 pale = vec3(0.0);

void fragment() {
	vec4 t;
	if (view <= 0.0) {
		t = texture(play, UV);
	} else if (view >= 1.0) {
		t = texture(menu, UV);
	} else {
		t = mix(texture(play, UV), texture(menu, UV), view);
	}
	ALBEDO = shown(lit(t) + lit(texture(coat, UV)) * mix(dark, pale, texture(grain, UV).r));
}
