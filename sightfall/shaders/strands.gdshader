shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, alpha_to_coverage;
// Hair, brows and lashes. The strands are cut out by the picture's alpha and
// take their color here. The light is in the corners of the mesh, and in place
// of a normal every corner knows which way its strands run. What a hat hides is
// taken out by Wardrobe.

#include "baked.gdshaderinc"

uniform sampler2D strands : filter_linear_mipmap_anisotropic;
uniform vec3 color = vec3(0.16, 0.085, 0.045);
uniform vec3 key = vec3(0.38, 0.74, 0.55);

varying vec3 light;
varying vec3 along;
varying vec3 eye;
varying flat vec3 lamp;

void vertex() {
	light = lit(COLOR);
	along = MODELVIEW_NORMAL_MATRIX * NORMAL;
	eye = -(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	lamp = normalize((VIEW_MATRIX * vec4(key, 0.0)).xyz);
}

void fragment() {
	vec4 s = texture(strands, UV);
	ALPHA = s.a;
	ALPHA_SCISSOR_THRESHOLD = 0.36;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(strands, 0));
	// Two bands of shine, as on real hair: a white one on the surface, and a
	// wider one behind it that has gone through the strand and has its color.
	// Each strand shifts them a little.
	float g = s.r * s.r;
	vec3 a = normalize(along);
	vec3 half_way = normalize(lamp + normalize(eye));
	float t = dot(a, half_way) + (s.r - 0.5) * 0.22;
	float first = pow(max(1.0 - (t - 0.10) * (t - 0.10), 0.0), 90.0);
	float second = pow(max(1.0 - (t + 0.14) * (t + 0.14), 0.0), 22.0);
	vec3 shine = vec3(0.055 * first) + 0.65 * color * second;
	ALBEDO = shown(light * g * (color * 0.92 + shine));
}
