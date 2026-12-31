shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, alpha_to_coverage;
// Hair, brows and lashes. The strands are cut out by the picture's alpha and
// take their color here. The light is in the corners of the mesh, and in place
// of a normal every corner knows which way its strands run. What a hat hides is
// taken out by Wardrobe.

#include "hair.gdshaderinc"

void fragment() {
	vec4 s = texture(strands, UV);
	ALPHA = s.a;
	ALPHA_SCISSOR_THRESHOLD = 0.36;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(strands, 0));
	ALBEDO = hair(mix(min(s.r, 0.55), s.r, smoothstep(0.4, 0.95, s.a)));
}
