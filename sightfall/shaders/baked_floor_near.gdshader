shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// The floor around the player. Its picture has nobody and nothing standing on
// it. What an instrument and its player do to the light is a second, coarser
// picture for each instrument: the share that is left, half of it, as a square
// root.

#include "baked.gdshaderinc"

uniform sampler2D play : filter_linear_mipmap_anisotropic;
uniform sampler2D menu : filter_linear_mipmap_anisotropic;
uniform sampler2D shade_play : filter_linear_mipmap;
uniform sampler2D shade_menu : filter_linear_mipmap;

vec4 left(vec4 floor_, vec4 shade) {
	// Both are square roots, so that this is one too.
	return floor_ * shade * 1.41421;
}

void fragment() {
	vec4 t;
	if (view <= 0.0) {
		t = left(texture(play, UV), texture(shade_play, UV));
	} else if (view >= 1.0) {
		t = left(texture(menu, UV), texture(shade_menu, UV));
	} else {
		t = mix(left(texture(play, UV), texture(shade_play, UV)), left(texture(menu, UV), texture(shade_menu, UV)), view);
	}
	ALBEDO = shown(lit(t));
}
