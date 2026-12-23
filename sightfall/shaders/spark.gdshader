shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled, cull_disabled;
// Sparks that fly on their own once thrown. The place they start from is the
// instance's origin, INSTANCE_CUSTOM.xyz the speed and w the time they left.

uniform float clock = 0.0;
uniform float life = 0.9;
uniform float size = 0.045;

varying float age;
varying flat vec3 tint;

void vertex() {
	float t = clock - INSTANCE_CUSTOM.w;
	age = t / (life * (0.6 + 0.4 * COLOR.a));
	tint = COLOR.rgb;
	vec3 v = INSTANCE_CUSTOM.xyz * exp(-t * 1.6) + vec3(0.0, -4.0 * t, 0.0);
	vec3 p = MODEL_MATRIX[3].xyz + INSTANCE_CUSTOM.xyz * (1.0 - exp(-t * 1.6)) / 1.6 + vec3(0.0, -2.0 * t * t, 0.0);
	vec3 eye = normalize(CAMERA_POSITION_WORLD - p);
	vec3 along = normalize(v + vec3(0.0001));
	vec3 side = normalize(cross(along, eye));
	float s = age < 0.0 || age > 1.0 ? 0.0 : size * (1.0 - age * 0.6);
	p += side * VERTEX.x * s + along * VERTEX.y * s * (1.0 + length(v) * 0.55);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float dot_ = pow(clamp(1.0 - dot(q, q), 0.0, 1.0), 1.5);
	ALBEDO = mix(tint, vec3(1.0, 0.95, 0.8), dot_ * 0.6) * dot_ * 4.0 * pow(clamp(1.0 - age, 0.0, 1.0), 0.8);
}
