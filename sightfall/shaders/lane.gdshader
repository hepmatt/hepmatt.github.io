shader_type spatial;
// Black lacquer inlaid with brass strings, one between every two white keys
// that touch. Far away it fades into the dark.

uniform float whites = 7.0;
uniform float first_white = 0.0; // 0 for C, 1 for D ...
uniform vec2 area = vec2(9.0, 30.0);
// In Arcade the path to each white key has the color of its letter, from C.
uniform vec3 tints[7];
uniform float tinted = 0.0;
uniform float ember = 0.0;
uniform float cold = 0.0;

float line(float x, float width, float soft) {
	return 1.0 - smoothstep(width, width + soft, abs(x));
}

float grain(vec2 p) {
	return fract(sin(dot(floor(p), vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	float x = UV.x * whites;
	float unit = area.x / whites;
	float soft = max(fwidth(x), 0.0001) * 1.2;
	float near = floor(x + 0.5);
	float degree = mod(near + first_white, 7.0);
	float edge = (x - near) * unit;
	float octave = 1.0 - min(1.0, min(degree, 7.0 - degree));
	float half_step = 1.0 - min(1.0, abs(degree - 3.0));
	float string = line(edge, 0.010 + 0.012 * octave, soft * unit);
	float shown = string * (0.30 + 0.5 * octave + 0.2 * half_step);
	// A dark inlay below each black key.
	float black = (1.0 - octave) * (1.0 - half_step) * line(x - near, 0.31, soft);
	float far = clamp(UV.y, 0.0, 1.0); // 0 at the far end, 1 at the keys
	float haze = smoothstep(0.0, 0.10, far);
	vec3 lacquer = mix(vec3(0.016, 0.018, 0.019), vec3(0.005), black * 0.85);
	shown *= haze;
	ALBEDO = mix(lacquer, vec3(0.62, 0.42, 0.18), shown);
	METALLIC = shown;
	ROUGHNESS = mix(0.16 + 0.05 * black, 0.32, shown);
	SPECULAR = 0.6;
	CLEARCOAT = 0.6;
	CLEARCOAT_ROUGHNESS = 0.05;
	vec3 path = tints[int(mod(floor(min(x, whites - 0.01)) + first_white, 7.0))];
	float middle = 1.0 - 0.75 * smoothstep(0.0, 0.5, abs(fract(x) - 0.5));
	path *= tinted * haze * middle * (1.0 - black * 0.9) * (0.02 + 0.22 * pow(far, 4.0));
	vec3 warm = mix(vec3(1.0, 0.36, 0.08), vec3(0.25, 0.42, 0.7), cold);
	float close = pow(far, 14.0);
	EMISSION = vec3(0.62, 0.40, 0.15) * shown * (0.10 + 0.25 * far) + path + warm * close * (0.05 + ember * 0.35);
}
