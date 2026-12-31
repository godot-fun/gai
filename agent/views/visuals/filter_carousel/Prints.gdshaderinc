// Ink and pigment

// The screen frequency stays fixed. Vary dot area with the local ink load,
// and turn each plate independently to form small rosettes where inks overlap.
float ink_dot(vec2 p, float angle, float amount) {
	vec2 cell = fract(turn(p, angle) / 13.0) - 0.5;
	float radius = 0.55 * sqrt(clamp(amount, 0.0, 1.0));
	float edge = 0.052 / pattern_scale;
	return 1.0 - smoothstep(radius - edge, radius + edge, length(cell));
}

vec3 newsprint(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	float wide = plate_at(uv, 4.6);
	float contour = abs(plate_at(uv, 1.4) - wide);
	float pulp = fractal_noise(p * 0.017);
	float shade = smoothstep(0.32, 0.75, value_noise(p * 0.0038 + 0.33 * wide));
	vec2 register_error = vec2(pulp - 0.5, shade - 0.5) * 2.8;
	float a = ink_dot(p + register_error, 0.262, 0.022 + 0.51 * shade + 0.57 * wide);
	float b = ink_dot(p - register_error, 1.309, 0.44 - 0.426 * shade + 0.47 * plate_at(uv + 3.1 / size, 3.6));
	float c = ink_dot(p + vec2(2.0, 3.5), 0.0, 0.015 + 0.24 * pulp + 0.54 * contour);
	float k = ink_dot(p, 0.785, 0.03 + 0.92 * contour + 0.2 * wide);
	vec3 cyan = vec3(0.028, 0.64, 0.8);
	vec3 red = vec3(0.99, 0.16, 0.32);
	vec3 yellow = vec3(1.0, 0.76, 0.12);
	vec3 print_color = vec3(0.99, 0.93, 0.78);
	print_color *= mix(vec3(1.0), cyan, a) * mix(vec3(1.0), red, b) * mix(vec3(1.0), yellow, c);
	print_color *= 1.0 - 0.65 * k;
	vec3 ink = vec3(0.046, 0.069, 0.14) + 0.14 * wide;
	ink += 0.49 * a * cyan + 0.61 * b * red + 0.31 * c * yellow;
	return stock(ink * (1.0 - 0.81 * k), mix(vec3(1.0, 0.95, 0.84), print_color, 0.79)) + (pulp - 0.5) * 0.18;
}

// Lay down slightly overlapping dabs. The palette knife turns along local
// isophotes. A high ridge catches raking light on the leading side of the dab.
vec3 impasto(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	vec2 cell = floor(p / 24.0);
	float relief = 0.0;
	float pressure = plate_at(uv, 3.5);
	vec3 pigment = stock(vec3(0.034, 0.084, 0.14), vec3(0.96, 0.875, 0.71));
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 id = cell + vec2(float(i), float(j));
			float seed = random_noise(id);
			vec2 centre = (id + 0.5 + 0.5 * (vec2(seed, random_noise(id + 13.0)) - 0.5)) * 24.0;
			vec2 at = centre / size;
			float density = plate_at(at, 4.0);
			vec2 slope = plate_gradient(at, 12.0 / size, 4.0);
			float drift = value_noise(centre / 162.0);
			float angle = 5.2 * drift - 2.7 + (seed - 0.5) * 0.96;
			angle = mix(angle, azimuth(slope) + 1.57, smoothstep(0.04, 0.26, length(slope)));
			vec2 q = turn(p - centre, angle) / vec2(23.0 + 5.5 * seed, 9.0 + 6.0 * seed);
			q.y += (seed - 0.41) * q.x * q.x * 0.69;
			float bristle = value_noise(vec2(q.x, q.y * 7.2) + id * 18.0);
			float d = length(vec2(q.x, q.y * 0.9)) + 0.23 * abs(q.x) * (bristle - 0.5);
			float edge = 1.0 - smoothstep(0.87, 1.025, d);
			float ridge = exp(-abs(d - 0.81) * 14.0);
			float h = (0.32 + 0.27 * seed + 0.21 * bristle + 0.3 * ridge + 0.26 * density) * edge;
			float mix_paint = smoothstep(0.0, 0.13, h - relief);
			float zone = value_noise(centre * 0.005 + 7.4) + 0.26 * density;
			vec3 blue = mix(vec3(0.037, 0.11, 0.34), vec3(0.046, 0.64, 0.69), seed);
			vec3 warm = mix(vec3(0.86, 0.23, 0.097), vec3(1.0, 0.85, 0.34), seed);
			vec3 dab = mix(blue, warm, smoothstep(0.47, 0.62, zone + 0.16 * (seed - 0.5)));
			dab = mix(dab, vec3(1.0, 0.93, 0.76), 0.48 * density + 0.27 * bristle);
			pigment = mix(pigment, dab, mix_paint);
			relief = max(relief, h);
		}
	}
	vec2 slope = vec2(dFdx(relief), dFdy(relief)) * pattern_scale;
	float light = dot(normalize(vec3(-slope, 0.21)), vec3(-0.48, -0.63, 0.61));
	float glint = pow(max(0.0, light), 8.0);
	vec3 color = pigment * (0.45 + 0.38 * light + 0.19 * pressure) + 0.26 * glint;
	return stock(color * 0.88, mix(vec3(1.0, 0.94, 0.8), color, 0.76));
}

