shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
// Light that shows in the haze on its way down from a lamp. It is a hollow
// cone, bright where one looks through its middle and gone at its rim.

#include "shown.gdshaderinc"

uniform vec3 color = vec3(1.0);

void fragment() {
	// A smoothed edge can lie a little outside of the cone.
	float down = clamp(UV.y, 0.0, 1.0);
	float middle = pow(min(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.0), 2.2);
	ALBEDO = shown(color * middle * pow(1.0 - down, 1.5) * smoothstep(0.0, 0.03, down));
}
