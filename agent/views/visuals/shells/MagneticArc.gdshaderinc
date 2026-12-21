// The surface and arches are expressed in units of the evolving stellar
// radius. At the crossing the camera is just above (0, 0, 1), facing +Y.
float gaussian(float x) {
	return exp(-x * x);
}

// Advect hot granules round cooler sinking lanes. Lock all scales to the
// sphere, progressively filtering the small cells towards the tangent.
vec3 granulation(vec3 normal, vec3 ray, float mu, float time, float footprint) {
	vec3 offset = vec3(0.0, fract(star_seed * 0.413) * 63.0, 16.1);
	vec3 drift = vec3(sin(0.63 * time), cos(0.47 * time), sin(0.49 * time));
	// Locate the first rising convection cell along the grazing sightline.
	// Refine the intercept between samples to avoid discrete depth bands.
	float relief = smoothstep(0.055, 0.23, mu) * (1.0 - smoothstep(0.00055, 0.0026, footprint));
	vec3 q = normal * 34.0 + offset;
	float bulge = 0.0;
	if (relief > 0.0) {
		vec3 span = ray * (0.0025 * relief / mu);
		float previous = 1.0;
		for (int i = 0; i <= 9; i++) {
			float h = 1.0 - float(i) / 9.0;
			vec3 probe = normalize(normal - span * h) * 34.0 + offset;
			float root = plasma(probe + drift * 0.35);
			float granule = plasma(probe * 3.24 + 1.13 * root + drift * 0.57);
			float gap = h - smoothstep(0.21, 0.94, 0.39 * root + 0.61 * granule);
			if (gap <= 0.0) {
				bulge = h - gap / (9.0 * max(0.0001, previous - gap));
				break;
			}
			previous = gap;
		}
		q = normalize(normal - span * bulge) * 34.0 + offset;
	}
	vec3 flow = vec3(convection(q + 0.35 * drift), convection(q.zxy - 0.48 * drift), convection(q.yzx + 8.1)) - 0.5;
	vec3 field = q + 0.97 * flow;
	float cell = convection(field * 3.4 + 0.52 * drift);
	float lace = convection(field * 8.7 + 2.52 * flow + 1.6 * cell - 0.72 * drift);
	float grain = convection(field * 32.0 + 2.3 * flow + 1.8 * lace + drift);
	float resolved = 1.0 - smoothstep(0.00016, 0.00074, footprint);
	grain = mix(0.5, grain, resolved);
	lace = mix(lace, 0.5, smoothstep(0.0008, 0.0031, footprint));
	float fissure = exp(-abs(0.46 - lace) * 22.0);
	float heat = 0.423 + 0.68 * (cell - 0.5) + 0.55 * (lace - 0.5) + 0.71 * (grain - 0.5);
	heat += 0.105 * fissure + 0.29 * flow.x - 0.22 * flow.z;
	float speckle = convection(field * 71.0 + 3.3 * flow - 2.9 * grain + drift);
	heat += 0.16 * relief * (bulge - 0.5) + 0.36 * resolved * (speckle - 0.5);
	heat -= 0.38 * smoothstep(0.20, 0.42, flow.y - flow.x);
	vec3 coals = vec3(0.15, 0.009, 0.003);
	float age = smoothstep(33.0, 51.0, time);
	vec3 orange = mix(vec3(1.0, 0.32, 0.04), vec3(1.0, 0.15, 0.009), age);
	vec3 color = mix(coals, orange, smoothstep(0.06, 0.48, heat));
	color = mix(color, vec3(1.24, 0.88, 0.36), smoothstep(0.42, 0.79, heat));
	color += vec3(1.0, 0.78, 0.35) * smoothstep(0.73, 0.93, heat);
	float mist = exp(-mu * 10.0);
	return color * (1.0 - 0.81 * mist) + mist * vec3(0.83, 0.24, 0.023);
}

