// A frost front follows the distance through three generations of a
// crystal. The ribs are indexed in a 60 degree basis, so the small needles
// cannot appear until the branch they grow from reaches their junction.
vec3 frost_ferns(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	float t = signal_time;
	float density = plate_at(uv, 4.3);
	float glaze = fractal_noise(p / 137.0);
	float grain = random_noise(p / 1.38);
	float etch = value_noise(p / 5.4);
	float wet = 0.5 + 0.5 * sin(0.78 * t + 5.2 * glaze - 0.012 * p.x + 0.018 * p.y);
	vec2 ripple = vec2(value_noise(p / 34.0), value_noise(p / 51.0 + 37.6));
	vec2 q = (p + 7.7 * ripple + 43.0 * vec2(glaze, value_noise(p / 188.0))) / 223.0;
	vec2 lattice = floor(q);
	vec3 ice = vec3(0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 cell = lattice + vec2(float(x), float(y));
			float seed = random_noise(cell + 14.0);
			float tilt = random_noise(cell + 28.0);
			vec2 place = cell + 0.5 + 0.39 * (vec2(seed, tilt) - 0.5);
			vec2 offset = q - place;
			if (dot(offset, offset) > 1.36) continue;
			vec2 leaf = turn(offset * 223.0, 4.6 * tilt + 1.24 * sin(cell.x * 1.63 + cell.y));
			float u = leaf.x + 157.0;
			float v = abs(leaf.y + 0.0037 * leaf.x * leaf.x * (seed - 0.51) + 25.0 * (glaze - 0.56));
			float s = v * 1.1547;
			float r = u - (0.44 + 0.25 * tilt + 0.00097 * s) * s;
			r += 3.75 * sin(0.063 * r + seed * 12.0);
			float pitch = 13.0 + seed * 13.0;
			float row = floor(r / pitch + 0.5);
			float id = random_noise(cell * 29.0 + vec2(row, sign(leaf.y)));
			float branch = r - pitch * row;
			float width = (93.0 + 122.0 * id) * (0.53 + 0.47 * sin(clamp(row * pitch / 351.0, 0.0, 1.0) * PI));
			float rim = abs(branch) + 0.067 * s;
			float side = s + min(branch, 0.0);
			float space = 3.6 + 2.0 * id;
			float tooth = abs(fract((side + id * 2.6 + 0.72 * etch) / space + 0.5) - 0.5) * space;
			float trace = min(v * 0.44, min(abs(branch) * 0.73 + 0.23, tooth + 0.34 + 0.083 * abs(branch)));
			float cut = (1.0 - smoothstep(0.39, 1.36, dot(offset, offset))) * (0.54 + 0.54 * grain + 0.36 * etch);
			cut *= 1.0 - smoothstep(width - 44.0, width + 8.0, s + 1.28 * abs(branch) + 19.0 * (etch - 0.5));
			float phase = 0.75 * t + 6.28 * seed + 0.58 * sin(0.57 * t + tilt * 8.0);
			float front = 179.0 + 151.0 * sin(phase) + 83.0 * wet + density * 40.0;
			float path = u + 0.45 * s + 4.15 * abs(branch) + 8.4 * tooth - 19.0 * id + 15.0 * (glaze - etch);
			float growth = smoothstep(-9.0, 21.0, front - path);
			float thaw = smoothstep(-69.0, 28.0, front - path);
			float bevel = exp(-(1.43 - 0.83 * thaw) * trace * trace);
			float crystal = exp(-0.022 * rim * rim);
			float reflection = 0.5 + 0.5 * cos(phase * 1.93 + tilt * 5.4 + 0.046 * u + 0.19 * s + 2.1 * id);
			float split = 0.5 + 0.5 * cos(0.096 * u + 0.104 * s + 0.51 * branch - 1.58 * t + seed * 6.28);
			float shine = bevel * (0.41 + 0.92 * reflection) + 0.22 * split * crystal;
			ice += cut * vec3(0.023 + 0.18 * thaw + crystal * (0.09 + 0.14 * growth),
				shine * (0.075 + 0.87 * growth), 0.26 * crystal * split + 0.31 * (thaw - growth));
		}
	}
	float mist = 0.54 + 0.46 * cos(dot(p, vec2(0.013, -0.018)) + 4.1 * glaze + 0.72 * t);
	ice.y *= 0.57 + 0.64 * smoothstep(0.34, 0.67, glaze + 0.16 * sin(1.1 * t + q.x * 1.68));
	float body = 1.0 - exp(-ice.x * 0.99 - 0.18 * glaze - 0.26 * mist - density * 0.78);
	vec3 under = stock(vec3(0.008, 0.024, 0.10), vec3(0.96, 0.99, 1.0));
	vec3 bloom = stock(vec3(0.085, 0.59, 0.81), vec3(0.17, 0.49, 0.84));
	vec3 silver = stock(vec3(0.87, 0.97, 1.0), vec3(0.014, 0.071, 0.32));
	vec3 backing = mix(under, bloom, body) + stock(vec3(0.133, 0.014, 0.27), vec3(-0.06, -0.19, 0.04)) * (ice.z + mist * glaze);
	return mix(backing, silver, 1.0 - exp(-1.73 * ice.y)) + stock(vec3(0.10, 0.14, 0.15), vec3(0.075, 0.11, 0.12)) * ice.z;
}

