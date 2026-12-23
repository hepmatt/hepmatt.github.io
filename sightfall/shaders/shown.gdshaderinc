// The Compatibility renderer takes a shader's colors as they are stored in a
// picture, the richer ones take them as amounts of light. Shaders here always
// work with light, and pass their result through this.

vec3 shown(vec3 light) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return mix(light * 12.92, 1.055 * pow(max(light, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055, step(0.0031308, light));
#else
	return light;
#endif
}
