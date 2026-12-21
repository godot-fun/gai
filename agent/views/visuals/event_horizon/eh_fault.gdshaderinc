// The screen and the chips follow the same fractures. The seed stays
// fixed until the display has completely recovered between orbits.
uniform vec4 u_glass = vec4(0.0);
const float SPOKES = 15.0;

float spoke_offset() {
	return 0.65 + 8.0 * u_glass.w;
}

float spoke_twist(float angle, float r) {
	return 0.17 * r + 0.082 * sin(3.0 * angle + 4.0 * u_glass.w);
}

// Stress rises first at the rim. Adjacent sectors share the same fault
// line, including the last one across the polar seam. Linear interpolation
// between the knots produces sharp changes of slope in the broken edge.
float splinter(float seed, float along) {
	vec2 key = vec2(seed, floor(along));
	return mix(eh_hash12(key), eh_hash12(key + vec2(0.0, 1.0)), fract(along)) - 0.5;
}

// The boundaries are ordered even after the knots are displaced.
// Each sector can therefore find its two neighbours in constant time.
vec3 spoke(float i, float r) {
	float k = mod(i, SPOKES) + 79.0 * u_glass.w;
	vec3 h = eh_hash33(vec3(k, 1.33, 0.27));
	float jog = 0.50 * (h.r - 0.5) + 0.17 * splinter(k, r * 3.7);
	jog += 0.046 * splinter(k + 3.15, r * 9.5) + 0.007 * splinter(k + 17.0, r * 93.0);
	return vec3(i + jog, h.gb);
}
