shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
// The light a pill throws on the lacquer below it. UV2-free: the quad is one
// unit wide in x and z, INSTANCE_CUSTOM.x is the length in widths.

varying flat vec4 tint;
varying flat float long;

void vertex() {
	tint = vec4(COLOR.rgb, INSTANCE_CUSTOM.y);
	long = INSTANCE_CUSTOM.x;
}

void fragment() {
	vec2 p = abs(UV * 2.0 - 1.0) * vec2(1.0, long);
	float away = length(max(p - vec2(0.0, max(long - 1.0, 0.0)), 0.0));
	float glow = pow(clamp(1.0 - away, 0.0, 1.0), 2.2);
	ALBEDO = tint.rgb * glow * tint.a;
}
