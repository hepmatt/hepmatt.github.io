// The pattern of the lane: brass strings, one between every two white keys that
// touch, and a dark inlay below each black key. Far away it fades out.

#include "shown.gdshaderinc"

uniform float whites = 7.0;
uniform float first_white = 0.0; // 0 for C, 1 for D ...
uniform vec2 area = vec2(9.0, 30.0);
// In Arcade the path to each white key has the color of its letter, from C.
uniform vec3 tints[7];
uniform float tinted = 0.0;

float line(float x, float width, float soft) {
	return 1.0 - smoothstep(width, width + soft, abs(x));
}

// uv.y is 0 at the far end and 1 at the keys, step_ is how much uv.x * whites
// changes from one pixel to the next.
void pattern(vec2 uv, float step_, out float inlay, out float black, out vec3 path) {
	float x = uv.x * whites;
	float unit = area.x / whites;
	float soft = max(step_, 0.0001) * 1.2;
	float near = floor(x + 0.5);
	float degree = mod(near + first_white, 7.0);
	float octave = 1.0 - min(1.0, min(degree, 7.0 - degree));
	float half_step = 1.0 - min(1.0, abs(degree - 3.0));
	float haze = smoothstep(0.0, 0.10, uv.y);
	inlay = line((x - near) * unit, 0.010 + 0.012 * octave, soft * unit) * (0.30 + 0.5 * octave + 0.2 * half_step) * haze;
	black = (1.0 - octave) * (1.0 - half_step) * line(x - near, 0.31, soft);
	float middle = 1.0 - 0.75 * smoothstep(0.0, 0.5, abs(fract(x) - 0.5));
	path = tints[int(mod(floor(min(x, whites - 0.01)) + first_white, 7.0))] * tinted * haze * middle * (1.0 - black * 0.9);
}
