#include "res://agent/views/visuals/abacus/Shockwave.gdshaderinc"

// Compression, contact flash, signed seconds from the latch and intensity.
// Coordinate the reflected light in the different 3D stages without TIME.
uniform vec4 strike_light;

float eclipse() {
	float t = strike_light.z;
	float dip = smoothstep(-0.259, -0.083, t) * (1.0 - smoothstep(-0.052, 0.039, t));
	return strike_light.x * (0.43 + 0.57 * dip);
}

// At the instant before ignition only the gilded outlines and the
// suspended weld carry current. These are bound to the moving meshes.
float arrest() {
	float t = strike_light.z;
	return strike_light.w * smoothstep(-0.087, -0.004, t) * (1.0 - smoothstep(0.003, 0.031, t));
}

// The moving front travels from the hub to the outside ferrules. A second
// pair of glints travels round the rails from the clasp to the middle rod.
vec2 reflection_at(float radius, float column) {
	float t = strike_light.z;
	float front = exp(-abs(radius - 2.0 * shock_radius(t)) * 1.15);
	float glint = exp(-abs((4.5 - abs(column)) - (t - 0.057) * 8.73) * 3.62);
	float lit = smoothstep(-0.008, 0.021, t) * (1.0 - smoothstep(0.63, 0.96, t));
	return vec2(front, glint) * lit * strike_light.w;
}
