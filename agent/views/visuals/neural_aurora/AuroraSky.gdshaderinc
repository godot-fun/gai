// A field of paper lanterns. Perspective separates the slow cloud of distant
// lights from the larger lamps that climb past the edge of the frame.
vec2 lantern(float id, vec2 uv, out vec3 hue, out float power) {
	float t = visit_time;
	bool coast = int(act.x) == HORIZON;
	float depth = hash21(vec2(id, 8.9 + act.z));
	float seed = hash21(vec2(id + act.z, 42.8));
	float side = mod(id, 2.0) * 2.0 - 1.0;
	float height = fract(id * 0.38197 + act.z + (0.063 + 0.087 * depth) * t);
	float height_scale = coast ? SHORE + 0.614 : 1.18;
	float y = (coast ? SHORE : 0.59) - height_scale * height;
	float x = (0.063 + 0.936 * seed) * 0.5 * extent.x;
	if (coast) {
		x *= 0.346 + 0.74 * smoothstep(0.0, 1.0, height);
	} else {
		x = mix(x, 0.45 * extent.x, 0.42 * exp(-y * y * 15.6));
	}
	float gust = sin(id * 11.76 + t * 1.21);
	x += 0.026 * gust + 0.081 * sin(height * 6.1 + id * 1.27);
	float size = (0.012 + 0.064 * depth * depth * depth) * (0.79 + 0.29 * height);
	float u = uv.x;
	float v = uv.y * 2.0 - 1.0;
	float width = 0.392 - 0.126 * u + 0.057 * sin(PI * u);
	float arch = v * v * (0.073 - 0.113 * smoothstep(0.61, 0.96, u));
	vec2 paper = vec2(width * v, u - 0.54 + arch);
	paper = turn(0.197 * gust + 0.071 * sin(t * 2.31 + seed)) * paper;
	hue = mix(vec3(0.89, 0.069, 0.019), vec3(1.0, 0.43, 0.038), seed);
	power = smoothstep(0.0, 0.134, height) * (1.0 - smoothstep(0.846, 1.0, height));
	power *= (0.46 + 0.59 * depth) * (0.82 + 0.16 * sin(9.13 * t + id * 63.1));
	return vec2(side * x, y) - origin + paper * size;
}

vec3 lantern_light(vec2 uv, vec3 hue) {
	float u = uv.x;
	float v = uv.y * 2.0 - 1.0;
	float seam = thread(abs(v) - 0.436, 0.068) + thread(abs(v) - 0.91, 0.051);
	float base = thread(u - 0.946, 0.029) + thread(u - 0.042, 0.027) * 0.62;
	float silk = 0.121 + 0.27 * sin(PI * u) + 0.381 * seam;
	float lamp = length(vec2((u - 0.813) * 2.84, 0.94 * v));
	vec3 amber = vec3(1.0, 0.461, 0.059);
	vec3 flame = vec3(1.0, 0.817, 0.387);
	return hue * silk + amber * (0.67 * base + 1.34 * exp(-lamp * 2.13)) + flame * exp(-lamp * lamp * 12.83) * 1.74;
}

// Grazing trajectories. Sampling the same arc at earlier times makes the
// forked tail bend behind each nucleus as it sweeps past the host.
vec2 flyby(float t, float k, float side, float seed) {
	float along = (t - 0.5) * 2.61;
	along += 0.18 * atan(5.9 * along);
	float r = 0.261 + 0.149 * seed;
	float y = side * (r - (0.31 + 0.23 * seed) * along * along);
	float bank = 0.34 * sin(k * 3.33 + act.z * TAU);
	vec2 p = turn(bank) * vec2(along, y);
	p.x *= min(1.0, 0.713 * extent.x);
	return turn(-0.91 * portrait_amount()) * p;
}

vec2 falling_star(float id, vec2 uv, out vec3 hue, out float power) {
	float k = floor(id / 3.0);
	float part = mod(id, 3.0);
	float seed = hash21(vec2(k, 0.63 + act.z));
	float side = mod(k, 2.0) * 2.0 - 1.0;
	float phase = fract((0.231 + 0.069 * seed) * visit_time + k * 0.38197 + act.z);
	float u = uv.x;
	float v = uv.y * 2.0 - 1.0;
	float distance_back = part == 1.0 ? 0.0 : (0.172 + 0.084 * seed) * u;
	float t = phase - distance_back;
	vec2 p = flyby(t, k, side, seed);
	vec2 dir = normalize(flyby(t + 0.001, k, side, seed) - p);
	vec2 across = vec2(-dir.y, dir.x);
	float size = 0.58 + 0.743 * seed;
	vec3 frost = mix(vec3(0.02, 0.741, 1.0), vec3(0.223, 0.069, 1.0), u);
	vec3 fire = mix(vec3(1.0, 0.424, 0.079), vec3(1.0, 0.097, 0.041), u);
	hue = side < 0.0 ? frost : fire;
	power = smoothstep(0.0, 0.31, phase) * (1.0 - smoothstep(0.748, 1.0, phase)) * size;
	if (part == 1.0) {
		p += (dir * (2.0 * u - 1.0) + across * v) * 0.057 * size;
	} else {
		float plasma = 0.11 * u * sin(13.2 * u + k - 3.8 * age);
		float offset = part == 0.0 ? plasma : 0.22 * side + 0.39 * sin(9.61 * u + 0.43 * k - age * 2.09);
		float thickness = part == 0.0 ? 0.012 + 0.087 * u : 0.016 + 0.034 * u;
		p += across * (v + offset) * thickness * size;
		power *= (1.0 - u) * (1.0 - u);
	}
	return p - origin;
}

vec3 falling_star_light(float id, vec2 uv, vec3 hue) {
	float part = mod(id, 3.0);
	float u = uv.x;
	float v = uv.y * 2.0 - 1.0;
	vec3 white = vec3(1.0, 0.923, 0.76);
	if (part == 1.0) {
		vec2 q = 2.0 * uv - 1.0;
		float d = length(q);
		float rays = thread(q.x, 0.013) + thread(q.y, 0.014);
		float flare = exp(-d * 6.72) + 0.54 * rays * exp(-d * 4.1);
		return hue * flare + white * exp(-dot(q, q) * 183.0) * 2.86;
	}
	if (part < 0.5) {
		float wind = noise(vec2(u * 4.73 - 1.53 * age, 14.9 * v + id));
		float dust = noise(vec2(147.0 * u - age * 34.1, 41.7 * v + id));
		float grit = 0.421 * smoothstep(0.709, 0.94, dust);
		float glow = (0.087 + 0.26 * wind * wind + grit) * exp(-abs(v) * 3.61);
		return hue * (glow + 0.369 * thread(v, 0.042)) + white * 0.43 * thread(v, 0.067);
	}
	float sparks = noise(vec2(196.0 * u - age * 46.0, v * 7.15 + id));
	float wick = thread(v, 0.11) * (0.17 + 0.83 * sparks);
	return hue * (wick + smoothstep(0.753, 0.92, sparks) * 0.56);
}
