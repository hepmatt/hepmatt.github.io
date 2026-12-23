shader_type spatial;
// Black lacquer inlaid with brass.

#include "lane.gdshaderinc"

uniform float ember = 0.0;
uniform float cold = 0.0;

void fragment() {
	float far = clamp(UV.y, 0.0, 1.0); // smoothed edges can lie just outside
	float inlay;
	float black;
	vec3 path;
	pattern(UV, fwidth(UV.x * whites), inlay, black, path);
	ALBEDO = shown(mix(mix(vec3(0.016, 0.018, 0.019), vec3(0.005), black * 0.85), vec3(0.62, 0.42, 0.18), inlay));
	METALLIC = inlay;
	ROUGHNESS = mix(0.16 + 0.05 * black, 0.32, inlay);
	SPECULAR = 0.6;
	CLEARCOAT = 0.6;
	CLEARCOAT_ROUGHNESS = 0.05;
	vec3 warm = mix(vec3(1.0, 0.36, 0.08), vec3(0.25, 0.42, 0.7), cold);
	EMISSION = shown(vec3(0.62, 0.40, 0.15) * inlay * (0.10 + 0.25 * far) + path * (0.02 + 0.16 * pow(far, 4.0)) + warm * pow(far, 14.0) * (0.03 + ember * 0.22));
}
