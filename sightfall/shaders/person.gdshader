shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// The performer's skin and eyes. The hall's light on them is worked out in
// Blender without the color, so that the skin can have any tone here.

#include "baked.gdshaderinc"
#include "edge_light.gdshaderinc"

uniform sampler2D base : filter_linear_mipmap_anisotropic; // as a square root
uniform sampler2D light : filter_linear_mipmap;
uniform vec3 skin = vec3(1.0);

varying vec4 marks; // r is 1 on skin, g is how much it shines, b is a hat's shadow

void vertex() {
	marks = COLOR;
	FIND_EDGES
}

void fragment() {
	vec3 c = texture(base, UV).rgb;
	c *= c * mix(vec3(1.0), skin, marks.r);
	vec4 t = texture(light, UV);
	// Light goes a little way into skin and comes back red: where a shadow
	// begins there is a warm seam instead of a grey one.
	vec4 wide = textureLod(light, UV, 4.5);
	vec3 l = mix(lit(t), max(lit(t), lit(wide) * vec3(1.0, 0.72, 0.60)), vec3(0.42, 0.20, 0.14) * marks.r);
	l *= 1.0 - 0.62 * marks.b;
	vec3 edge = edge_light(c, 0.5) * (1.0 - marks.b);
	ALBEDO = shown(FRONT_FACING ? l * (c + shine(marks.g)) + edge : l * c * 0.35);
}
