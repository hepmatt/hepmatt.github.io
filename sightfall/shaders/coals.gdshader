shader_type spatial;
render_mode unshaded, shadows_disabled;
// The bed of embers the flames stand on: dark lumps with heat between them.

#include "shown.gdshaderinc"

uniform sampler2D lumps : repeat_enable, filter_linear_mipmap; // 1 at the edges of a lump
uniform float heat = 0.3;
uniform float clock = 0.0;

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = vec2(at.x + at.y, at.z) * 0.30;
	float gap = texture(lumps, uv).r;
	float breath = texture(lumps, uv * 0.13 + vec2(0.0, clock * 0.012)).r;
	float glow = pow(smoothstep(0.74, 1.0, gap), 2.0) * smoothstep(0.2, 0.75, breath) + 0.04 * breath;
	vec3 ash = vec3(0.030, 0.022, 0.018) * (1.5 - gap);
	ALBEDO = shown(ash + vec3(1.0, 0.11, 0.008) * glow * heat * 1.6 + vec3(0.0, 0.12, 0.0) * glow * glow * heat * heat);
}
