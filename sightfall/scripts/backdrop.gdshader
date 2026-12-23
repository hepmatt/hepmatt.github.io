shader_type canvas_item;
// Layers of cut paper in the shape of flames, rising from the strip above the
// keys. Every colour stays pale so that the falling notes stand out.
// backdrop.gd works out each flame once a frame, which keeps this cheap.

const int LAYERS = 5;
const int FLAMES = 13;

uniform vec2 area = vec2(1280.0, 720.0);
uniform vec4 roll = vec4(72.0, 58.0, 1280.0, 561.0); // left, top, right, bottom
uniform float heat = 0.0;
uniform float strain = 0.0;
uniform float gap = 110.0; // from one flame to the next
uniform vec4 flames[FLAMES]; // middle, height, phase of the sway, slant
uniform vec3 paper : source_color = vec3(0.914, 0.925, 0.898);

vec3 tone(int i) {
	if (i == 0) return vec3(0.945, 0.890, 0.812);
	if (i == 1) return vec3(0.945, 0.831, 0.714);
	if (i == 2) return vec3(0.937, 0.757, 0.604);
	if (i == 3) return vec3(0.957, 0.827, 0.592);
	return vec3(0.988, 0.937, 0.773);
}

void fragment() {
	vec2 p = UV * area;
	float up = roll.w - p.y;
	float high = roll.w - roll.y;
	vec3 color = mix(paper, vec3(0.878, 0.882, 0.898), strain * 0.8);
	color = mix(color, vec3(0.957, 0.867, 0.753), heat * 0.55 * exp(-up / (high * 0.35)));
	float masks[LAYERS] = float[](0.0, 0.0, 0.0, 0.0, 0.0);
	for (int k = 0; k < FLAMES; k++) {
		vec4 f = flames[k];
		if (up < 0.0 || up >= f.y || abs(p.x - f.x) > gap * 1.6) {
			continue;
		}
		for (int i = 0; i < LAYERS; i++) {
			float tall = f.y * (1.0 - float(i) * 0.17) * clamp(heat * 1.5 - float(i) * 0.13, 0.0, 1.0);
			if (up >= tall) {
				break;
			}
			float v = up / tall;
			// Short flames stand straight and slim, tall ones lean and fill out.
			float full = clamp(tall / (high * 0.45), 0.0, 1.0);
			float sway = gap * 0.42 * full * v * v * sin(v * 2.4 + f.z) * (1.0 - strain) + f.w * v;
			float half_width = gap * mix(0.36, 0.60, full) * (1.0 - float(i) * 0.15);
			half_width *= mix(pow(1.0 - v, 1.55) * (1.0 + 2.6 * v), 1.0 - v, strain);
			masks[i] = max(masks[i], smoothstep(-0.7, 0.7, half_width - abs(p.x - f.x - sway)));
		}
	}
	for (int i = 0; i < LAYERS; i++) {
		color = mix(color, tone(i), masks[i]);
	}
	COLOR = vec4(color, 1.0);
}
