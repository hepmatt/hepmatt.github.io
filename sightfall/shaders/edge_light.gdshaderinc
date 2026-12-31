// What a light picture can't hold because it changes with the camera: the shine
// of the strongest lamp, and the thin bright line that the lamps and the fire
// behind somebody draw along their outline. It lifts the performer off the dark.
// Goes after baked.gdshaderinc.

uniform vec3 key = vec3(0.38, 0.74, 0.55); // towards the strongest lamp

varying vec3 facing;
varying vec3 looking;
varying flat vec3 lamp;
varying flat vec3 fire;
varying flat vec3 above;

// For the end of vertex(). A function may not write to a varying.
#define FIND_EDGES \
	facing = MODELVIEW_NORMAL_MATRIX * NORMAL; \
	looking = -(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz; \
	lamp = normalize((VIEW_MATRIX * vec4(key, 0.0)).xyz); \
	fire = normalize((VIEW_MATRIX * vec4(-0.85, 0.35, 0.4, 0.0)).xyz); \
	above = normalize((VIEW_MATRIX * vec4(0.2, 0.9, -0.5, 0.0)).xyz);

float shine(float gloss) {
	vec3 n = normalize(facing);
	vec3 e = normalize(looking);
	float edge = 1.0 - abs(dot(n, e));
	return gloss * (0.35 * pow(max(dot(n, normalize(lamp + e)), 0.0), 4.0 + 28.0 * gloss) + 0.10 * edge * edge * edge);
}

// c: the color of the surface, fuzz: how much of the line has it.
vec3 edge_light(vec3 c, float fuzz) {
	vec3 n = normalize(facing);
	float edge = 1.0 - abs(dot(n, normalize(looking)));
	edge *= edge * edge;
	vec3 from = lamps * vec3(1.0, 0.95, 0.88) * 0.32 * max(dot(n, above) * 0.7 + 0.3, 0.0);
	from += flame * tint * 1.3 * max(dot(n, fire) * 0.7 + 0.3, 0.0);
	return edge * from * mix(vec3(0.16), c + 0.03, fuzz);
}