// Between the granular photosphere and the arch is a thin, turbulent
// chromosphere. Integrate wisps from the lens towards the first opaque
// surface. Rising, incandescent knots obscure the gas behind them.
vec4 spicules(vec3 eye, vec3 ray, float b, float r, float limit, float time, float jitter) {
	const float HEIGHT = 0.011;
	float det = (1.0 + HEIGHT) * (1.0 + HEIGHT) - r * r;
	if (det <= 0.0 || b <= 0.0) {
		return vec4(0.0);
	}
	const int STEPS = 22;
	float start = max(0.0, b - sqrt(det));
	float end = min(limit, b);
	float ds = (end - start) / float(STEPS);
	float resolved = 1.0 - smoothstep(0.00093, 0.005, ds);
	jitter = mix(0.5, jitter, 1.0 - resolved * 0.89);
	vec3 offset = vec3(0.0, fract(star_seed * 0.413) * 63.0, 16.1);
	vec3 drift = vec3(sin(time * 0.63), cos(time * 0.47), sin(time * 0.49));
	vec3 glow = vec3(0.0);
	float transmission = 1.0;
	for (int i = 0; i < STEPS; i++) {
		vec3 p = eye + ray * (start + ds * (float(i) + jitter));
		float h = max(0.0, (length(p) - 1.0) / HEIGHT);
		vec3 field = normalize(p) * 34.0 + offset;
		float a = plasma(field + 0.35 * drift);
		float gust = plasma(field.yzx * 2.39 + drift * 0.25 - h * 0.43);
		vec3 base = field * 3.8 + vec3(gust, a, h * 1.49 - time * 0.36);
		base.xy += h * (vec2(a, gust) - 0.5) * 1.89;
		float n = plasma(base);
		float fine = mix(0.5, plasma(base * vec3(2.75, 2.75, 1.7) + n * 1.3 + h), resolved);
		float grain = mix(0.5, plasma(base.zxy * 6.4 + 1.73 * fine), resolved);
		float flux = 0.45 * a + 0.33 * n + 0.22 * fine + 0.22 * (gust - 0.5);
		float rise = smoothstep(0.48, 0.96, flux);
		float thickness = rise * rise * (0.29 + 0.71 * gust) - h;
		float fill = smoothstep(-0.13, 0.13, thickness) * smoothstep(0.40, 0.82, flux);
		float light = smoothstep(0.49, 0.94, fine + 0.34 * (grain - 0.5)) * (0.33 + 1.33 * rise);
		vec3 fire = mix(vec3(0.49, 0.035, 0.005), vec3(1.6, 0.60, 0.042), light);
		fire += vec3(0.9, 0.64, 0.21) * gaussian(thickness * 15.0) * (0.14 + light);
		fire = mix(vec3(1.0, 0.32, 0.041), fire, 0.33 + 0.67 * resolved);
		float opacity = 1.0 - exp(-fill * min(0.42, 169.0 * ds));
		glow += fire * transmission * opacity;
		transmission *= 1.0 - opacity;
	}
	return vec4(glow, 1.0 - transmission);
}

