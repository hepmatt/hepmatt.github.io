shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// For small things, such as strings and pins: the light is kept in the corners
// of the mesh.

#include "baked.gdshaderinc"

varying vec3 light;

void vertex() {
	light = shown(lit(mix(COLOR, CUSTOM0, view)));
}

void fragment() {
	ALBEDO = light;
}
