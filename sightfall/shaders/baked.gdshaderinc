// Light worked out in Blender beforehand, so that it costs one texture read.
// rgb is what the stage lights do, alpha what the fire along the lane does.
// Both are stored as a square root, which keeps the dark parts smooth.
// There is one picture for each of the two camera places, because polished
// wood, brass and lacquer look different from each.

uniform float view = 0.0; // 0 at the keys, 1 at the menu
uniform vec3 flame = vec3(1.0, 0.42, 0.13);
uniform vec3 lamps = vec3(1.0);
uniform vec3 tint = vec3(1.0);
uniform vec3 burst = vec3(0.0); // what goes off in the sky

#include "shown.gdshaderinc"

vec3 lit(vec4 t) {
	t *= t;
	return (t.rgb * (lamps + burst) + t.a * flame * tint) * 4.0;
}