// In the arch's local frame Z runs along the flight path. Intersect its
// slab first, then integrate only the part in front of the photosphere.
// Two sheared flux tubes braid around a rising, more diffuse sheet.
vec3 magnetic_arch(vec3 eye, vec3 ray, float limit, float time, float width, float height, float skew) {
	float half_depth = 0.41 * width;
	if (abs(ray.z) < 0.001) {
		return vec3(0.0);
	}
	float center = -eye.z / ray.z;
	float depth = half_depth / abs(ray.z);
	float start = max(center - depth, 0.0);
	float end = min(center + depth, limit);
	if (start >= end) {
		return vec3(0.0);
	}
	vec3 midpoint = eye + ray * ((start + end) * 0.5);
	if (abs(midpoint.x) > width * 2.1 + 0.5 * (end - start) || midpoint.y > 1.0 + height * 1.8 + 0.5 * (end - start)) {
		return vec3(0.0);
	}
	const int SAMPLES = 28;
	float ds = (end - start) / float(SAMPLES);
	float emission = 0.0;
	float veil = 0.0;
	for (int i = 0; i < SAMPLES; i++) {
		float distance_along = start + (float(i) + 0.5) * ds;
		vec3 p = eye + ray * distance_along;
		float h = (p.y - 0.976) / height;
		float x = p.x / width - skew * h - 0.095 * sin(h * 4.4 + time * 0.43);
		float arc = atan(max(h, 0.001), x);
		float r = length(vec2(x, h)) - 1.0;
		float phase = arc * 4.0 + time * 0.65;
		vec2 section = vec2(r - 0.077 * sin(phase), p.z / width);
		section.y -= 0.053 * cos(phase - 0.62) + 0.077 * h;
		float pulse = 0.5 + 0.5 * sin(arc * 3.2 + time * 2.1);
		float mass = dot(section, section);
		if (mass > 0.39) {
			continue;
		}
		vec3 flow = vec3(section * 7.3, arc * 4.8 + time * 0.79);
		vec2 turbulence_xy = vec2(plasma(flow), plasma(flow.zyx + 13.7)) - 0.5;
		float eddy = plasma(flow * 2.4 + vec3(turbulence_xy * 1.9, -0.22 * time));
		section += turbulence_xy * 0.219 + 0.096 * (eddy - 0.5);
		vec2 braid = 0.126 * vec2(sin(phase * 1.4), cos(phase * 1.4));
		float core = exp(-dot(section - braid, section - braid) * 148.0);
		core += 0.82 * exp(-dot(section + braid, section + braid) * 195.0);
		float fine = plasma(vec3(section * 34.0, arc * 10.7 + time * 1.9));
		float thread = plasma(vec3(section * 78.0, arc * 24.3 + time * 3.1) + fine * 2.9);
		float plasma_density = smoothstep(0.47, 0.96, 0.73 * fine + 0.47 * thread);
		float trail = exp(-abs(length(section + braid * 0.73) - 0.174) * 59.0);
		// Fine, cooler threads sag below the crown between the hot ropes.
		float sag = section.x + 0.271 + 0.048 * sin(arc * 7.3 + time * 0.92) + 0.081 * eddy;
		float hanging = exp(-abs(sag) * 25.0 - abs(section.y + 0.083) * 11.0);
		float trim = (1.0 - smoothstep(0.62, 1.0, abs(p.z) / half_depth)) * smoothstep(0.002, 0.017, distance_along);
		trim *= 1.0 - smoothstep(0.27, 0.39, mass);
		emission += trim * (core + 0.083 * exp(-mass * 11.0) + 0.32 * trail) * (0.023 + plasma_density * plasma_density) * (0.38 + 0.82 * pulse);
		emission += trim * hanging * (0.048 + 0.38 * fine * thread) * (0.52 + pulse);
		veil += trim * exp(-mass * 9.0) * (0.39 + 0.71 * pulse);
	}
	float scale = ds / width;
	float energy = 37.0 * emission * scale;
	vec3 hot = mix(vec3(1.0, 0.21, 0.016), vec3(1.1, 0.69, 0.31), smoothstep(0.56, 3.46, energy));
	return hot * energy / (1.0 + 0.28 * energy) + vec3(0.77, 0.083, 0.013) * veil * scale;
}

