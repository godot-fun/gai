// Photographic processes

// A finite light source projects a wider penumbra towards the far edge.
vec3 noir(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	float diffused = plate_at(uv, 4.8);
	float emulsion = plate_at(uv, 1.65);
	float pitch = clamp(0.12 * min(size.x, size.y), 36.0, 108.0);
	float plane = (p.y + 0.46 * p.x) / (pitch * (1.0 + 0.19 * uv.x));
	float edge = abs(fract(plane + 0.18) - 0.5);
	float focus = 0.021 + 0.17 * uv.y * uv.y + 0.047 * diffused;
	float slit = 1.0 - smoothstep(0.194 - focus, 0.194 + focus, edge);
	float penumbra = 1.0 - smoothstep(0.11, 0.46, edge);
	float rail = abs(fract((p.x - p.y * 0.18) / (pitch * 4.8) + 0.27) - 0.5);
	float shade = smoothstep(0.014, 0.062 + focus * 0.34, rail);
	float light = 0.23 + 0.77 * exp(-3.7 * dot(uv - vec2(0.74, 0.33), uv - vec2(0.74, 0.33)));
	float haze = 0.08 * fractal_noise(p * vec2(0.003, 0.009)) + 0.08 * penumbra;
	float beam = (0.65 * slit + haze) * light * (0.3 + 0.7 * shade);
	float key = 0.25 * diffused + 0.36 * emulsion;
	vec3 shadow = vec3(0.022, 0.03, 0.047);
	vec3 lamp = vec3(1.0, 0.954, 0.84);
	return stock(mix(shadow, lamp, 0.02 + beam + key), mix(vec3(0.98, 0.96, 0.9), shadow, 0.38 + key - 0.53 * beam));
}

// The edges of a hand-poured plate collect two silver tide lines.
// Follow the short side on small viewports so a clear centre survives.
vec3 photographic_plate(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	float broad = plate_at(uv, 4.6);
	float fine = plate_at(uv, 1.8);
	vec2 border = min(uv, 1.0 - uv) * size;
	float pool = fractal_noise(p * 0.014);
	float salt = value_noise(p * vec2(0.023, 0.31));
	float scale = clamp(min(size.x, size.y) / 460.0, 0.32, 1.35);
	float dist = min(border.x, border.y) / scale + (pool - 0.5) * 74.0 + salt * 3.8;
	float stain = 1.0 - smoothstep(-4.0, 63.0, dist);
	float rim = exp(-abs(dist - 15.0) * 0.26) + 0.68 * exp(-abs(dist - 24.0 + salt * 3.0) * 0.46);
	float clumps = fractal_noise(p * vec2(0.0037, 0.012) + 0.9 * pool);
	float latent = 0.2 + 0.45 * broad + 0.5 * abs(fine - broad) + 0.46 * max(0.0, plate_at(uv, 5.9) - fine);
	float silver = latent + 0.45 * (clumps - 0.5) + 0.27 * (pool - 0.5) + 0.115 * salt;
	vec3 emulsion = stock(mix(vec3(0.05, 0.065, 0.09), vec3(0.74, 0.84, 0.9), silver),
		mix(vec3(1.0, 0.95, 0.86), vec3(0.17, 0.23, 0.31), silver));
	vec3 edge = mix(vec3(0.11, 0.064, 0.051), vec3(0.87, 0.52, 0.2), 0.18 + 0.39 * pool);
	vec3 image = mix(emulsion, edge, stain * (0.55 + 0.45 * salt));
	return mix(image, vec3(1.0, 0.88, 0.61), clamp(rim * (0.7 + 0.57 * salt), 0.0, 1.0));
}

