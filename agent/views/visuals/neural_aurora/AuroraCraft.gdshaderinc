// Primitives in each object's local plane. The antialias width comes from
// the projected size of the object, including dolly and viewport changes.
float cover(float distance, float aa) {
	return 1.0 - smoothstep(-aa, aa, distance);
}

float stroke(float distance, float width, float aa) {
	return cover(abs(distance) - width, aa);
}

float box_distance(vec2 p, vec2 bounds) {
	vec2 d = abs(p) - bounds;
	return length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0);
}

float segment(vec2 p, vec2 a, vec2 b) {
	vec2 d = b - a;
	return length(p - a - d * clamp(dot(p - a, d) / max(0.0000001, dot(d, d)), 0.0, 1.0));
}

float glow_line(float d, float thickness) {
	return exp(-abs(d) / max(0.0001, thickness));
}

float filament(float d, float thickness, float aa) {
	float width = max(thickness, aa);
	return glow_line(d, width) * thickness / width;
}

float repeat_center(float x, float count) {
	return fract(x * count + 0.5) - 0.5;
}

vec3 flame_color(float hue) {
	return mix(vec3(1.0, 0.205, 0.032), vec3(1.0, 0.691, 0.238), hue);
}

vec3 streetlight(vec2 p, float aa) {
	float d = length(p);
	float lamp = 0.27 * glow_line(d, 0.062) + 0.94 * filament(d, 0.021, aa);
	float star = filament(p.y, 0.0032, aa) * glow_line(p.x, 0.068);
	star += filament(p.x, 0.0044, aa) * glow_line(p.y, 0.046);
	return flame_color(0.32) * lamp + vec3(1.0, 0.79, 0.55) * star * 0.48;
}
