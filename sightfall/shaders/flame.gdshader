shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, shadows_disabled, fog_disabled, cull_disabled;
// One card of real fire: a flipbook baked from a fluid simulation. The book
// holds temperature, not colour, so the colour follows from how hot it is.
// INSTANCE_CUSTOM: x frame offset, y strength, z mirrored, w speed.

uniform sampler2D book : filter_linear_mipmap, repeat_disable;
uniform float clock = 0.0;
uniform float cold = 0.0; // a rough patch smothers the fire into smoke
uniform float bright = 1.0;

varying flat vec4 own;
varying flat vec2 frames; // this one and the next
varying flat float part;

void vertex() {
	own = INSTANCE_CUSTOM;
	float f = mod(clock * 26.0 * own.w + own.x, 64.0);
	frames = vec2(floor(f), mod(floor(f) + 1.0, 64.0));
	part = fract(f);
	// Turn to face the camera, but stay upright.
	vec3 middle = MODEL_MATRIX[3].xyz;
	vec3 to_eye = CAMERA_POSITION_WORLD - middle;
	vec2 way = normalize(to_eye.xz);
	float wide = length(MODEL_MATRIX[0].xyz);
	float tall = length(MODEL_MATRIX[1].xyz);
	vec3 side = vec3(way.y, 0.0, -way.x);
	vec3 up = normalize(vec3(0.0, 1.0, 0.0) - vec3(way.x, 0.0, way.y) * 0.35);
	vec3 world = middle + side * VERTEX.x * wide + up * VERTEX.y * tall;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

vec3 page(float n, vec2 uv) {
	vec2 cell = vec2(mod(n, 8.0), floor(n / 8.0));
	return texture(book, (cell + clamp(uv, vec2(0.01), vec2(0.99))) / 8.0).rgb;
}

// Roughly what glowing soot does between 900 and 2300 degrees.
vec3 burn(float t) {
	return vec3(1.0, 0.0, 0.0) * smoothstep(0.02, 0.42, t) * 1.7
		+ vec3(0.0, 1.0, 0.0) * pow(smoothstep(0.12, 1.0, t), 1.55) * 1.35
		+ vec3(0.0, 0.0, 1.0) * pow(smoothstep(0.45, 1.15, t), 2.2) * 0.75;
}

void fragment() {
	vec2 uv = vec2(mix(UV.x, 1.0 - UV.x, own.z), UV.y);
	vec3 now = mix(page(frames.x, uv), page(frames.y, uv), part);
	float hot = now.r * (0.55 + 0.6 * own.y);
	vec3 fire = burn(hot) + vec3(0.55, 0.12, 0.02) * now.g * 0.35;
	// Blue where the gas burns clean, at the very foot.
	fire += vec3(0.05, 0.12, 0.5) * smoothstep(0.86, 1.0, UV.y) * now.g * 0.6;
	float smoke = now.b * (0.10 + 0.55 * cold);
	float edge = smoothstep(0.0, 0.12, UV.x) * smoothstep(1.0, 0.88, UV.x) * smoothstep(0.0, 0.08, UV.y);
	float live = own.y * (1.0 - 0.75 * cold) * bright;
	ALBEDO = (fire * live + vec3(0.05, 0.055, 0.065) * smoke) * edge;
	ALPHA = clamp(max(smoke * 0.6, hot * 0.55 * live), 0.0, 1.0) * edge;
}
