shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// The Virtuoso outfit: white cloth, gold and cut stones. Every sequin leans its
// own way, so a few always catch a lamp and others take over with each move.
// The hotter the fire, the more of them light up.

#include "baked.gdshaderinc"

uniform sampler2D light : filter_linear_mipmap;
uniform sampler2D gems : filter_linear_mipmap; // gold, stones, folds, how densely it is sequined
uniform sampler2D sequins : filter_linear_mipmap, repeat_enable; // which way each leans, its rim, and a number of its own
uniform float heat = 0.0;
uniform vec3 key = vec3(0.38, 0.74, 0.55); // towards the strongest lamp

varying vec3 normal;
varying vec3 eye;
varying flat vec3 lamp;
varying flat vec3 fire;

void vertex() {
	normal = MODELVIEW_NORMAL_MATRIX * NORMAL;
	eye = -(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	lamp = normalize((VIEW_MATRIX * vec4(key, 0.0)).xyz);
	fire = normalize((VIEW_MATRIX * vec4(-0.85, 0.35, 0.4, 0.0)).xyz);
}

void fragment() {
	vec4 g = texture(gems, UV);
	vec4 s = texture(sequins, UV2 * 9.0);
	vec4 big = texture(sequins, UV2 * 2.3 + 0.37);
	vec3 l = lit(texture(light, UV));
	float bright = dot(l, vec3(0.3, 0.55, 0.15));
	vec3 e = normalize(eye);
	vec3 n = normalize(normal);
	n = FRONT_FACING ? n : -n;
	float stone = smoothstep(0.12, 0.30, g.g);
	vec3 lean = normalize(n + vec3((s.rg - 0.5) * 1.5, 0.0) * g.a);
	vec3 off = reflect(-e, lean);
	float glint = pow(max(dot(off, lamp), 0.0), 24.0) + 0.8 * pow(max(dot(off, fire), 0.0), 16.0) * (0.25 + heat);
	// Each has its own moment. With the fire at its height there are many.
	float own = fract(s.a + big.a * 0.7);
	float beat = sin(6.283 * own + TIME * (1.1 + 2.0 * own) + lean.x * 14.0);
	float flash = smoothstep(0.995 - 0.17 * heat * heat, 1.0, beat) * g.a;
	float cut = sin(g.g * 40.0 + off.x * 11.0 + off.y * 9.0 + TIME * (0.6 + 1.6 * heat));
	vec3 metal = mix(vec3(0.62, 0.60, 0.56), vec3(0.74, 0.36, 0.065), g.r);
	vec3 c = metal * mix(1.0, 0.62 + 0.55 * s.b, g.a) * (0.25 + 0.94 * g.b);
	c = mix(c, vec3(0.74, 0.80, 0.86) * (0.70 + 0.60 * cut * cut), stone);
	// Gold is hardly lit at all. It mirrors the lamps, the fire and a dark hall.
	float gold = g.r * (1.0 - stone);
	vec3 hall = vec3(0.16, 0.15, 0.14) + vec3(0.30, 0.28, 0.24) * max(off.y, 0.0);
	hall += vec3(2.6, 2.3, 1.8) * pow(max(dot(off, lamp), 0.0), 7.0);
	hall += vec3(1.5, 0.75, 0.28) * pow(max(dot(off, fire), 0.0), 3.0) * (0.35 + 2.2 * heat);
	vec3 mirror = vec3(1.0, 0.53, 0.14) * hall * (0.30 + 1.05 * min(bright, 1.4)) * (0.45 + 0.65 * g.b);
	vec3 tint_ = mix(vec3(1.0, 0.97, 0.90), vec3(1.0, 0.74, 0.32), g.r * (1.0 - stone));
	vec3 warm = mix(vec3(1.0, 0.95, 0.85), vec3(1.0, 0.72, 0.36), heat * 0.6);
	float spark = glint * g.a * (0.35 + 1.1 * bright) * (0.5 + 0.9 * heat);
	spark += flash * (0.25 + 3.6 * heat * heat) * (0.35 + bright);
	spark += stone * pow(abs(cut), mix(14.0, 5.0, heat)) * (0.30 + 2.8 * heat * heat) * (0.30 + bright);
	ALBEDO = shown((mix(l * c, l * c * 0.30 + mirror, gold) + tint_ * warm * spark) * (FRONT_FACING ? 1.0 : 0.35));
}
