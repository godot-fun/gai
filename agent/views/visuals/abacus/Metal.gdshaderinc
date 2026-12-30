// Common studio rig for the ferrules, wire and carved metalwork.
float sparkle(vec3 r, vec3 direction, float hardness) {
	return pow(max(0.0, dot(r, normalize(direction))), hardness);
}

float hash21(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float stone_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(cell), hash21(cell + vec2(1.0, 0.0)), f.x),
			mix(hash21(cell + vec2(0.0, 1.0)), hash21(cell + 1.0), f.x), f.y);
}

vec3 brass(vec3 n, vec3 r, float polish) {
	float key = max(0.0, dot(n, normalize(vec3(-0.6, 0.85, 0.62))));
	float strip = exp(-abs(r.y - 0.42 + r.x * 0.23) * 10.0);
	float reflected = 0.5 + 0.5 * sin(r.x * 8.0 - r.y * 9.0 + 1.8);
	float shine = sparkle(r, vec3(-0.4, 0.65, 0.57), 12.0) + 0.78 * sparkle(r, vec3(0.65, -0.4, 0.4), 28.0);
	vec3 gold = mix(vec3(0.17, 0.058, 0.028), vec3(0.98, 0.65, 0.30), 0.22 + 0.5 * key + 0.32 * reflected);
	return gold * polish + vec3(1.0, 0.91, 0.64) * (0.72 * strip + shine + 0.22 * smoothstep(0.52, 1.0, r.y));
}
