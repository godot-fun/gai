// Sky and distant shore seen through the open sides of the arcade.
// Directions are measured in the same camera space as the reflected mesh.
vec2 sky_hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.xx + q.yz) * q.zy);
}

float noise_at(vec2 p) {
	return textureLod(grain, p, 0.0).r;
}

float stars(vec2 p, float density, float pixel) {
	vec2 uv = p * density;
	vec2 id = floor(uv);
	vec2 seed = sky_hash(id);
	vec2 d = (fract(uv) - 0.12 - seed * 0.76) / density;
	float r = length(d) / max(pixel, 0.0007);
	float strength = pow(seed.y, 5.0) * (0.66 + 0.34 * sin(seed.x * 73.0 + clock * 1.62));
	return strength * (exp(-1.6 * r*r) + exp(-0.39 * r) * 0.23);
}

float ridge(float x, float row) {
	vec2 q = vec2(x, row);
	float height = noise_at(q * 0.17);
	height += 0.35 * noise_at(q * 0.58);
	height += 0.12 * noise_at(q * 1.84);
	height += 0.043 * noise_at(q * 4.75);
	height += 0.021 * noise_at(q * 12.4);
	return height - 0.74;
}

vec3 landscape(vec2 ray, float pixel) {
	vec2 p = vec2(atan(ray.x), ray.y * inversesqrt(1.0 + ray.x * ray.x));
	float h = p.y;
	float high = smoothstep(0.025, 0.8, h);
	vec3 peak = day ? vec3(0.26, 0.51, 0.76) : vec3(0.009, 0.012, 0.057);
	vec3 upper = day ? vec3(0.58, 0.76, 0.87) : vec3(0.028, 0.136, 0.29);
	vec3 horizon_light = day ? vec3(1.0, 0.81, 0.57) : vec3(0.38, 0.77, 0.93);
	vec3 low = mix(horizon_light, upper, 1.0 - exp(-max(h, 0.0) * 9.0));
	vec3 sky = mix(low, peak, pow(high, 0.55));
	vec2 wind = vec2(clock * 0.006, 0.0);
	vec2 uv = p * vec2(0.37, 0.99) + wind;
	float wisp = noise_at(uv * 0.48);
	float wake = noise_at(uv + 0.083 * wisp);
	float haze = wisp * 0.58 + wake * 0.30 + noise_at(uv * 3.2 + wind) * 0.12;
	float cloud = smoothstep(0.43, 0.70, haze);
	if (day) {
		sky = mix(sky, vec3(1.0, 0.966, 0.86), cloud * 0.86);
	} else {
		sky += mix(vec3(0.17, 0.09, 0.32), skylight(), wake) * (cloud * 0.28 + 0.075 * wisp);
		float glints = stars(p, 28.0, pixel) + 0.47 * stars(p, 64.0, pixel * 0.63);
		sky += vec3(0.82, 0.92, 1.0) * glints * smoothstep(0.055, 0.29, h) * (1.1 - 0.8 * cloud);
	}

	if (h < 0.32) {
		for (int i = 0; i < 3; i++) {
			float row = float(i);
			float x = p.x + lens.x * (0.006 + 0.004 * row);
			float line = (0.103 - 0.068 * row) + ridge(x, row + 0.55) * (0.22 + row * 0.029);
			float under = line - h;
			float fade = 1.0 - smoothstep(-0.16 - 0.06 * row, line, h);
			vec3 rock = day ? vec3(0.094, 0.27, 0.40) : vec3(0.006, 0.019, 0.064);
			vec3 face = mix(rock, horizon_light, (day ? 0.58 : 0.41) - 0.177 * row);
			float cliff = noise_at(vec2(x * 3.5 + h * 0.97, h) + wisp * 0.16);
			face *= 0.76 + wake * 0.24 + cliff * 0.28;
			face += horizon_light * (0.51 - 0.102 * row) * fade;
			sky = mix(sky, face, smoothstep(-pixel, pixel, under));
		}
		vec2 sea = vec2(0.81 * p.x, p.y * 4.0);
		float billow = noise_at(sea + wind * 1.8) * 0.69 + noise_at(2.7 * sea + wind) * 0.31;
		float collection = (1.0 - smoothstep(-0.19, 0.039, h + 0.052 * wisp)) * smoothstep(0.17, 0.79, billow);
		sky = mix(sky, horizon_light, collection * (day ? 0.93 : 0.60));
	}
	return sky;
}

// An eclipsed sun sits just beyond the last visible bay.
vec3 eclipse(vec3 scene, vec2 ray, float pixel) {
	vec2 p = ray - vec2(0.0, 0.083);
	float r = length(p);
	float edge = r - 0.045;
	float angle = atan(p.y, p.x + 0.00001);
	vec3 dawn = day ? vec3(1.0, 0.55, 0.16) : vec3(1.0, 0.74, 0.40);
	vec3 dusk = day ? vec3(1.0, 0.71, 0.28) : vec3(0.52, 0.97, 1.0);
	float reveal = smoothstep(0.0, 0.075, r);
	float depth = smoothstep(0.093, 0.154, length(vec2(ray.x, (ray.y - 0.031) * 0.85)));
	vec3 deep = day ? vec3(0.91, 0.62, 0.41) : vec3(0.062, 0.24, 0.41);
	deep += (day ? vec3(0.10, 0.17, 0.21) : vec3(0.28, 0.38, 0.35)) * exp(-abs(ray.y) * 30.0);
	scene = mix(deep * (1.0 + 0.14 * reveal), scene, depth);
	float axis = cos(angle + 0.32 * clock);
	float glare = pow(max(axis,0.0), 14.0);
	vec3 rim = mix(dusk, dawn, smoothstep(-0.32, 0.72, axis));
	float fine = noise_at(p * 4.0 + vec2(clock * 0.017, 0.0));
	float bloom = exp(-abs(edge) * 95.0) * 0.56 + exp(-abs(edge) * 27.0) * 0.23;
	scene += rim * bloom * (0.61 + fine * 0.5 + glare + activity.y * 0.48) * (day ? 0.6 : 1.0);
	float shade = smoothstep(0.0, 0.045, r);
	vec3 disk = day ? vec3(1.0, 0.953, 0.802) : vec3(0.014, 0.055, 0.109);
	disk += dusk * (0.024 + 0.13 * shade * shade + 0.15 * glare * shade + fine * 0.05);
	scene = mix(scene, disk, 1.0 - smoothstep(-0.002 - pixel, -0.002 + pixel, edge));
	float fire = 1.0 - smoothstep(0.0012, 0.0016 + pixel, abs(edge));
	scene += rim * (fire + 0.71 * exp(-abs(edge) * 320.0)) * (1.0 + glare);
	return scene;
}
