shader_type spatial;
render_mode cull_disabled, unshaded;
// Stage velvet, with its light painted in: footlights that follow the fire
// and a soft pool from above. Cheap enough to fill the screen on any chip.

uniform vec3 color : source_color = vec3(0.10, 0.46, 0.33);
uniform float fire = 0.3;
uniform float cold = 0.0;

varying vec3 at;
varying vec3 way;

void vertex() {
	at = VERTEX;
	way = NORMAL;
}

void fragment() {
	vec3 n = normalize(way);
	float sheen = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 1.6);
	float deep = smoothstep(-0.1, 1.5, at.z); // the back of a fold gets little light
	float foot = exp(-at.y * 0.16) * exp(-pow(at.x / 26.0, 2.0));
	float top = exp(-pow((at.x - 14.0) / 13.0, 2.0)) * smoothstep(0.0, 9.0, at.y);
	float left = 0.5 + 0.5 * n.x;
	vec3 warm = mix(vec3(1.0, 0.50, 0.20), vec3(0.35, 0.55, 1.0), cold);
	vec3 light = warm * foot * (0.12 + 1.1 * fire) * (0.35 + 0.65 * left);
	light += vec3(0.75, 0.95, 0.90) * (0.10 + 0.55 * top) * (0.4 + 0.6 * (1.0 - left));
	ALBEDO = 1.6 * color * light * (0.25 + 0.75 * deep) * (0.55 + 1.5 * sheen);
}
