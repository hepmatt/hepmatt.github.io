shader_type sky;
// Never seen directly: it is what the lacquer, brass and glass reflect.
// A dark hall with two long soft lights overhead and warm lamps low down.

void sky() {
	vec3 d = EYEDIR;
	vec3 c = mix(vec3(0.010, 0.013, 0.013), vec3(0.018, 0.026, 0.024), smoothstep(-0.2, 0.7, d.y));
	c += vec3(0.05, 0.16, 0.12) * exp(-pow((d.y - 0.22) * 4.0, 2.0)) * smoothstep(0.3, -0.8, d.z);
	vec2 roof = d.xz / max(d.y, 0.05);
	float bar = smoothstep(0.30, 0.16, abs(abs(roof.x) - 0.75)) * smoothstep(1.7, 1.2, abs(roof.y + 0.3)) * step(0.1, d.y);
	c += vec3(1.0, 0.86, 0.68) * bar * 2.6;
	float round_ = atan(d.x, d.z) * 9.0;
	float lamp = smoothstep(0.30, 0.0, length(vec2(fract(round_) - 0.5, (d.y - 0.10) * 7.0)));
	c += vec3(1.0, 0.52, 0.20) * lamp * 1.1;
	COLOR = c;
}
