shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled, cull_disabled;
// The light that stands on a key when it is hit.

uniform vec4 tint = vec4(0.0);

void fragment() {
	float across = pow(max(sin(UV.x * PI), 0.0), 2.0);
	float up = pow(clamp(UV.y, 0.0, 1.0), 2.4);
	ALBEDO = tint.rgb * across * up * 2.2;
}
