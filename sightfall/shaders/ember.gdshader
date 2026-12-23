shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled, cull_disabled;
// Embers that ride up from the fire and drift away, over and over.
// INSTANCE_CUSTOM: x where in its life it starts, y pace, z sway, w height.

uniform float clock = 0.0;
uniform float heat = 0.0;
uniform float cold = 0.0;

varying float glow;

void vertex() {
	float age = fract(clock * 0.16 * INSTANCE_CUSTOM.y + INSTANCE_CUSTOM.x);
	float turn = clock * 1.1 + INSTANCE_CUSTOM.z * 6.283;
	vec3 p = MODEL_MATRIX[3].xyz;
	p.y += pow(age, 0.8) * INSTANCE_CUSTOM.w * (0.45 + 0.55 * heat);
	p.x += sin(turn) * (0.15 + 0.7 * age) + sign(p.x) * age * 1.1;
	p.z += cos(turn * 0.7) * 0.8 * age;
	// Fewer of them fly while the fire is low.
	float flies = step(INSTANCE_CUSTOM.z, heat * 1.15) * (1.0 - cold);
	glow = flies * smoothstep(0.0, 0.06, age) * (1.0 - smoothstep(0.55, 1.0, age)) * (0.65 + 0.35 * sin(clock * 23.0 * INSTANCE_CUSTOM.y + turn * 5.0));
	float size = 0.034 * step(0.01, glow);
	vec3 eye = normalize(CAMERA_POSITION_WORLD - p);
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), eye));
	p += side * VERTEX.x * size + cross(eye, side) * VERTEX.y * size * 1.5;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float dot_ = pow(clamp(1.0 - dot(q, q), 0.0, 1.0), 1.5);
	ALBEDO = mix(vec3(1.0, 0.24, 0.03), vec3(1.0, 0.62, 0.22), glow * dot_) * dot_ * glow * 3.2;
}
