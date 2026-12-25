shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled, world_vertex_coords;
// One shell. Every instance is a glowing star that leaves a streak where it
// has just been. Before age 0 the shell is still on its way up, and only a few
// of them show, as its tail.

#include "shown.gdshaderinc"

uniform vec3 ground;  // where it comes from
uniform vec3 at;  // where it opens
uniform vec3 color = vec3(1.0, 0.8, 0.4);
uniform vec3 core = vec3(1.0, 0.8, 0.4);  // of the inner third
uniform float size = 40.0;
uniform float age = -9.0;  // seconds since it opened
uniform float rise = 1.0;  // seconds on the way up
uniform float life = 2.4;
uniform float fall = 0.10;
uniform float tail = 0.16;  // length of the streaks, in seconds
uniform float crackle = 0.0;
uniform int shape = 0;  // 0 a ball, 1 a ring, 2 a heart
uniform vec2 lean = vec2(0.0);  // of the ring, to the side and toward us

varying flat vec3 glow;

vec3 way(vec3 dir, vec4 me, vec3 right) {
	if (shape == 0) {
		return dir * mix(0.86, 1.0, me.x) * (me.y < 0.30 ? 0.48 : 1.0);
	}
	float a = me.z * TAU;
	if (shape == 1) {
		return me.y < 0.35 ? dir * 0.42 : normalize(vec3(cos(a), lean.x * cos(a) + lean.y * sin(a), sin(a))) * mix(0.96, 1.0, me.x);
	}
	float s = sin(a);
	vec2 h = vec2(16.0 * s * s * s, 13.0 * cos(a) - 5.0 * cos(2.0 * a) - 2.0 * cos(3.0 * a) - cos(4.0 * a)) / 17.0;
	return (right * h.x + vec3(0.0, h.y, 0.0)) * mix(0.95, 1.0, me.x);
}

// The air stops a star quickly, and then it sinks.
vec3 star(vec3 dir, float t) {
	t = max(t, 0.0);
	return at + size * (dir * (1.0 - exp(-t * 2.4)) - vec3(0.0, fall * t * t, 0.0));
}

void vertex() {
	vec4 me = INSTANCE_CUSTOM;
	vec3 dir = normalize(MODEL_MATRIX[3].xyz);
	vec3 out_ = normalize(CAMERA_POSITION_WORLD - at);
	vec3 right = normalize(vec3(out_.z, 0.0, -out_.x));
	vec3 a;
	vec3 b;
	float bright;
	if (age < 0.0) {
		float up = 1.0 + age / rise;
		float late = me.x * 0.16;
		float here = clamp(up - late, 0.0, 1.0);
		b = mix(ground, at, 1.0 - (1.0 - here) * (1.0 - here));
		a = b - normalize(at - ground) * size * 0.05;
		b += (right * (me.z - 0.5)) * size * 0.02 * me.x;
		bright = up > late && me.w < 0.25 ? 0.7 * (1.0 - me.x * 0.8) : 0.0;
		glow = vec3(1.0, 0.72, 0.38) * bright;
	} else {
		vec3 d = way(dir, me, right);
		float own = life * mix(0.75, 1.0, me.w);
		b = star(d, age);
		a = star(d, age - tail * (0.6 + 0.4 * me.w));
		bright = (1.0 - smoothstep(own * 0.45, own, age)) * mix(1.0, 0.75 + 0.25 * sin(age * 40.0 + me.z * 90.0), smoothstep(0.5, 1.2, age));
		bright *= mix(1.0, step(0.62, fract(sin(floor(age * 22.0) * 7.13 + me.z * 91.7) * 43758.5)) * 2.4, crackle * smoothstep(0.7, 1.1, age));
		vec3 mine = me.y < 0.30 ? core : color;
		glow = mix(mine, vec3(1.0, 0.94, 0.82) * 1.6, exp(-age * 7.0)) * bright * 3.2;
	}
	vec3 along = b - a;
	float far = distance(CAMERA_POSITION_WORLD, b);
	float wide = max(size * 0.011, far * 0.0017);
	along = length(along) > 0.0001 ? normalize(along) : vec3(0.0, 1.0, 0.0);
	vec3 side = normalize(cross(along, CAMERA_POSITION_WORLD - b)) * wide;
	VERTEX = mix(b + along * wide, a - along * wide, UV.y) + side * (UV.x * 2.0 - 1.0);
	if (bright <= 0.001) {
		VERTEX = at;
	}
}

void fragment() {
	float across = clamp(1.0 - abs(UV.x * 2.0 - 1.0), 0.0, 1.0);
	float down = clamp(1.0 - UV.y, 0.0, 1.0);
	vec3 c = glow * across * across * down * down * smoothstep(0.0, 0.12, clamp(UV.y, 0.0, 1.0)) * 2.0;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	// What is too bright for the screen would turn white here.
	float top = max(c.r, max(c.g, c.b));
	c = top > 0.8 ? mix(c * 0.8 / top, vec3(0.8), clamp((top - 0.8) * 0.06, 0.0, 0.7)) : c;
#endif
	ALBEDO = shown(c);
}
