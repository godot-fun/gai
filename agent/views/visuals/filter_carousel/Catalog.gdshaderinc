// Photographic processes

// Pivot the projected slats about the window centre. As the aperture
// narrows, the edge of the penumbra and the reflected lip separate.
vec3 noir(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	float t = signal_time;
	float diffused = plate_at(uv, 4.8);
	float emulsion = plate_at(uv, 1.65);
	float pitch = clamp(0.12 * min(size.x, size.y), 36.0, 108.0);
	float swing = 0.95 * t + 0.26 * sin(0.64 * t);
	float tilt = sin(swing);
	float yaw = 0.81 * cos(swing) + 0.19 * sin(1.32 * t + 0.16);
	vec2 hinge = (p - 0.5 * size) / pitch;
	float plane = hinge.y + (0.46 + 0.068 * yaw) * hinge.x;
	plane = plane / (1.0 + 0.19 * uv.x + 0.031 * tilt) + 0.19 * yaw;
	float blade = fract(plane + 0.31) - 0.5;
	float aperture = 0.202 + 0.102 * tilt + 0.019 * sin(2.1 * uv.y - 1.4 * t);
	float depth = uv.y - 0.26 - 0.41 * sin(0.78 * t - 1.2) + 0.15 * uv.x;
	float focus = 0.021 + 0.28 * depth * depth + 0.047 * diffused;
	float slit = 1.0 - smoothstep(aperture - focus, aperture + focus, abs(blade));
	float lip = exp(-abs(blade + aperture - 0.037) * 48.0) * exp(-10.0 * focus);
	float penumbra = 1.0 - smoothstep(0.085, aperture + 0.24, abs(blade));
	float rail = abs(fract((hinge.x - hinge.y * (0.18 - 0.042 * yaw)) / 4.8 + 0.53) - 0.5);
	float shade = smoothstep(0.014, 0.055 + focus * 0.34, rail);
	vec2 axis = uv - vec2(0.56 + 0.21 * cos(0.56 * t), 0.42 - 0.14 * yaw);
	float light = 0.23 + 0.77 * exp(-3.7 * dot(axis, axis));
	float haze = 0.08 * fractal_noise(p * vec2(0.003, 0.009)) + 0.085 * penumbra;
	float beam = (0.64 * slit + 0.38 * lip + haze) * light * (0.3 + 0.7 * shade);
	float key = 0.25 * diffused + 0.36 * emulsion;
	vec3 shadow = vec3(0.022, 0.03, 0.047);
	vec3 lamp = vec3(1.0, 0.954, 0.84);
	return stock(mix(shadow, lamp, 0.02 + beam + key), mix(vec3(0.98, 0.96, 0.9), shadow, 0.4 + key - 0.57 * beam));
}

// Developer reaches each patch of emulsion at a different time. A second
// front follows the capillary edge, leaving silver caught in the grain.
vec3 photographic_plate(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	float t = signal_time;
	float broad = plate_at(uv, 4.6);
	float fine = plate_at(uv, 1.8);
	vec2 border = min(uv, 1.0 - uv) * size;
	float pool = fractal_noise(p * 0.014);
	float salt = value_noise(p * vec2(0.023, 0.31));
	float clumps = fractal_noise(p * vec2(0.0037, 0.012) + 0.9 * pool);
	float scale = clamp(min(size.x, size.y) / 460.0, 0.32, 1.35);
	float bath = 1.17 * t + 7.8 * uv.y + 2.1 * uv.x + 4.3 * (clumps - 0.5);
	float flow = sin(bath) + 0.52 * cos(0.69 * t - 8.0 * uv.x + 4.0 * pool);
	float dist = min(border.x, border.y) / scale + (pool - 0.5) * 74.0 + salt * 3.8 - 10.0 * flow;
	float stain = 1.0 - smoothstep(-4.0, 63.0, dist);
	float rim = exp(-abs(dist - 15.0) * 0.26) + 0.68 * exp(-abs(dist - 25.0 + salt * 3.0 + 4.6 * cos(bath)) * 0.46);
	float latent = 0.2 + 0.54 * broad + 0.5 * abs(fine - broad) + 0.46 * max(0.0, plate_at(uv, 5.9) - fine);
	float ion = 0.25 * flow + pool + 0.41 * clumps - 0.65 + 0.09 * sin(1.73 * t + 9.1 * clumps);
	float deposit = smoothstep(-0.21, 0.22, ion + 0.12 * (salt - 0.5));
	float meniscus = exp(-abs(ion - 0.035) * 17.0) * (0.23 + 0.77 * salt);
	float silver = latent + 0.35 * (clumps - 0.5) + 0.18 * (pool - 0.5) + 0.115 * salt;
	silver += 0.27 * (deposit - 0.5) + 0.25 * meniscus;
	vec3 emulsion = stock(mix(vec3(0.05, 0.065, 0.09), vec3(0.74, 0.84, 0.9), silver),
		mix(vec3(1.0, 0.95, 0.86), vec3(0.17, 0.23, 0.31), silver));
	vec3 edge = mix(vec3(0.11, 0.064, 0.051), vec3(0.87, 0.52, 0.2), 0.18 + 0.39 * pool);
	vec3 image = mix(emulsion, edge, stain * (0.55 + 0.45 * salt));
	return mix(image, vec3(1.0, 0.88, 0.61), clamp(rim * (0.7 + 0.57 * salt), 0.0, 1.0));
}