// Successive emulsion layers saturate at different distances from the leak.
// Return red light to the unexposed side of high-contrast edges (halation).
vec3 light_leak(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	float fine = plate_at(uv, 1.4);
	float broad = plate_at(uv, 4.2);
	float glow = max(0.0, plate_at(uv, 5.65) - fine);
	float cloud = fractal_noise(p * vec2(0.013, 0.006));
	float streak = value_noise(p * vec2(0.52, 0.0017));
	float gate = uv.x + 0.16 * uv.y + 0.09 * sin(4.5 * uv.y + 0.12 * signal_time);
	float edge = gate + (cloud - 0.5) * 0.22 + 0.005 * streak + 0.081 * broad;
	float leak = 1.0 - smoothstep(0.009, 0.33, abs(edge - 0.89));
	float flash = 1.0 - smoothstep(0.0, 0.115, abs(edge - 0.89));
	float flare = 0.49 * exp(-abs(uv.x + 0.26 * uv.y - 0.17) * 12.0);
	vec3 dye = stock(vec3(0.018, 0.066, 0.104), vec3(0.98, 0.93, 0.81));
	float silver = 0.36 * fine + 0.41 * broad;
	dye += stock(vec3(0.5, 0.78, 0.72), vec3(-0.91, -0.48, -0.39)) * silver;
	float red = leak * (0.91 + 0.16 * cloud) + flare + 0.58 * glow;
	float amber = smoothstep(0.72, 0.97, edge) * (0.78 + 0.22 * cloud);
	vec3 burn = vec3(1.0, 0.116 + 0.45 * amber, 0.047) * (0.94 + 0.06 * streak);
	dye = mix(dye, burn, min(0.96, red + 0.23 * amber));
	return mix(dye, vec3(1.0, 0.97, 0.69), flash * (0.76 + 0.13 * streak));
}

// Draw solid, offset and hidden edges from the same plan. Dashed projections
// also expose the contours when the original text is masked at its true position.
vec3 cyanotype(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	float broad = plate_at(uv, 4.8);
	float fine = plate_at(uv, 1.9);
	float contour = length(plate_gradient(uv, 2.0 / size, 1.3));
	vec2 offset = vec2(26.0, -15.0) / size;
	vec2 slopes = abs(plate_gradient(uv - offset, 4.8 / size, 3.1));
	float ghost = max(slopes.x, slopes.y) - 0.84 * min(slopes.x, slopes.y);
	float projection = abs(plate_at(uv - offset, 3.0) - fine);
	float minor = mesh(p, 16.0, 0.39);
	float grid = mesh(p, 96.0, 0.65);
	float ticks = max(ruling(p.x, 8.0, 0.48) * ruling(p.y, 96.0, 4.1),
		ruling(p.y, 8.0, 0.48) * ruling(p.x, 96.0, 4.1));
	vec2 axis = turn(p, -0.526);
	float hatch = ruling(axis.y, 6.5, 0.76);
	float guide = ruling(axis.y, 83.2, 0.56);
	float hidden = ruling(p.x + p.y, 12.0, 3.83);
	float dimension = ruling(p.y, 96.0, 0.54) * ruling(p.x + 0.5 * p.y, 384.0, 82.0);
	float key = 0.077 * minor + 0.23 * grid + 0.48 * ticks + 0.13 * guide;
	key += 0.24 * broad + 1.18 * contour + 0.34 * hidden * ghost + 0.52 * hatch * projection;
	float fibre = fractal_noise(p * 0.008);
	vec3 base = stock(vec3(0.022, 0.14, 0.34), vec3(0.86, 0.93, 0.98)) + 0.12 * (fibre - 0.5);
	vec3 line = stock(vec3(0.74, 0.98, 1.0), vec3(0.018, 0.13, 0.39));
	vec3 image = mix(base, line, clamp(key, 0.0, 1.0));
	return mix(image, stock(vec3(1.0, 0.75, 0.33), vec3(0.85, 0.22, 0.045)), max(0.27 * smoothstep(0.07, 0.23, ghost) * hidden, dimension * 0.85));
}

// Treat local contrast as an emitter and diffuse it over several radii.
// The cold end has its own long wavelength field even on unprinted paper.
vec3 thermogram(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	float core = plate_at(uv, 2.5);
	float spread = plate_at(uv, 5.3);
	float ambient = plate_at(uv, 7.1);
	float plume = fractal_noise(p * vec2(0.004, 0.008) + 0.47 * spread);
	float current = fractal_noise(p * 0.0057 + vec2(1.9, 3.8) * plume);
	float energy = 0.24 * core + 0.53 * spread + 0.48 * ambient + 0.56 * abs(spread - core);
	float heat = clamp(0.016 + 0.29 * plume + 0.74 * (current - 0.41) + energy, 0.0, 1.0);
	vec3 cold = mix(vec3(0.016, 0.013, 0.102), vec3(0.19, 0.075, 0.65), smoothstep(0.02, 0.31, heat));
	vec3 mid = mix(cold, vec3(0.82, 0.045, 0.28), smoothstep(0.27, 0.56, heat));
	vec3 hot = mix(mid, vec3(1.0, 0.55, 0.038), smoothstep(0.48, 0.78, heat));
	vec3 image = mix(hot, vec3(1.0, 1.0, 0.83), smoothstep(0.71, 0.97, heat));
	float pixels = 0.074 * mesh(p, 5.0, 0.31);
	return stock(image * (1.0 - pixels), mix(vec3(1.0, 0.96, 0.86), image, 0.45 + 0.53 * heat) + pixels);
}