// Each wet edge deposits more pigment than the wash behind it. The two
// layers bleed at different scales, leaving dry tooth between pools of colour.
vec3 watercolor(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	float rough = fractal_noise(p * 0.067);
	float fibres = value_noise(p * vec2(0.38, 0.68));
	vec2 bleed = vec2(rough - 0.5, fractal_noise(p * 0.053 + 8.2) - 0.5);
	float density = plate_at(uv + 15.0 * bleed / size, 3.6);
	float wash = plate_at(uv, 5.8);
	vec2 q = p * 0.0043 + 0.14 * bleed;
	float wet = fractal_noise(q + 0.51 * wash + fractal_noise(q * 1.71) * 0.68);
	float dry = fractal_noise(q * 1.48 + vec2(wet, rough * 0.14) + 21.0);
	float cobalt = wet + 0.24 * density + 0.056 * (fibres - 0.5);
	float ochre = dry + 0.14 * wash + 0.12 * (rough - 0.5);
	float first = 0.14 * smoothstep(0.28, 0.43, cobalt) + 0.38 * smoothstep(0.445, 0.49, cobalt);
	first += 0.38 * smoothstep(0.56, 0.69, cobalt) + 0.34 * exp(-abs(cobalt - 0.46) * 115.0);
	float second = 0.7 * smoothstep(0.55, 0.67, ochre) + 0.31 * exp(-abs(ochre - 0.57) * 88.0);
	float granule = (fibres - 0.5) * 0.1 + (rough - 0.5) * 0.23;
	vec3 sheet = stock(vec3(0.054, 0.101, 0.15), vec3(0.995, 0.941, 0.815)) + granule;
	vec3 blue = stock(vec3(0.087, 0.68, 0.58), vec3(0.027, 0.37, 0.39));
	vec3 rust = mix(vec3(0.87, 0.09, 0.14), vec3(1.0, 0.63, 0.42), smoothstep(0.51, 0.72, dry));
	vec3 image = mix(sheet, blue + granule, clamp(first, 0.0, 1.0));
	return mix(image, rust + granule, second) + stock(vec3(0.26), vec3(-0.31)) * abs(density - wash);
}

// Stagger the beginning of each stroke. Vary the pressure and let the
// pencil lift off the tooth of the paper towards either end of its path.
float pencil_stroke(vec2 axis, vec2 stroke, float pressure, float tooth) {
	vec2 grid = axis / stroke;
	grid.x += random_noise(vec2(floor(grid.y), 7.0));
	vec2 id = floor(grid);
	vec2 local = fract(grid) - 0.5;
	float weight = random_noise(id);
	float tilt = (random_noise(id + 19.0) - 0.5) * 0.48;
	float bend = (weight - 0.5) * (0.28 - 1.2 * local.x * local.x);
	float d = abs(local.y + local.x * tilt + bend + 0.13 * (tooth - 0.5));
	float taper = 1.0 - smoothstep(0.11 + 0.17 * weight, 0.5, abs(local.x));
	float radius = (0.14 + 0.24 * pressure) * taper;
	float wax = 1.0 - smoothstep(radius * 0.45, radius + 0.04, d);
	return wax * taper * (0.55 + 0.45 * weight) * (0.43 + 0.77 * tooth);
}