// The gap between the two nearest cooling fronts is the depth of the
// fault. A second, finer network is only exposed where the crust is thin.
float fault_depth(vec2 q) {
	vec2 base = floor(q);
	vec2 f = q - base;
	vec2 nearest = vec2(4.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 tile = vec2(float(x), float(y));
			vec2 id = base + tile;
			vec2 delta = tile + 0.17 + 0.66 * vec2(random_noise(id), random_noise(id + 14.0)) - f;
			float distance_sq = dot(delta, delta);
			nearest.y = min(nearest.y, max(distance_sq, nearest.x));
			nearest.x = min(nearest.x, distance_sq);
		}
	}
	return sqrt(nearest.y) - sqrt(nearest.x);
}

vec3 basalt_rift(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	float t = signal_time;
	float light = plate_at(uv, 4.2);
	float ash = fractal_noise(p / 16.0);
	float heave = fractal_noise(p / 151.0 + 0.076 * vec2(sin(0.76 * t), cos(0.63 * t)));
	float press = 0.55 * sin(0.84 * t - 0.014 * p.x + 0.026 * p.y + 4.2 * heave)
		+ 0.45 * cos(0.025 * p.x + 0.016 * p.y + 0.67 * t + 2.8 * ash);
	vec2 w = vec2(heave, fractal_noise(p / 89.0 + 7.1));
	vec2 q = turn(p + 96.0 * (w - 0.5) + 12.4 * (ash - 0.5), -0.54);
	q += vec2(1.79, -1.38) * press;
	float gap = fault_depth(q / vec2(173.0, 111.0));
	float split = fault_depth(q / 38.0 + 64.0);
	float heat = smoothstep(0.048, 0.95, heave + 0.42 * press + 0.31 * light);
	float depth = gap - 0.014 - 0.111 * heat * heat + 0.041 * (ash - 0.5);
	float opening = 1.0 - smoothstep(-0.022, 0.025, depth);
	float cracks = exp(-17.0 * split) * smoothstep(0.16, 0.83, heat - 0.33 * gap + 0.24 * ash);
	float radiance = exp(-5.8 * max(depth, 0.0)) * (0.19 + 0.81 * heat);
	vec2 current = q / vec2(53.0, 24.0);
	float flow = fractal_noise(current + vec2(-0.41, 0.08) * t + 0.56 * w);
	float fold = sin(0.39 * q.y + 0.086 * q.x + 5.8 * heave + 2.3 * flow);
	float rock = smoothstep(0.0, 0.13, depth) * (0.21 + 0.41 * ash + 0.22 * heave + 0.116 * fold);
	rock += 0.063 * smoothstep(0.0, 0.051, split);
	vec3 normal = normalize(vec3(-dFdx(rock), -dFdy(rock), 0.078 / pattern_scale));
	float rim = max(dot(normal, normalize(vec3(0.65, -0.68, 0.34 + 0.26 * press))), 0.0);
	float glass = smoothstep(0.61, 1.0, rim) * (0.37 + 0.53 * ash);
	float coal = 0.061 + 0.36 * rock + 0.46 * rim + 0.35 * ash + 0.24 * press;
	vec3 shell = stock(vec3(0.002, 0.006, 0.018) + vec3(0.149, 0.172, 0.199) * coal * coal + vec3(0.147, 0.13, 0.112) * glass,
		mix(vec3(0.99, 0.87, 0.71), vec3(0.25, 0.20, 0.23), clamp(1.26 - coal, 0.0, 1.0)));
	float temp = clamp(radiance * 0.25 + opening * (0.11 + 0.89 * flow + 0.18 * fold) + 0.63 * cracks, 0.0, 1.0);
	vec3 lava = vec3(1.0, 0.14, 0.003) * smoothstep(0.02, 0.47, temp)
		+ vec3(0.19, 0.91, 0.26) * smoothstep(0.44, 1.0, temp);
	lava += vec3(0.69, 0.11, 0.022) * radiance * (0.53 + 0.76 * rim + 0.36 * fold);
	return stock(shell + lava + light * vec3(0.41, 0.18, 0.11),
		mix(shell, vec3(0.29, 0.025, 0.023) + 0.78 * lava, smoothstep(0.01, 0.237, temp)) - 0.33 * light);
}

