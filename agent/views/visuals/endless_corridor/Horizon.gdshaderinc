// Sky and distant shore seen through the open sides of the arcade.
// Directions are measured in the same camera space as the reflected mesh.
uniform vec2 disk_center;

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

// Two curtains hang at different heights, moving with the wind.
// Fibres share their lower edge and spread towards the zenith.
vec3 aurora(vec2 p, float layer) {
	float t = clock * 0.063;
	float x = p.x + 1.61 * layer + 0.15 * p.y + 0.035 * sin(p.y * 6.0 - t);
	float fold = sin(4.2 * x + t * 2.4 + 0.96 * sin(7.0 * x - t));
	float edge = 0.24 + 0.081 * fold + 0.032 * sin(x * 14.0 - t * 2.9) + 0.18 * layer;
	float y = p.y - edge;
	float column = x * 0.64 - 0.044 * t + 0.01 * fold;
	float streamer = noise_at(vec2(column, 0.052 * y + 0.046 * t));
	float strands = noise_at(vec2(column * 4.8, 0.22 * y + 0.16 * t));
	float strength = smoothstep(0.26, 0.72, streamer * 0.71 + strands * 0.29);
	float base = smoothstep(-0.025, 0.019, y) * exp(-abs(y) * 11.3);
	float veil = smoothstep(-0.068, 0.064, y) * exp(-abs(y) * 4.6);
	float flux = (0.12 + strength * 0.88) * (0.49 + 0.34 * sin(5.1 * x - t) + 0.32 * streamer);
	vec3 green = mix(vec3(0.015, 0.94, 0.62), skylight(), 0.23 * streamer + 0.54 * layer);
	vec3 violet = mix(vec3(0.07, 0.41, 0.98), vec3(0.58, 0.135, 0.85), 0.41 + layer * 0.52);
	float hem = exp(-abs(y) * 83.0) * (0.23 + 0.43 * strands);
	return ((base + hem) * green + veil * violet * 0.89) * flux;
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

// Break the ridgelines into sunlit faces and shaded gullies. Snow clings
// to the high slopes and the lower ranges disappear into valley fog.
vec3 mountainside(float x, float h, float line, float row, vec3 haze) {
	vec2 uv = vec2(x + 0.34 * h * sign(x), h * 0.56 + row);
	float gully = noise_at(uv * 0.72);
	float stone = noise_at(uv * 2.7 + gully * 0.072);
	float flake = noise_at(uv * 6.9 + vec2(stone * 0.041, 0.0));
	float slope = 0.51 * gully + 0.30 * stone + 0.19 * flake;
	float sun = smoothstep(0.34, 0.69, slope);
	float snow = smoothstep(0.12, 0.159, h + 0.24 * (slope - 0.46) - 0.035 * row);
	vec3 shade = day ? vec3(0.12, 0.27, 0.42) : vec3(0.006, 0.017, 0.059);
	vec3 rock = mix(shade, haze, (day ? 0.30 : 0.20) * sun + 0.12 * (2.0 - row));
	vec3 summit = day ? vec3(1.0, 0.96, 0.89) : vec3(0.32, 0.59, 0.80);
	rock = mix(rock, summit, snow * (0.29 + 0.49 * sun));
	float fog = smoothstep(0.0, 0.32, max(0.0, line - h) * 0.43 - h + 0.094);
	return mix(rock, haze, fog * (day ? 0.68 : 0.36));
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
		float beams = noise_at(normalize(vec2(p.x, max(0.015, h))) * 0.30 + wind * 0.56);
		sky += vec3(0.23, 0.18, 0.12) * smoothstep(0.31, 0.85, beams) * opening;
	} else {
		sky += mix(vec3(0.17, 0.09, 0.32), skylight(), wake) * (cloud * 0.28 + 0.075 * wisp);
		if (h > 0.078) {
			vec3 curtains = aurora(p, 0.0) + 0.89 * aurora(p, 1.0);
			sky += curtains * (0.40 + 0.56 * opening + 0.22 * activity.x) * smoothstep(0.078, 0.205, h);
		}
		float glints = stars(p, 28.0, pixel) + 0.47 * stars(p, 64.0, pixel * 0.63);
		sky += vec3(0.82, 0.92, 1.0) * glints * smoothstep(0.055, 0.29, h) * (1.1 - 0.8 * cloud);
	}

	if (h < 0.32) {
		for (int i = 0; i < 3; i++) {
			float row = float(i);
			float x = p.x + lens.x * (0.006 + 0.004 * row);
			float line = (0.103 - 0.068 * row) + ridge(x, row + 0.55) * (0.22 + row * 0.029);
			if (line + pixel > h) {
				vec3 face = mountainside(x, h, line, row, horizon_light);
				sky = mix(sky, face, smoothstep(-pixel, pixel, line - h));
			}
		}
		vec2 sea = vec2(0.48 * p.x, p.y * 2.65);
		float billow = noise_at(sea + wind * 1.8) * 0.69 + noise_at(2.7 * sea + wind) * 0.31;
		float collection = (1.0 - smoothstep(-0.19, 0.039, h + 0.052 * wisp)) * smoothstep(0.17, 0.79, billow);
		sky = mix(sky, horizon_light, collection * (day ? 0.85 : 0.53));
	}
	return sky;
}

