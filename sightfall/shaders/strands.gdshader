shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Hair, brows and lashes. The strands are cut out by the picture's alpha and
// take their color here. The light is in the corners of the mesh, and in place
// of a normal every corner knows which way its strands run.

#include "baked.gdshaderinc"

uniform sampler2D strands : filter_linear_mipmap;
uniform vec3 color = vec3(0.16, 0.085, 0.045);
uniform vec3 edge = vec3(0.0, 0.0, 9.0); // the plane of the hat: above it there is no hair to see
uniform float back = 9.0; // except further back than this along that plane: a ponytail comes out of a cap
uniform vec3 key = vec3(0.38, 0.74, 0.55);

varying vec3 light;
varying float shine;
varying float covered;

void vertex() {
	light = lit(COLOR);
	covered = min(dot(UV2, edge.xy) - edge.z, back - dot(UV2, vec2(-edge.y, edge.x))); // UV2 is how high up and how far back on the head
	vec3 along = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
	vec3 eye = normalize(-(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	vec3 lamp = normalize((VIEW_MATRIX * vec4(key, 0.0)).xyz);
	float t = dot(along, normalize(lamp + eye));
	shine = 0.07 * pow(1.0 - t * t, 24.0);
}

void fragment() {
	vec4 s = texture(strands, UV);
	ALPHA = s.a * step(covered, 0.0);
	ALPHA_SCISSOR_THRESHOLD = 0.36;
	float g = s.r * s.r * 1.0;
	ALBEDO = shown(light * g * (color + shine * (0.3 + color)));
}