vec2 coral_tide(vec2 low) {
	return vec2(sin(low.x + 1.7 * sin(low.y) + 0.72 * signal_time), cos(low.y - 1.3 * sin(low.x) - 0.63 * signal_time));
}

// A narrow band of wave numbers produces branching labyrinths. Carry the
// field gradient through the sum to keep the coral ridges at a nearly
// constant width as neighbouring channels connect and pinch shut.
vec3 coral_labyrinth(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	float t = signal_time;
	float ink = plate_at(uv, 4.3);
	vec2 low = p / 103.0;
	vec2 tide = coral_tide(low);
	vec2 q = (p + 11.0 * tide) / 12.0;
	float wave = 0.0;
	vec2 gradient = vec2(0.0);
	vec2 axis = vec2(0.86, 0.51);
	for (int i = 0; i < 15; i++) {
		float f = float(i);
		float phase = dot(q, axis) + 31.87 * f + 0.36 * t * sin(5.1 * f + 0.6);
		wave += sin(phase);
		gradient += cos(phase) * axis;
		axis = vec2(-0.73737 * axis.x - 0.67549 * axis.y, 0.67549 * axis.x - 0.73737 * axis.y);
	}
	wave += 1.16 * ink + 0.57;
	float field = wave * inversesqrt(wave * wave + dot(gradient, gradient) + 0.84);
	float pulse = 0.5 + 0.5 * sin(low.x * 0.45 - low.y * 1.14 + 0.81 * t + tide.y);
	// Interlocking banks grow on the positive half of the field. Sample
	// the septa along the most nearly tangential axes of the local fold.
	vec2 direction = gradient * inversesqrt(dot(gradient, gradient) + 0.64);
	vec2 rib_arg = q * 10.9 + 0.97 * direction * field + 0.43 * sin(4.1 * q.yx);
	vec2 comb = 0.5 + 0.5 * cos(rib_arg);
	float balance = smoothstep(0.12, 0.57, abs(direction.y) - 0.48 * abs(direction.x));
	float flutes = mix(comb.y, comb.x, balance);
	float pores = value_noise(p / 2.2 + 0.32 * tide);
	float colony = field + 0.032 * (flutes - 0.5) + 0.32 * (pulse - 0.43);
	float inside = exp(-4.15 * (colony - 0.054) * (colony - 0.054));
	float foot = smoothstep(-1.02, 0.06, colony);
	float face = smoothstep(-0.37, 0.78, colony);
	float summit = smoothstep(0.32, 1.05, colony);
	float side = inside * (flutes - 0.5);
	vec2 teeth = mix(vec2(0.0, sin(rib_arg.y)), vec2(sin(rib_arg.x), 0.0), balance);
	vec3 normal = normalize(vec3((-1.68 * direction + 0.118 * teeth) * inside, 0.74 - 0.29 * inside));
	float light = max(dot(normal, vec3(-0.69, -0.58, 0.43)), 0.0);
	float sheen = pow(max(0.0, dot(normal, normalize(vec3(-0.46, -0.54, 0.76)))), 11.0);
	vec3 base = stock(vec3(0.078, 0.013, 0.18), vec3(0.55, 0.17, 0.42));
	vec3 wall = mix(vec3(0.47, 0.024, 0.51), vec3(0.85, 0.107, 0.175), pulse);
	vec3 crest = mix(vec3(0.86, 0.175, 0.46), vec3(1.0, 0.64, 0.27), 0.53 + 0.47 * sin(low.x + 0.8 * low.y + 0.72 * t));
	if (light_stock()) {
		crest = 0.58 * crest + 0.45 * vec3(0.92, 0.93, 0.97);
	}
	vec3 tissue = mix(base, wall, foot);
	tissue = mix(tissue, crest, face);
	tissue *= 0.56 + 0.55 * light + 0.23 * pores + 0.26 * side;
	tissue += vec3(0.136, 0.166, 0.2) * summit + vec3(0.45, 0.38, 0.26) * sheen * foot;
	tissue += vec3(0.123, 0.084, 0.025) * side + vec3(0.04, 0.055, 0.31) * (1.0 - foot) * pulse;
	tissue += vec3(0.095, 0.093, 0.054) * exp(-148.0 * (colony - 0.43) * (colony - 0.43)) * (0.37 + flutes);
	return tissue + stock(vec3(0.11, 0.36, 0.47), vec3(-0.35, -0.45, -0.16)) * ink;
}
