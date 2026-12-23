shader_type spatial;
render_mode unshaded, shadows_disabled;
// The lane in practice view: matte, so that nothing competes with the notes.

#include "lane.gdshaderinc"

void fragment() {
	float inlay;
	float black;
	vec3 path;
	pattern(UV, fwidth(UV.x * whites), inlay, black, path);
	vec3 board = mix(vec3(0.018, 0.026, 0.030), vec3(0.007, 0.010, 0.012), black);
	ALBEDO = shown(mix(board, vec3(0.30, 0.34, 0.34), inlay * 0.7) * smoothstep(0.0, 0.08, UV.y) + path * 0.07);
}