// An eruption peels off the advancing side of the arch. The root stays
// anchored while two streams of different speeds curl away from it.
vec3 eruption(vec3 eye, vec3 ray, float limit, float time) {
	float life = pulse_window(time, vec4(35.5, 40.5, 43.4, 47.0));
	if (life <= 0.0 || ray.y <= 0.01) {
		return vec3(0.0);
	}
	eye.yz = spin(eye.yz, 0.076);
	ray.yz = spin(ray.yz, 0.076);
	eye.xz = spin(eye.xz, -0.061);
	ray.xz = spin(ray.xz, -0.061);
	float start = max(0.0, (-0.047 - eye.y) / ray.y);
	float end = min(limit, (0.047 - eye.y) / ray.y);
	float height = 0.027 + 0.104 * smoothstep(37.0, 43.5, time);
	vec3 mid = eye + ray * ((start + end) * 0.5);
	if (end <= start || mid.x > 0.23 || mid.x < -0.16 || mid.z > 1.0 + height + 0.15) {
		return vec3(0.0);
	}
	const int SAMPLES = 32;
	float ds = (end - start) / float(SAMPLES);
	vec2 density = vec2(0.0);
	float clock = (time - 37.0) * 0.47;
	float release = smoothstep(37.5, 41.8, time);
	for (int i = 0; i < SAMPLES; i++) {
		vec3 p = eye + ray * (start + (float(i) + 0.5) * ds);
		float h = (p.z - 0.996) / height;
		if (h > 1.29 || h < 0.0) {
			continue;
		}
		vec2 q = p.xy / (0.014 + 0.022 * release);
		q.x -= h * (h * (0.73 + 0.79 * release) - 0.51 + 0.39 * sin(6.2 * h - clock));
		q.y += 0.31 * h * cos(6.6 * h - 2.4 * clock);
		vec2 split = vec2(0.14 + h * 0.62, sin(3.5 * h - clock) * 0.43);
		float width = 0.25 + 0.61 * h;
		float jet = length(q - split) / width;
		float spray = length(q + split * 0.94 + vec2(1.18 * h * h, 0.0)) / width;
		float slope = min(jet, 1.35 * spray + 1.69 * h * h);
		if (slope > 2.3) {
			continue;
		}
		vec3 column = vec3((q - split * 0.42) * 2.1, h * 3.8 - clock * 2.2);
		float broad = plasma(column);
		float curl = plasma(column.yzx * 2.2 + broad * 2.1);
		float fine = plasma(column * 6.4 + 2.1 * curl + 0.73 * broad);
		float grain = plasma(column * 13.7 + fine * 2.9 + curl);
		float n = broad * 0.49 + curl * 0.28 + fine * 0.15 + grain * 0.08;
		float edge = (n - 0.5) * 2.1 + 0.67 - slope * 0.52 - h * h * 0.58;
		float filament = gaussian((edge - 0.17) * 14.0) + 0.43 * gaussian((edge + 0.038) * 23.0);
		float mass = smoothstep(-0.23, 0.63, edge);
		float taper = (1.0 - smoothstep(1.0, 1.29, h)) * (1.0 - smoothstep(0.021, 0.047, abs(p.y)));
		taper *= 1.0 - smoothstep(1.69, 2.3, slope);
		density += vec2((0.21 * mass + filament) * (0.04 + fine * grain * 1.76), exp(-slope * 1.38)) * taper;
	}
	float fire = density.x * ds * 163.0 * life;
	vec3 hue = mix(vec3(1.0, 0.15, 0.024), vec3(1.06, 0.79, 0.32), smoothstep(0.65, 2.41, fire));
	vec3 root = eye - vec3(0.0, 0.0, 1.007);
	float foot = length(cross(root, ray));
	float light = (0.32 * gaussian(foot * 27.0) + 0.96 * gaussian(foot * 87.0)) * life;
	return hue * fire / (1.0 + 0.32 * fire) + vec3(1.0, 0.13, 0.004) * density.y * ds * 19.0 * life
		+ vec3(1.0, 0.56, 0.16) * light * smoothstep(0.0, 0.13, -dot(root, ray));
}

vec3 prominences_3d(vec3 eye, vec3 ray, float limit, float time) {
	vec3 glow = vec3(0.0);
	float rise = smoothstep(29.0, 39.0, time);
	float height = 0.107 + 0.078 * rise + 0.012 * sin(time * 0.81);
	glow += magnetic_arch(eye.xzy, ray.xzy, limit, time, 0.159, height, -0.19);
	glow += eruption(eye, ray, limit, time);
	// A second active region rises beyond the first arch as the lens
	// emerges. Its two feet are at a different stellar latitude.
	vec3 local_eye = eye;
	vec3 local_ray = ray;
	local_eye.yz = spin(local_eye.yz, 0.38);
	local_ray.yz = spin(local_ray.yz, 0.38);
	local_eye.xz = spin(local_eye.xz, 0.11);
	local_ray.xz = spin(local_ray.xz, 0.11);
	float burst = smoothstep(41.5, 48.0, time);
	glow += magnetic_arch(local_eye.xzy, local_ray.xzy, limit, time + 3.6, 0.081, 0.065 + 0.17 * burst, 0.62) * 0.8;
	return glow;
}
