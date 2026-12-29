// World x runs across the screen, z away from the viewer. Each texel covers
// a square in world space. Lighting and camera rays share this coordinate system.
const vec2 FIELD_SIZE = vec2(40.0, 30.0);
const vec2 FIELD_OFFSET = vec2(20.0, 0.0);
// Negative half of the lighting channel spans 2.5 height units.
const float SHADOW_RANGE = 5.0;
const vec3 SUN_DIRECTION = vec3(0.465, 0.139, 1.0);

vec2 field_uv(vec2 world) {
	return (world + FIELD_OFFSET) / FIELD_SIZE;
}

// Two UNORM8 channels retain sub-texel height precision in Compatibility mode.
// The decoding is affine, so it also works on bilinearly filtered samples.
vec2 pack_height(float h) {
	float scaled = clamp((h + 0.5) / 3.0, 0.0, 1.0) * 255.0;
	return vec2(floor(scaled) / 255.0, fract(scaled));
}

float unpack_height(vec2 rg) {
	return 3.0 * (rg.x + rg.y / 255.0) - 0.5;
}

// Shared by the height bake and the sand transport model. Positive distance
// from this spine is the sunlit, windward face. Wind blows towards -x.
float crest_x(float z) {
	float v = 6.0 - z;
	return -1.69 + 0.235 * v - 0.57 * sin(v * 1.56) + 0.12 * sin(v * 0.9) + 0.018 * sin(5.25 * z + 1.3) +
	       0.006 * sin(11.2 * z);
}

float crest_height(float z) {
	float v = 6.0 - z;
	return 1.90 - 0.058 * v * v + 0.025 * sin(z * 1.9) + 0.007 * cos(4.9 * z);
}

float horn_x(float z) {
	return 3.45 - 0.71 * sin(1.8 * z);
}

float horn_height(float z) {
	return 1.36 - 0.21 * (z - 4.15) * (z - 4.15);
}
float hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}