// The red-sensitive layer blooms first. Amber and white follow with
// different diffusion lengths and recovery times on either side of the gate.
vec3 light_leak(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	float t = signal_time;
	float fine = plate_at(uv, 1.4);
	float broad = plate_at(uv, 4.2);
	float glow = max(0.0, plate_at(uv, 5.65) - fine);
	float cloud = fractal_noise(p * vec2(0.013, 0.006));
	float streak = value_noise(p * vec2(0.52, 0.0017));
	float heat = sin(1.08 * t + 2.1 * uv.y - 0.7) + 0.47 * sin(1.69 * t - 4.3 * uv.y);
	float film = uv.x + 0.16 * uv.y + 0.084 * sin(4.5 * uv.y + 0.85 * t);
	float edge = film + (cloud - 0.5) * (0.24 + 0.073 * heat) + 0.009 * streak + 0.081 * broad;
	float gate = edge - 0.86 + 0.11 * heat;
	float leak = 1.0 - smoothstep(0.009, 0.37 + 0.095 * heat, abs(gate));
	float ember = 0.5 + 0.5 * sin(1.87 * t - 2.5 * uv.y + 1.6 * cloud);
	float hot = gate - 0.035 * cos(1.08 * t + 2.1 * uv.y) + 0.025 * (streak - 0.5);
	float flash = 1.0 - smoothstep(0.0, 0.066 + 0.087 * ember, abs(hot));
	float return_gate = uv.x + 0.26 * uv.y - 0.21 + 0.112 * sin(0.9 * t + 1.45 * uv.y) + 0.08 * (cloud - 0.5);
	float flare = (0.5 + 0.29 * cos(1.42 * t + 3.2 * uv.y)) * exp(-abs(return_gate) * 9.0);
	vec3 dye = stock(vec3(0.012, 0.038, 0.098), vec3(0.98, 0.93, 0.81));
	float silver = 0.36 * fine + 0.41 * broad;
	dye += stock(vec3(0.5, 0.78, 0.72), vec3(-0.91, -0.48, -0.39)) * silver;
	float red = leak * (0.91 + 0.16 * cloud) + flare + (0.58 + 0.26 * heat) * glow;
	float amber = smoothstep(-0.17, 0.1, hot) * (0.78 + 0.22 * cloud);
	vec3 burn = vec3(1.0, 0.112 + 0.47 * amber, 0.047) * (0.9 + 0.1 * streak);
	dye = mix(dye, burn, min(0.96, red + 0.23 * amber));
	return mix(dye, vec3(1.0, 0.97, 0.69), flash * (0.64 + 0.23 * ember + 0.11 * streak));
}

// Electronic signals

