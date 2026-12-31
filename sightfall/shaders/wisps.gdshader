shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, blend_mix, depth_draw_never;
// The second pass over the hair: the thin ends that strands.gdshader cuts off,
// see-through, so that a hairline fades out on the skin instead of ending in a
// jagged edge.

#include "hair.gdshaderinc"

void fragment() {
	vec4 s = texture(strands, UV);
	if (s.a < 0.03 || s.a > 0.55) {
		discard;
	}
	// Some pictures are bright around their cut-outs.
	ALBEDO = hair(min(s.r, 0.55));
	ALPHA = smoothstep(0.02, 0.36, s.a) * 0.85;
}
