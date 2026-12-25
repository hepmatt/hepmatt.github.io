shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, world_vertex_coords;
// Listeners, drawn as upright pictures that turn to the camera. The picture has
// eight people side by side and their poses below each other: listening,
// talking to a neighbor, talking with a hand, hands apart, hands together, and
// holding up a phone. Far away one picture holds a whole row, and below each
// other are different rows. Red is the light from the stage, green the light from
// behind along the outline, blue the fire, all as square roots.

#include "shown.gdshaderinc"

uniform sampler2D people : filter_linear_mipmap, repeat_disable;
uniform float poses = 5.0;
uniform float columns = 8.0;
uniform vec3 front = vec3(0.5, 0.36, 0.22);
uniform vec3 behind = vec3(0.4, 0.5, 0.7);
uniform vec3 flame = vec3(0.1, 0.04, 0.01);
uniform float clock = 0.0;
uniform float talk = 0.5;  // the share of them who talk
uniform float claps = 0.0;  // the share who clap
uniform float phones = 0.0;  // the share who hold up a phone
uniform vec3 flash = vec3(0.0);  // from the sky
uniform float still = 0.0;  // 1 nobody moves
uniform vec2 lane = vec2(-100.0, 0.0);  // nobody stands right of x and nearer than z, where the lane is

varying flat float who;
varying flat float old_pose;
varying flat float new_pose;
varying flat float over;
varying flat vec3 look;

float chance(float a) {
	return fract(sin(a * 12.9898 + 4.1) * 43758.5453);
}

// Everybody changes what they do every few seconds, each at their own moment.
float pose(float turn, float me) {
	float r = chance(turn * 1.37 + me * 91.7);
	return r > talk ? 0.0 : (chance(turn * 2.11 + me * 17.3) < 0.55 ? 1.0 : 2.0);
}

void vertex() {
	// INSTANCE_CUSTOM: which person, mirrored from 8 on; who they are by
	// chance; brightness.
	float me = INSTANCE_CUSTOM.y;
	float flip = step(7.5, INSTANCE_CUSTOM.x);
	who = INSTANCE_CUSTOM.x - 8.0 * flip;
	vec3 at = MODEL_MATRIX[3].xyz;
	vec2 size = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	size *= 1.0 - step(lane.x, at.x) * step(lane.y, at.z);
	vec3 out_ = CAMERA_POSITION_WORLD - at;
	out_ = normalize(vec3(out_.x, 0.0, out_.z));
	vec3 aside = vec3(out_.z, 0.0, -out_.x);
	float up = 1.0 - UV.y;
	float turn = clock * mix(0.22, 0.36, chance(me * 5.0)) + me * 13.0;
	old_pose = pose(floor(turn) - 1.0, me);
	new_pose = pose(floor(turn), me);
	over = smoothstep(0.0, 0.10, fract(turn));
	float sway = sin(clock * (0.7 + 0.5 * me) + me * 40.0) * 0.012 * (1.0 - 0.85 * still);
	float bob = 0.0;
	if (columns < 2.0) {
		old_pose = who;
		new_pose = who;
		who = 0.0;
		bob = 0.012 * claps * sin(clock * 21.0 + me * 60.0);
	} else if (chance(me * 7.7) < phones) {
		old_pose = 5.0;
		new_pose = 5.0;
	}
	if (columns > 2.0 && chance(me * 3.3) < claps) {
		float beat = sin(clock * mix(19.0, 27.0, chance(me * 9.1)) + me * 60.0);
		old_pose = 3.0;
		new_pose = 4.0;
		over = smoothstep(-0.7, 0.4, beat);
		bob = 0.006 * beat;
	}
	VERTEX = at + aside * ((UV.x - 0.5) + sway * up * up) * size.x + vec3(0.0, up * (1.0 + bob) * size.y, 0.0);
	UV = vec2(mix(UV.x, 1.0 - UV.x, flip), UV.y);
	look = INSTANCE_CUSTOM.z * mix(vec3(1.0, 0.86, 0.72), vec3(0.82, 0.95, 1.1), chance(me * 21.0));
}

vec4 cell(vec2 uv, float pose_) {
	return texture(people, vec2((who + clamp(uv.x, 0.002, 0.998)) / columns, (pose_ + clamp(uv.y, 0.004, 0.996)) / poses));
}

void fragment() {
	vec4 a = cell(UV, old_pose);
	vec4 b = cell(UV, new_pose);
	float seen = mix(a.a, b.a, over);
	vec3 t = mix(a.rgb * a.a, b.rgb * b.a, over) / max(seen, 0.001);
	t *= t;
	ALBEDO = shown(t.r * (front * look + flash * 0.5) + t.g * (behind + flash) + t.b * flame);
	ALPHA = seen;
}