// The aperture mask and cover stay fixed. Change the gun convergence and
// focus underneath them, with unequal phosphor decay across the curved raster.
vec3 cathode_ray(vec2 uv, vec2 size, out vec2 projection) {
	vec2 p = uv * size;
	float t = signal_time;
	vec2 q = 2.0 * uv - 1.0;
	vec2 curved = q * (1.016 + 0.118 * q.yx * q.yx);
	float deflection = 8.7 * curved.y - 2.53 * t + 0.55 * sin(1.2 * t + 4.3 * curved.x);
	float focus = sin(deflection) + 0.43 * sin(0.91 * t - 5.3 * curved.x);
	// The image follows the face of the tube. Taper the curvature near
	// the rim so controls at the very edge stay on the display.
	projection = uv + q * (q.yx * q.yx - 0.44) * (1.0 - q * q) * min(vec2(0.039), 43.0 / size);
	projection.x += 1.35 * focus / size.x;
	vec2 at = projection;
	vec2 shift = (1.3 + 3.1 * dot(q, q) + focus) * q / size;
	vec3 guns = vec3(plate_at(at + shift, 1.8), plate_at(at, 1.5), plate_at(at - shift, 1.8));
	float halo = plate_at(at, 4.9);
	float line = p.y + 0.016 * size.y * q.x * q.x * q.y;
	float raster = 0.66 + (0.31 + 0.054 * focus) * cos(1.3963 * line + 0.32 * focus);
	vec3 decay = 0.9 + 0.27 * sin(deflection + vec3(0.34, 0.0, -0.76));
	decay += 0.098 * cos(1.91 * deflection - vec3(0.6, 0.17, 0.0));
	vec3 bars = 0.54 + 0.46 * cos(1.0472 * p.x + vec3(0.0, 2.0944, 4.1888));
	vec2 frame = abs(curved) - 0.894;
	float corner = 0.894 + length(max(frame, vec2(0.0))) + min(0.0, max(frame.x, frame.y));
	float face = 1.0 - smoothstep(0.969, 1.007, corner);
	float bezel = exp(-abs(corner - 1.016) * 95.0);
	vec3 emission = (vec3(0.11, 0.39, 0.51) + 0.95 * guns + 0.52 * halo) * raster * decay * (0.067 + 1.15 * bars);
	vec3 tube = stock(vec3(0.008, 0.017, 0.035) + emission, vec3(1.0, 0.985, 0.91) - emission.bgr);
	float parallax = sin(0.67 * t) + 0.36 * sin(1.43 * t);
	float glass = q.y + 0.33 * pow(abs(q.x - 0.25 - 0.26 * parallax), 2.0) + 0.09 * q.x;
	glass += 0.11 * cos(0.92 * t + 0.7 * q.x);
	float shine = exp(-abs(glass + 0.74) * 21.0) + 0.38 * exp(-abs(glass + 0.59) * 53.0);
	float specular = 0.4 * shine + 0.13 * (1.0 - smoothstep(-0.75, -0.35, glass));
	vec3 surround = stock(vec3(0.022, 0.027, 0.041), vec3(0.48, 0.49, 0.53));
	float reflection = smoothstep(0.39, 0.83, q.x - q.y * 0.56) * smoothstep(1.33, 1.57, q.x - q.y + 0.44);
	specular += reflection * (0.055 + 0.085 * smoothstep(0.26, 0.73, sin(29.0 * q.x - 7.0 * q.y + 3.0 * q.y * q.y - 2.3 * parallax)));
	return mix(surround, tube, face) + (0.44 * bezel + specular) * vec3(0.73, 0.89, 1.0);
}

// Five-bit rows, from a single dot through the denser glyphs. A whole
// character reads a single patch of the source, including its stroke direction.
float type_mask(vec2 local, float weight, vec2 slope) {
	ivec2 pixel = ivec2(floor(local));
	if (pixel.x >= 5 || pixel.y >= 7) return 0.0;
	int y = pixel.y;
	int row = 0;
	if (weight < 0.1) row = y == 5 ? 4 : 0;
	else if (weight < 0.2) row = (y == 2 || y == 5) ? 4 : 0;
	else if (weight < 0.29) row = abs(slope.x) > abs(slope.y) ? 4 : (y == 3 ? 31 : 0);
	else if (weight < 0.38) row = (y == 0 || y == 6) ? 0 : 1 << (slope.x * slope.y > 0.0 ? (y - 1) : (5 - y));
	else if (weight < 0.46) row = y == 3 ? 31 : 4;
	else if (weight < 0.54) row = (y == 2 || y == 4) ? 31 : 0;
	else if (weight < 0.63) row = (y == 0 || y == 6) ? 14 : (y == 3 ? 21 : 17);
	else if (weight < 0.72) row = (y == 0 || y == 6) ? 31 : (y == 1 || y == 5 ? 17 : 4);
	else if (weight < 0.82) row = (y == 2 || y == 4) ? 31 : 10;
	else if (weight < 0.93) row = (y == 0 || y == 6) ? 14 : (y == 3 || y == 4 ? 23 : 17);
	else row = (y == 3 || y == 0 || y == 6) ? 31 : 21;
	return float((row >> (4 - pixel.x)) & 1);
}

