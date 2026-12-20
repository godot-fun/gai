shader_type canvas_item;
render_mode unshaded;
#include "res://agent/views/visuals/matrix_rain/MatrixThunder.gdshaderinc"
#include "res://agent/views/visuals/matrix_rain/MatrixPaper.gdshaderinc"

uniform bool light_mode;
varying flat vec4 strike;
varying flat float age;
varying flat float width;
varying flat float height;
varying flat float extent;
varying flat vec4 roots;
const vec3 SPLITS = vec3(0.17, 0.36, 0.54);

float noise(float x) {
	return fract(sin(x * 17.13) * 1375.68) - 0.5;
}

float arc(float t, float seed) {
	float k = floor(t);
	return mix(noise(k + seed), noise(k + seed + 1.0), fract(t));
}

float channel(float t, float seed) {
	float path = arc(4.0 * t, seed) * 0.295 + arc(t * 13.0, seed + 7.0) * 0.116;
	path += arc(t * 39.0, seed + 15.0) * 0.041 + arc(t * 107.0, seed + 51.0) * 0.015;
	return (path + arc(t * 229.0, seed + 103.0) * 0.006) * (1.0 - t * t);
}

// Start exactly on the main conductor. Subtract the offset at zero so
// none of the smaller discharges float away from their branching point.
float tendril(float t, float x, float start, float origin, float side, float seed) {
	float end = start + 0.28 + side * 0.06;
	if (t < start || t >= end) { return 0.0; }
	float u = t - start;
	float fork = origin + u * 0.805 * side;
	fork += (arc(u * 21.0, seed + 62.0 * side) - noise(seed + 62.0 * side)) * 0.055;
	fork += (arc(u * 93.0, seed + 8.0 * side) - noise(seed + 8.0 * side)) * 0.014;
	float d = abs(x - fork) * width;
	float tapered = 1.0 - smoothstep(start + 0.05, end, t);
	return (exp2(-d * 0.94) + exp2(-d * 0.19) * 0.19) * tapered;
}

void vertex() {
	strike = impacts[INSTANCE_ID];
	age = lightning_age(strike);
	width = storm.z * 0.86;
	height = max(strike.y * storm.y, 1.0);
	width = min(width, 0.68 * height);
	roots = vec4(0.0);
	if (strike.w > 4.5) {
		width = min(storm.x * 0.65, height * 0.96);
		float seed = floor(strike.z * 31.0);
		float side = noise(seed + 32.0) > 0.0 ? 1.0 : -1.0;
		roots = vec4(channel(SPLITS.x, seed), channel(SPLITS.y, seed), channel(SPLITS.z, seed), side);
	}
	// Leave space beyond the antler for the light to decay in every direction.
	extent = height + (strike.w == 4.0 ? width * 0.38 : 0.0);
	VERTEX = vec2(strike.x * storm.x, extent * 0.5) + VERTEX * vec2(width, extent) * float(age < 0.85 && strike.w > 0.0);
}

void fragment() {
	float seed = floor(strike.z * 31.0);
	float y = UV.y * extent;
	float t = min(1.0, y / height);
	float axis;
	if (strike.w > 4.5) {
		axis = channel(t, seed);
	} else {
		float k = arc(t * 5.0, seed) * 0.40 + arc(t * 14.0, seed + 5.0) * 0.15 + arc(t * 53.0, seed + 30.0) * 0.035;
		axis = k * (1.0 - t * t);
	}
	float d = (UV.x - 0.5 - axis) * width;
	float radius = length(vec2(d, max(y - height, 0.0)));
	float trunk = exp2(-radius * 0.81) + exp2(-radius * 0.096) * 0.36;
	float branch;
	float glow = strike.w > 4.5 ? cloud_glow(age) : lightning_glow(age);
	glow *= 1.0 - smoothstep(0.0, 0.15, t - age * 18.0);
	if (strike.w > 4.5) {
		branch = tendril(t, UV.x - 0.5, SPLITS.x, roots.x, roots.w, seed);
		branch += tendril(t, UV.x - 0.5, SPLITS.y, roots.y, -roots.w, seed);
		branch += 0.75 * tendril(t, UV.x - 0.5, SPLITS.z, roots.z, roots.w, seed);
		trunk += exp2(-radius * 0.049) * 0.19;
		glow *= 1.0 - smoothstep(0.67, 1.0, t);
	} else {
		float fork = abs(d - width * (t - 0.42) * 0.71 - arc(t * 56.0, seed + 9.0) * 12.0);
		branch = exp2(-fork * 1.13) * smoothstep(0.40, 0.45, t) * (1.0 - smoothstep(0.47, 0.83, t));
		if (strike.w < 3.5) {
			glow *= 1.0 - smoothstep(0.94, 1.0, t);
		} else {
			vec2 impact = vec2((UV.x - 0.5) * width, y - height) / max(width, 1.0);
			trunk += exp2(-dot(impact, impact) * 125.0) * 0.67;
		}
	}
	float strength = min(1.0, trunk + 0.66 * branch) * glow;
	if (strength < 0.001) { discard; }
	vec3 tint = strike.w > 2.5 ? vec3(1.0,0.32,0.16) : (strike.w > 1.5 ? vec3(0.23,1.0,0.65) : vec3(0.32,0.70,1.0));
	if (strike.w > 3.5) { tint = vec3(0.60, 0.89, 1.0); }
	tint = light_mode ? tint * 0.6 : mix(tint, vec3(1.0), min(trunk, 1.0));
	COLOR = vec4(tint, strength * COLOR.a * ink_space(SCREEN_UV, SCREEN_PIXEL_SIZE));
}