// Electronic signals

// Barrel distortion, defocused guns and phosphor apertures live in three
// different spaces. The reflected highlights belong to the curved cover glass.
vec3 cathode_ray(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	vec2 q = 2.0 * uv - 1.0;
	vec2 curved = q * (1.016 + 0.118 * q.yx * q.yx);
	vec2 at = curved * 0.5 + 0.5;
	vec2 shift = (1.1 + 3.1 * dot(q, q)) * q / size;
	vec3 guns = vec3(plate_at(at + shift, 1.8), plate_at(at, 1.5), plate_at(at - shift, 1.8));
	float halo = plate_at(at, 4.9);
	float line = p.y + 0.016 * size.y * q.x * q.x * q.y;
	float raster = 0.66 + 0.34 * cos(1.3963 * line);
	float flyback = 0.88 + 0.12 * cos(27.0 * uv.y + 2.8 * signal_time);
	vec3 bars = 0.54 + 0.46 * cos(1.0472 * p.x + vec3(0.0, 2.0944, 4.1888));
	vec2 frame = abs(curved) - 0.894;
	float corner = 0.894 + length(max(frame, vec2(0.0))) + min(0.0, max(frame.x, frame.y));
	float face = 1.0 - smoothstep(0.969, 1.007, corner);
	float bezel = exp(-abs(corner - 1.016) * 95.0);
	vec3 emission = (vec3(0.11, 0.39, 0.51) + 0.95 * guns + 0.52 * halo) * raster * flyback * (0.067 + 1.15 * bars);
	vec3 tube = stock(vec3(0.008, 0.017, 0.035) + emission, vec3(1.0, 0.985, 0.91) - emission.bgr);
	float glass = q.y + 0.33 * (q.x - 0.25) * (q.x - 0.25) + 0.09 * q.x;
	float shine = exp(-abs(glass + 0.74) * 21.0) + 0.38 * exp(-abs(glass + 0.59) * 53.0);
	float specular = 0.4 * shine + 0.13 * (1.0 - smoothstep(-0.75, -0.35, glass));
	vec3 surround = stock(vec3(0.022, 0.027, 0.041), vec3(0.48, 0.49, 0.53));
	float reflection = smoothstep(0.39, 0.83, q.x - q.y * 0.56) * smoothstep(1.33, 1.57, q.x - q.y + 0.44);
	specular += reflection * (0.055 + 0.085 * smoothstep(0.42, 0.52, sin(29.0 * q.x - 7.0 * q.y + 3.0 * q.y * q.y)));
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
	float mark = type_mask(local, density, slope);
	vec2 d = abs(fract(local) - 0.5);
	mark *= 1.0 - smoothstep(0.24, 0.76, max(d.x, d.y));
	float halo = plate_at(uv, 5.1);
	vec3 dye = stock(mix(vec3(0.1, 0.95, 0.4), vec3(0.68, 1.0, 0.81), value),
		mix(vec3(0.035, 0.36, 0.27), vec3(0.032, 0.096, 0.17), value));
	vec3 field = stock(vec3(0.013, 0.077, 0.066), vec3(0.89, 0.98, 0.78));
	float glow = 0.047 * cloud + 0.29 * halo + 0.12 * value;
	float ink = mark * (0.4 + 0.5 * seed + 0.3 * cloud);
	return mix(field, dye, min(1.0, glow + ink));
}

// Horizontal time-base error is coherent for a run of scanlines. The
// chroma channel has less bandwidth and reaches the head later than luma.
vec3 tracking(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	float t = 0.56 * signal_time;
	float row = floor(p.y / 2.0);
	float band = value_noise(vec2(row * 0.059, t));
	float fine = value_noise(vec2(row, t * 3.5));
	float head = abs(fract(uv.y * 1.41 + 0.013 * sin(t) + 0.224) - 0.5);
	float skew = exp(-head * 27.0);
	float slip = (band - 0.5) * 13.0 + skew * (46.0 + 52.0 * fine);
	vec2 at = uv + vec2(slip / size.x, 0.0);
	float brightness = plate_at(at, 2.2);
	float colour = plate_at(at - vec2(15.0, 1.0) / size, 3.4);
	float echo = plate_at(at + vec2(21.0, 0.0) / size, 2.8);
	float stripe = sin(17.9 * uv.y + 0.4 * band + 0.39 * t);
	float roll = 0.5 + 0.5 * cos(8.1 * uv.y + 0.3 * t);
	vec3 bleed = mix(vec3(0.065, 0.4, 0.75), vec3(0.99, 0.125, 0.33), 0.5 + 0.5 * stripe);
	float noise = value_noise(vec2((p.x + slip) * 0.064, row * 5.1 + t));
	float dropout = smoothstep(0.47, 0.81, noise) * (skew + 0.44 * smoothstep(0.8, 1.0, band));
	float scan = 0.076 * cos(p.y * 2.0944) + (fine - 0.5) * 0.097;
	vec3 image = vec3(0.037, 0.054, 0.12) + (0.1 + 0.24 * roll + 0.14 * band) * bleed;
	image += vec3(0.58 * colour, 0.51 * brightness, 0.54 * echo) + scan + dropout * vec3(0.84, 0.73, 0.52);
	return stock(image, vec3(1.04, 1.07, 1.04) - 0.8 * image.gbr);
}