vec3 character_display(vec2 uv, vec2 size) {
	vec2 grid = uv * size / vec2(12.0, 18.0);
	vec2 cell = floor(grid);
	vec2 centre = (cell + 0.5) * vec2(12.0, 18.0) / size;
	float value = plate_at(centre, 3.3);
	vec2 slope = plate_gradient(centre, vec2(5.0, 8.0) / size, 3.1);
	float seed = random_noise(cell);
	float cloud = value_noise(cell * vec2(0.081, 0.163));
	float density = 0.93 * value + 0.38 * length(slope) + 0.54 * cloud + 0.28 * (seed - 0.34);
	vec2 local = fract(grid) * vec2(6.0, 9.0);
	// The display addresses banks of stationary cells. Excite the new
	// dot pattern row by row, then let the previous one decay into it.
	float bank = 0.37 * cloud + 0.16 * seed + 0.17 * sin(cell.y * 0.33 + cell.x * 0.047);
	float address = 0.482 * signal_time - dot(cell, vec2(0.038, 0.029)) + bank;
	address += 0.106 * sin(0.97 * signal_time + cell.y * 0.2 - cell.x * 0.14);
	float phase = fract(address - 0.012 * floor(local.y));
	float charge = smoothstep(0.0, 0.17, phase) * (1.0 - smoothstep(0.32, 0.99, phase));
	float ghost = smoothstep(0.06, 0.31, phase) * (1.0 - smoothstep(0.57, 1.0, phase));
	float prior = type_mask(local, density * 0.77, slope);
	float fresh = type_mask(local, density + 0.174 + 0.11 * seed, slope);
	float mark = prior * (0.54 - 0.41 * ghost) + fresh * (0.72 * charge + 0.25 * ghost);
	vec2 d = abs(fract(local) - 0.5);
	mark *= 1.0 - smoothstep(0.22, 0.76 + 0.12 * charge, max(d.x, d.y));

	float halo = plate_at(uv, 5.1);
	vec3 dye = stock(mix(vec3(0.1, 0.95, 0.4), vec3(0.68, 1.0, 0.81), value),
		mix(vec3(0.035, 0.36, 0.27), vec3(0.032, 0.096, 0.17), value));
	vec3 field = stock(vec3(0.013, 0.077, 0.066), vec3(0.89, 0.98, 0.78));
	float glow = 0.04 * cloud + 0.29 * halo + 0.12 * value + ghost * (0.032 + 0.063 * cloud);
	// Suppress glyphs across sharp text boundaries in the underlying UI.
	float quiet = 1.0 - 0.52 * smoothstep(0.068, 0.29, length(slope) + abs(halo - value));
	float ink = mark * quiet * (0.42 + 0.41 * seed + 0.34 * cloud);
	return mix(field, dye, min(1.0, glow + ink));
}

// A driven carrier interferes with its reflection. Re-evaluate the same
// signal at earlier instants to integrate phosphor persistence at crossings.
vec2 scope_signal(float x, float row, float t) {
	float node = 0.014 * x + 0.087 * row + 0.56 * t + 0.48 * sin(0.74 * t - 0.17 * row);
	float gain = 0.5 + 0.5 * cos(node);
	float envelope = 0.2 + 0.8 * gain * gain;
	float modulation = 0.68 * sin(0.008 * x - 0.138 * row + 0.83 * t);
	float carrier = sin(0.027 * x + 0.31 * row + 1.14 * t + modulation);
	float echo = sin(0.043 * x - 0.29 * row - 1.37 * t - modulation);
	return vec2((carrier + 0.49 * echo) * envelope, envelope);
}

