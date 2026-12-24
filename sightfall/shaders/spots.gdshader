shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled, world_vertex_coords;
// The small lights that people far away hold up. More of them come on the
// better it goes, and they wave slowly.

#include "shown.gdshaderinc"

uniform float clock = 0.0;
uniform float lit = 0.1;  // the share that is on

varying flat vec3 glow;

void vertex() {
	float me = INSTANCE_CUSTOM.x;
	vec3 at = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	vec3 out_ = CAMERA_POSITION_WORLD - at;
	float away = length(out_);
	out_ /= away;
	vec3 aside = normalize(vec3(out_.z, 0.0, -out_.x));
	at += aside * size * 2.4 * sin(clock * 1.1 + INSTANCE_CUSTOM.y * 1.5);
	float on = smoothstep(0.0, 0.04, lit - me);
	size *= 0.55 + 0.014 * away;  // never smaller than a few dots on the screen
	VERTEX = at + (aside * (UV.x - 0.5) + cross(out_, aside) * (UV.y - 0.5)) * size;
	glow = on * mix(vec3(1.0, 0.82, 0.60), vec3(0.75, 0.87, 1.0), step(0.5, fract(me * 37.0))) * (0.75 + 0.25 * sin(clock * 3.0 + me * 90.0));
}

void fragment() {
	float r = length(UV - vec2(0.5)) * 2.0;
	ALBEDO = shown(glow * (smoothstep(0.32, 0.12, r) + 0.16 * pow(max(1.0 - r, 0.0), 2.0)));
}
