shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// The performer's skin and eyes. The hall's light on them is worked out in
// Blender without the color, so that the skin can have any tone here.

#include "baked.gdshaderinc"

uniform sampler2D base : filter_linear_mipmap; // as a square root
uniform sampler2D light : filter_linear_mipmap;
uniform vec3 skin = vec3(1.0);
uniform vec3 key = vec3(0.38, 0.74, 0.55); // towards the strongest lamp

varying float shine;

void vertex() {
	// COLOR.r is 1 on skin, COLOR.g is how much the surface shines.
	vec3 n = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
	vec3 eye = normalize(-(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	vec3 lamp = normalize((VIEW_MATRIX * vec4(key, 0.0)).xyz);
	float edge = 1.0 - abs(dot(n, eye));
	shine = COLOR.g * (0.35 * pow(max(dot(n, normalize(lamp + eye)), 0.0), 4.0 + 28.0 * COLOR.g) + 0.10 * edge * edge * edge);
}

void fragment() {
	vec3 c = texture(base, UV).rgb;
	c *= c * mix(vec3(1.0), skin, COLOR.r);
	vec3 l = lit(texture(light, UV));
	ALBEDO = shown(l * (FRONT_FACING ? c + shine : c * 0.35));
}