vec3 trace_monitor(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	float pitch = 15.0;
	float row = floor(p.y / pitch);
	float core = 0.0;
	float halo = 0.0;
	float decay = 0.0;
	float t = 0.74 * signal_time;
	float amplitude = pitch * (1.18 + 0.14 * activity);
	for (int i = -3; i <= 5; i++) {
		float beam = row + float(i);
		float centre = (beam + 0.5) * pitch;
		float value = plate_at(vec2(p.x, centre) / size, 3.05);
		float deflection = p.y - centre + pitch * 2.3 * value;
		vec2 trace = scope_signal(p.x, beam, t);
		float y = deflection + amplitude * trace.x;
		float slope = dFdx(y) * pattern_scale;
		// A fast beam deposits light along a wider path. Estimate that
		// footprint from the same samples used for the exponential decay.
		float recent = deflection + amplitude * scope_signal(p.x, beam, t - 0.076).x;
		float prior = deflection + amplitude * scope_signal(p.x, beam, t - 0.19).x;
		float inv_width = inversesqrt(1.0 + slope * slope);
		float speed = min(1.0, abs(recent - y) * inv_width * 0.22);
		float d = abs(y) * inv_width;
		float bright = 0.53 + 0.41 * trace.y + 0.3 * value;
		float radius = 0.94 + 0.46 * speed;
		float beam_light = exp(-d * d / (radius * radius));
		core = max(core, beam_light * bright * (1.0 - 0.15 * speed));
		halo += exp(-d * 0.38) * (0.19 + 0.25 * value);
		decay += (0.26 * exp(-abs(recent) * 0.49) + 0.14 * exp(-abs(prior) * 0.46)) * bright;
	}
	float grid = mesh(p, pitch * 5.0, 0.62);
	float density = 0.09 * grid + halo + 0.81 * core;
	vec3 negative = vec3(0.013, 0.041, 0.095) + vec3(0.01, 0.83, 0.86) * density + 0.51 * core * core;
	vec3 positive = vec3(0.88, 0.97, 0.96) - vec3(0.9, 0.52, 0.33) * density;
	return stock(negative + decay * vec3(0.024, 0.71, 0.48), positive - decay * vec3(0.71, 0.28, 0.23));
}

// Sort twelve samples along each column run on this frame. Adjacent runs
// keep their boundaries while a shorter exposure gathers and stretches the
// brightest ranks. Soften the cut over its travel during a frame.
vec3 column_sort(vec2 uv, vec2 size, out vec2 projection) {
	vec2 p = uv * size;
	float col = floor(p.x / 5.0);
	float seed = random_noise(vec2(col, 18.0));
	float group = value_noise(vec2(col * 0.085, 9.0));
	float span = min(size.y * 0.95, 73.0 + 226.0 * group + 51.0 * seed);
	float start = (group + 0.41 * seed) * span;
	float run = floor((p.y + start) / span);
	float top = run * span - start;
	float peak = random_noise(vec2(col, run));
	float phase = 1.38 * signal_time + 0.073 * col - 1.76 * run + 4.1 * group + 1.38 * seed;
	float drag = sin(phase + 0.54 * cos(0.87 * signal_time + 2.31 * run));
	float tension = cos(1.96 * signal_time - 0.041 * col + 4.7 * peak);
	float extent = 0.765 + 0.168 * drag + 0.064 * tension;
	float reach = 0.83 + 0.17 * sin(phase - 0.57);
	float values[12];
	for (int i = 0; i < 12; i++) {
		vec2 at = vec2((col + 0.5) * 5.0, top + (float(i) + 0.5) * span * reach / 12.0);
		float sample_value = plate_at(at / size, 2.4);
		for (int j = 0; j < i; j++) {
			float previous = values[j];
			values[j] = min(previous, sample_value);
			sample_value = max(previous, sample_value);
		}
		values[i] = sample_value;
	}
	// Reconstructing a run boundary at fractional DPI can put the first
	// pixel just below zero. Keep both sample indices inside the column.
	float local = clamp((p.y - top) / span, 0.0, 1.0);
	float pull = min(1.0, local / extent);
	float rank = mix(pull, pull * pull, 0.41 + 0.35 * tension) * 11.0;
	int index = min(10, int(rank));
	float tone = mix(values[index], values[index + 1], rank - float(index));
	float feather = 1.18 / span + 0.0065;
	float cut = 1.0 - smoothstep(extent - feather, extent + feather, local);
	projection = uv + vec2(0.0, (0.72 * drag + 0.42 * tension) * cut / size.y);
	float tail = exp(-max(0.0, local - extent) * 22.0);
	float fibre = 1.0 - 0.28 * ruling(p.x, 5.0, 0.43);
	float sort_light = 0.79 * tone + (0.19 + 0.72 * peak) * pull * pull;
	float density = (0.052 + sort_light * (0.77 * cut + 0.23 * tail)) * fibre;
	vec3 dye = mix(vec3(0.93, 0.26, 0.046), vec3(1.0, 0.94, 0.35), seed + 0.21 * tone);
	vec3 negative = vec3(0.07, 0.037, 0.093) + density * dye + 0.26 * density * density;
	vec3 positive = vec3(1.0, 0.95, 0.77) - density * mix(vec3(0.3, 0.81, 0.76), vec3(0.96, 0.49, 0.11), seed);
	return stock(negative, positive);
}
