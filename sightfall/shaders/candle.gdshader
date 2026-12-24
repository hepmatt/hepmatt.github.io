shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;
// A candle flame that stands upright and turns to the camera. It grows with the
// fire of the hall.

#include "shown.gdshaderinc"

uniform float heat = 0.0;

varying flat float own;

void vertex() {
	own = float(INSTANCE_ID) * 2.4;
	vec3 at = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float size = length(MODEL_MATRIX[0].xyz) * (0.75 + 0.75 * heat);
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[3].xyz - at)) * size;
	vec3 up = vec3(0.0, size, 0.0);
	// UV.y is 1 at the wick, which sits a quarter up the picture.
	MODELVIEW_MATRIX = VIEW_MATRIX;
	VERTEX = at + side * VERTEX.x + up * (VERTEX.y + 0.25);
}

void fragment() {
	float t = TIME * 3.0 + own;
	vec2 p = vec2(UV.x - 0.5, 0.75 - UV.y);
	float sway = (0.05 + 0.05 * heat) * sin(t * 1.7) * sin(t * 0.63) * max(p.y, 0.0);
	float tall = 0.44 + 0.05 * sin(t * 2.3) * sin(t * 1.1);
	float y = clamp(p.y / tall, 0.0, 1.0);
	float wide = 0.105 * sqrt(y * 6.0) * exp(-1.9 * y) * (1.0 - y * y);
	float inside = 1.0 - smoothstep(wide * 0.5, wide + 0.012, abs(p.x - sway));
	inside *= step(0.0, p.y) * step(p.y, tall);
	vec3 core = mix(vec3(1.0, 0.50, 0.12), vec3(1.0, 0.88, 0.55), smoothstep(0.05, 0.5, y));
	float far = length(p - vec2(0.0, 0.16));
	vec3 halo = vec3(1.0, 0.45, 0.13) * (0.05 + 0.10 * heat) * pow(max(0.0, 1.0 - far * 2.2), 2.0);
	ALBEDO = shown(core * inside * 1.7 + halo);
}
