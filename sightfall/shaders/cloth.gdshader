shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// One piece of clothing. Its folds and the hall's light on it come from Blender
// as light alone, so that it can have any color and any print here.

#include "baked.gdshaderinc"
#include "edge_light.gdshaderinc"

uniform sampler2D light : filter_linear_mipmap;
uniform sampler2D base : hint_default_white, filter_linear_mipmap; // rgb as a square root, alpha where the cloth has the chosen color
uniform sampler2D print : hint_default_black, filter_linear_mipmap, repeat_enable; // where the first and the second ink go, and folds in blue
uniform vec2 repeats = vec2(1.0); // of the print on a metre of cloth
uniform vec3 cloth = vec3(0.6);
uniform vec3 ink = vec3(0.6);
uniform vec3 ink_2 = vec3(0.6);
uniform vec3 trim = vec3(0.6); // the band of a hat, the strap of a flip flop
uniform float gloss = 0.03;

varying float zone;

void vertex() {
	zone = COLOR.r;
	FIND_EDGES
}

void fragment() {
	vec4 b = texture(base, UV);
	vec3 p = texture(print, vec2(UV2.x, -UV2.y) * repeats).rgb;
	vec3 c = mix(mix(cloth, ink, p.r), ink_2, p.g) * (1.0 - 0.6 * p.b);
	c = mix(c, trim, step(abs(zone * 4.0 - 1.0), 0.5));
	c = b.rgb * b.rgb * mix(vec3(1.0), c, b.a);
	vec3 l = lit(texture(light, UV));
	ALBEDO = shown(FRONT_FACING ? l * (c + shine(gloss)) + edge_light(c, 0.75) : l * c * 0.7);
}