// Integrate the neighbouring traces that can bend into this pixel.
// A narrower white core inside the green phosphor bloom separates crossings.
vec3 trace_monitor(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	float pitch = 15.0;
	float row = floor(p.y / pitch);
	float core = 0.0;
	float halo = 0.0;
	float sweep = signal_time * 0.91;
	for (int i = -2; i <= 4; i++) {
		float beam = row + float(i);
		float centre = (beam + 0.5) * pitch;
		vec2 at = vec2(p.x, centre) / size;
		float value = plate_at(at, 3.05);
		float envelope = 0.18 + 0.82 * pow(0.5 + 0.5 * cos(0.014 * p.x + beam * 0.087 + 0.4 * sweep), 2.0);
		float carrier = sin(0.027 * p.x + beam * 0.31 + sweep) + 0.48 * sin(0.043 * p.x - beam * 0.29);
		float lift = 2.3 * value + envelope * carrier * (1.17 + 0.24 * activity);
		float d = abs(p.y - centre + pitch * lift);
		core = max(core, (1.0 - smoothstep(0.31, 1.35, d)) * (0.53 + 0.41 * envelope + 0.3 * value));
		halo += exp(-d * 0.35) * (0.23 + 0.29 * value);
	}
	float grid = mesh(p, pitch * 5.0, 0.62);
	float density = 0.11 * grid + halo + 0.86 * core;
	vec3 negative = vec3(0.016, 0.055, 0.11) + vec3(0.01, 0.83, 0.86) * density + 0.51 * core * core;
	vec3 positive = vec3(0.88, 0.97, 0.96) - vec3(0.9, 0.52, 0.33) * density;
	return stock(negative, positive);
}

// Sort twelve samples along each column run on this frame. Adjacent runs
// start at different heights. Interpolating ranks keeps the long streaks smooth.
vec3 column_sort(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	float col = floor(p.x / 5.0);
	float seed = random_noise(vec2(col, 18.0));
	float group = value_noise(vec2(col * 0.085, 9.0));
	float span = min(size.y * 0.95, 73.0 + 226.0 * group + 51.0 * seed);
	float start = (group + 0.41 * seed) * span;
	float run = floor((p.y + start) / span);
	float top = run * span - start;
	float values[12];
	for (int i = 0; i < 12; i++) {
		vec2 at = vec2((col + 0.5) * 5.0, top + (float(i) + 0.5) * span / 12.0);
		float sample_value = plate_at(at / size, 2.4);
		for (int j = 0; j < i; j++) {
			float previous = values[j];
			values[j] = min(previous, sample_value);
			sample_value = max(previous, sample_value);
		}
		values[i] = sample_value;
	}
	float local = (p.y - top) / span;
	float rank = local * 11.0;
	int index = min(10, int(floor(rank)));
	float tone = mix(values[index], values[index + 1], fract(rank));
	float peak = random_noise(vec2(col, run));
	float fibre = 1.0 - 0.28 * ruling(p.x, 5.0, 0.43);
	float density = (0.052 + 0.79 * tone + (0.14 + 0.72 * peak) * local * local) * fibre;
	vec3 dye = mix(vec3(0.93, 0.26, 0.046), vec3(1.0, 0.94, 0.35), seed + 0.21 * tone);
	vec3 negative = vec3(0.07, 0.037, 0.093) + density * dye + 0.26 * density * density;
	vec3 positive = vec3(1.0, 0.95, 0.77) - density * mix(vec3(0.3, 0.81, 0.76), vec3(0.96, 0.49, 0.11), seed);
	return stock(negative, positive);
}
