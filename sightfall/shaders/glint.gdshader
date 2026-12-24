shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_test_disabled, fog_disabled;
// A star of light on a cut stone, always turned to the camera.

#include "shown.gdshaderinc"

varying flat float strength;

void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * size, INV_VIEW_MATRIX[1] * size, INV_VIEW_MATRIX[2] * size, MODEL_MATRIX[3]);
	strength = COLOR.a;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float far = length(p);
	float rays = 0.012 / (abs(p.x) + 0.012) * exp(-5.0 * p.y * p.y) + 0.012 / (abs(p.y) + 0.012) * exp(-5.0 * p.x * p.x);
	float light = (rays * 0.8 + 1.4 * exp(-60.0 * far * far)) * (1.0 - smoothstep(0.6, 1.0, far));
	ALBEDO = shown(vec3(1.0, 0.90, 0.70) * light * strength);
}
