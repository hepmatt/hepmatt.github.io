shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// One piece of clothing. Its folds and the hall's light on it come from Blender
// as light alone, so that it can have any color and any print here.

#include "baked.gdshaderinc"

uniform sampler2D light : filter_linear_mipmap;
uniform sampler2D base : hint_default_white, filter_linear_mipmap; // rgb as a square root, alpha where the cloth has the chosen color
uniform sampler2D print : hint_default_black, filter_linear_mipmap, repeat_enable; // where the first and the second ink go, and folds in blue
uniform vec2 repeats = vec2(1.0); // of the print on a metre of cloth
uniform vec3 cloth = vec3(0.6);
uniform vec3 ink = vec3(0.6);
uniform vec3 ink_2 = vec3(0.6);
uniform vec3 trim = vec3(0.6); // the band of a hat, the strap of a flip flop
uniform float gloss = 0.03;
uniform vec3 key = vec3(0.38, 0.74, 0.55); // towards the strongest lamp

varying float shine;

void vertex() {
	vec3 n = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
	vec3 eye = normalize(-(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	vec3 lamp = normalize((VIEW_MATRIX * vec4(key, 0.0)).xyz);
	float edge = 1.0 - abs(dot(n, eye));
	shine = gloss * (0.35 * pow(max(dot(n, normalize(lamp + eye)), 0.0), 4.0 + 28.0 * gloss) + 0.10 * edge * edge * edge);
}

void fragment() {
	vec4 b = texture(base, UV);
	vec3 p = texture(print, vec2(UV2.x, -UV2.y) * repeats).rgb;
	vec3 c = mix(mix(cloth, ink, p.r), ink_2, p.g) * (1.0 - 0.6 * p.b);
	c = mix(c, trim, step(abs(COLOR.r * 4.0 - 1.0), 0.5));
	c = b.rgb * b.rgb * mix(vec3(1.0), c, b.a);
	ALBEDO = shown(lit(texture(light, UV)) * (FRONT_FACING ? c + shine : c * 0.35));
}