vec3 wax_pencil(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	vec2 axis = turn(p, 0.76);
	float broad = plate_at(uv, 4.9);
	float detail = plate_at(uv, 2.27);
	float fibre = value_noise(axis * vec2(0.018, 0.41));
	float pulp = fractal_noise(p * vec2(0.037, 0.023));
	float tooth = 0.39 * fibre + 0.61 * random_noise(p);
	vec2 grain = vec2(value_noise(axis * 0.007), value_noise(0.011 * axis + 45.0)) - 0.5;
	vec2 tracks = axis + 42.0 * grain + 8.0 * sin(axis.yx * 0.017 + 3.1 * broad);
	float pressure = 0.07 + 0.54 * pulp + 0.42 * detail + 0.26 * grain.x;
	float red = pencil_stroke(tracks, vec2(87.0, 8.3), pressure, tooth) * (0.79 + 1.14 * grain.x);
	float blue = pencil_stroke(turn(axis - 32.0 * grain.yx, -1.14), vec2(74.0, 11.0), pressure, tooth) * (0.78 - 1.12 * grain.x);
	float gold = pencil_stroke(turn(tracks, 0.14), vec2(52.0, 5.3), pressure, tooth);
	vec3 night = vec3(0.11, 0.084, 0.155) + 0.15 * broad;
	night += red * vec3(0.87, 0.11, 0.082) + blue * vec3(0.02, 0.38, 0.81) + gold * vec3(0.76, 0.55, 0.17);
	vec3 day = vec3(1.0, 0.944, 0.8) - 0.18 * broad;
	day -= red * vec3(0.096, 0.72, 0.6) + blue * vec3(0.94, 0.56, 0.18) + gold * vec3(0.028, 0.32, 0.73);
	return stock(night, day) + 0.17 * (pulp - 0.5);
}

// The dark cut and its burnished lip are distinct strokes. Both deform
// with the screenshot, so the plate cuts deeper at the outline of a panel.
vec3 intaglio(vec2 uv, vec2 size) {
	vec2 axis = turn(uv * size, -0.36);
	float fine = plate_at(uv, 1.75);
	float broad = plate_at(uv, 4.5);
	float key = smoothstep(0.04, 0.36, abs(fine - broad));
	float warp = 15.0 * broad + 4.5 * fine;
	vec2 scroll = sin(axis * vec2(0.024, 0.032));
	float a = axis.y + 23.0 * scroll.x * scroll.y + warp;
	float b = axis.x - 23.0 * scroll.y + 18.0 * scroll.x - warp;
	float first = engraved_line(a, 11.0, 0.79 + 0.76 * fine);
	float second = engraved_line(b, 11.7, 0.54 + 0.48 * broad);
	float trim = engraved_line(a - 2.1, 11.0, 0.63);
	float backing = engraved_line(b + 3.2, 46.8, 1.54);
	float flash = 0.5 + 0.5 * cos(axis.x * 0.013 + 0.24 * signal_time);
	vec3 field = stock(vec3(0.095, 0.06, 0.115), vec3(1.0, 0.94, 0.76));
	vec3 ink = stock(vec3(0.91, 0.49, 0.17), vec3(0.29, 0.104, 0.047));
	float density = 0.054 + 0.25 * broad + 0.22 * key + 0.6 * first + 0.32 * second + 0.095 * backing;
	vec3 color = mix(field, ink, min(1.0, density));
	return mix(color, stock(vec3(1.0, 0.85, 0.53), vec3(0.83, 0.41, 0.073)), trim * (0.27 + 0.52 * flash));
}

// Spatial transformations
