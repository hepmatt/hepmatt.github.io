shader_type spatial;
// A glass pill with light inside. One mesh serves every length: the caps are
// pulled apart by INSTANCE_CUSTOM.x, so they are never stretched.
// INSTANCE_CUSTOM: x half the straight part in radii, y brightness, z missed,
// w a black key: dark glass with the color only around its outline.

#include "shown.gdshaderinc"

varying flat vec3 tint;
varying flat vec3 state;
varying vec3 at;

void vertex() {
	tint = COLOR.rgb;
	state = INSTANCE_CUSTOM.yzw;
	VERTEX.z += UV.x * INSTANCE_CUSTOM.x;
	VERTEX.y *= 0.72;
	NORMAL.y /= 0.72;
	NORMAL = normalize(NORMAL);
	at = VERTEX;
	at.z = sign(VERTEX.z) * max(abs(VERTEX.z) - INSTANCE_CUSTOM.x, 0.0);
}

void fragment() {
	float face = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - face, 2.5);
	float missed = state.y;
	float hit = state.x;
	float ring = mix(1.0, smoothstep(0.62, 0.78, length(at.xz)), state.z);
	vec3 glass = mix(mix(vec3(0.006), tint * (1.0 + 0.6 * state.z), ring), vec3(0.10, 0.11, 0.115), missed);
	vec3 deep = mix(glass * glass, glass, 0.3); // thick glass is darker and purer in colour
	// The lamp stands to the left: a sharp streak there, and the light it
	// sends through the glass gathers along the right.
	float turn = atan(at.x, max(at.y / 0.72, 0.0));
	float streak = exp(-pow((turn + 0.62) / 0.13, 2.0)) + 0.35 * exp(-pow((turn + 0.95) / 0.05, 2.0));
	float through = smoothstep(0.05, 1.0, turn) * smoothstep(1.75, 1.0, turn);
	ALBEDO = shown(mix(deep, glass, 0.4) * 0.5);
	SPECULAR = 0.7;
	ROUGHNESS = mix(0.08, 0.5, missed);
	vec3 light = deep * 0.42 + glass * (0.85 * through + 0.30 * rim) + (glass + vec3(0.5)) * streak * 0.62;
	light += (glass + vec3(0.06)) * hit * (0.35 + 1.3 * face);
	EMISSION = shown(light * mix(1.0, 0.12, missed));
}
