shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
// Light that shows in the haze on its way down from a lamp. It is a hollow
// cone, bright where one looks through its middle and gone at its rim.

#include "shown.gdshaderinc"

uniform vec3 color = vec3(1.0);

void fragment() {
	float middle = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 2.2);
	ALBEDO = shown(color * middle * pow(1.0 - UV.y, 1.5) * smoothstep(0.0, 0.03, UV.y));
}
