shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

#include "baked.gdshaderinc"

uniform sampler2D play : filter_linear_mipmap_anisotropic;
uniform sampler2D menu : filter_linear_mipmap_anisotropic;

// For the floor: it is seen at a slant, which needs a finer reading of the
// picture. Everything else does without, to spare weak chips.

void fragment() {
	vec4 t;
	if (view <= 0.0) {
		t = texture(play, UV);
	} else if (view >= 1.0) {
		t = texture(menu, UV);
	} else {
		t = mix(texture(play, UV), texture(menu, UV), view);
	}
	ALBEDO = shown(lit(t));
}