// A brass meridian and an inclined orbit frame the disk. The far half
// of the orbit passes behind it. A tiny moon keeps time with the light.
vec3 orrery(vec3 scene, vec2 p, float pixel) {
	float r = length(p);
	float t = clock * 0.19;
	float width = max(0.00072, pixel);
	float ring = abs(r - 0.063);
	float scale = min(1.0, 0.0014 / width);
	float marks = fract((atan(p.y, p.x + 0.000001) + t * 0.29) * 12.0 / PI);
	float notch = min(marks, 1.0 - marks);
	float tick = (1.0 - smoothstep(0.01, 0.053 + 3.2 * width, notch)) * (1.0 - smoothstep(0.002, 0.0045, ring));
	float line = 1.0 - smoothstep(0.0, width, ring);
	float tilt = -0.35 + sin(0.68 * t) * 0.17;
	vec2 axis = vec2(cos(tilt), sin(tilt));
	vec2 q = vec2(dot(p, axis), dot(p, vec2(-axis.y, axis.x)));
	vec2 stretch = vec2(1.0, 4.3);
	vec2 orbit = q * stretch;
	float orbit_r = length(orbit);
	float dist = abs(orbit_r - 0.104) * orbit_r / max(length(orbit * stretch), 0.001);
	float near = max(smoothstep(-0.001, 0.001, -q.y), smoothstep(0.043, 0.046, r));
	float arc = (1.0 - smoothstep(0.0, width, dist)) * smoothstep(0.001, 0.02, r);
	vec2 moon = vec2(cos(1.36 * t), sin(1.36 * t)) * 0.104 / stretch;
	float radius = length(q - moon);
	float ball = 1.0 - smoothstep(0.0036 - width, 0.0036 + width, radius);
	vec3 gold = day ? vec3(0.76, 0.26, 0.03) : vec3(1.0, 0.81, 0.42);
	float metal = line * 0.49 + tick * 0.69 + near * (0.74 * arc + ball);
	scene = mix(scene, gold, min(metal * scale, 0.91));
	scene += brass_light() * near * exp(-radius * 199.0) * (day ? 0.42 : 1.24);
	return scene;
}

// An eclipsed sun sits just beyond the last visible bay.
vec3 eclipse(vec3 scene, vec2 view, float pixel, float pool) {
	vec2 ray = vec2(view.x, abs(view.y));
	vec2 p = ray - disk_center;
	float r = length(p);
	float edge = r - 0.045;
	vec2 direction = p / max(0.00001, r);
	vec3 dawn = day ? vec3(1.0, 0.55, 0.16) : vec3(1.0, 0.74, 0.40);
	vec3 dusk = day ? vec3(1.0, 0.71, 0.28) : vec3(0.52, 0.97, 1.0);
	float reveal = smoothstep(0.0, 0.075, r);
	// The virtual eye sees more of the arches above the waterline.
	// Project the mist from both eye heights to hide the far instance
	// when a bay is recycled, including its reflection in the pool.
	float eye_y = view.y < 0.0 ? -lens.y : lens.y;
	vec2 portal = ray + vec2(lens.x, eye_y - last_arch.x) / last_arch.y;
	portal.y = 0.85 * max(portal.y, 0.0);
	float depth = smoothstep(0.093, 0.154, length(portal));
	vec3 deep = day ? vec3(0.91, 0.62, 0.41) : vec3(0.062, 0.24, 0.41);
	deep += (day ? vec3(0.10, 0.17, 0.21) : vec3(0.28, 0.38, 0.35)) * exp(-abs(ray.y) * 30.0);
	scene = mix(deep * (1.0 + 0.14 * reveal), scene, depth);
	float axis = dot(direction, vec2(cos(clock * 0.32), -sin(clock * 0.32)));
	float glare = pow(max(axis,0.0), 14.0);
	vec3 rim = mix(dusk, dawn, smoothstep(-0.32, 0.72, axis));
	float fine = noise_at(p * 4.0 + vec2(clock * 0.017, 0.0));
	float bloom = exp(-abs(edge) * 95.0) * 0.56 + exp(-abs(edge) * 27.0) * 0.23;
	// Coronal streamers turn under the moving highlight. Sample around
	// a circle in the noise field to avoid a seam at the angle wrap.
	float rays = noise_at(direction * 0.61 + vec2(r * 0.34, clock * 0.029));
	float corona = rays * rays * (0.36 + 0.52 * activity.x) * exp(-abs(edge) * 32.0);
	corona *= smoothstep(0.0, 0.045, ray.y);
	float outer = 1.0 - smoothstep(0.10, 0.15, r);
	scene += rim * (bloom + corona) * (0.61 + fine * 0.5 + glare + activity.y * 0.48) * (day ? 0.6 : 1.0) * outer;
	float shade = smoothstep(0.0, 0.045, r);
	vec3 disk = day ? vec3(1.0, 0.953, 0.802) : vec3(0.014, 0.055, 0.109);
	disk += dusk * (0.024 + 0.13 * shade * shade + 0.15 * glare * shade + fine * 0.05);
	scene = mix(scene, disk, 1.0 - smoothstep(-0.002 - pixel, -0.002 + pixel, edge));
	float fire = 1.0 - smoothstep(0.0012, 0.0016 + pixel, abs(edge));
	float radial = exp(-abs(edge) * 4.1 * (63.0 - 26.0 * rays));
	scene += rim * (fire + 0.71 * radial) * (1.0 + glare) * min(1.0, 0.0038 / pixel);
	if (r < 0.15 && (view.y > 0.0 || pool > 0.0)) {
		scene = mix(scene, orrery(scene, p, pixel), view.y > 0.0 ? 1.0 : pool);
		float arrival = smoothstep(0.64, 0.85, takeoff.x);
		float star = exp(-abs(p.x) * 756.0 - abs(p.y) * 42.0) + exp(-abs(p.x) * 28.0 - abs(p.y) * 736.0);
		scene += vec3(1.0, 0.81, 0.49) * outer * arrival * (star + 1.84 * exp(-r * 58.0));
	}
	return scene;
}
