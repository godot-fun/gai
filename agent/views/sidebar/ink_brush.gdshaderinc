#include "res://agent/views/sidebar/sky_math.gdshaderinc"

uniform vec4 accent : source_color;
uniform vec4 mineral : source_color;
uniform float radius;
uniform float seconds;
uniform float origin;

float noise_ink(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}

// Broad pools of pigment break up into fine, dry brush marks across the grain.
float pigment(vec2 p) {
	return 0.55 * noise_ink(p) + 0.30 * noise_ink(p * 2.63 + 9.5) + 0.15 * noise_ink(p * 6.71);
}

float paper_depth(vec2 point, vec2 size) {
	vec2 q = abs(point - size * 0.5) - size * 0.5 + radius;
	return radius - length(max(q, 0.0)) - min(max(q.x, q.y), 0.0);
}

vec3 ink_gold() {
	return night ? vec3(1.0, 0.84, 0.49) : vec3(0.85, 0.49, 0.13);
}
