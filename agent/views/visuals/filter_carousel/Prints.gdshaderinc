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
	vec2 grain = vec2(value_noise(axis * 0.006), value_noise(0.012 * axis + 45.0)) - 0.5;
	float area = smoothstep(0.21, 0.81, value_noise(axis * 0.005 + 39.0) + 0.23 * broad);
	vec2 tracks = axis + 42.0 * grain + 8.0 * sin(axis.yx * 0.017 + 3.1 * broad);
	float pressure = 0.07 + 0.54 * pulp + 0.42 * detail + 0.26 * grain.x;
	float red = pencil_stroke(tracks, vec2(87.0, 8.3), pressure, tooth) * (0.12 + 0.86 * area);
	float blue = pencil_stroke(turn(axis - 32.0 * grain.yx, -1.14), vec2(74.0, 11.0), pressure, tooth) * (1.0 - 0.91 * area);
	float gold = pencil_stroke(turn(tracks, 0.14), vec2(52.0, 7.1), pressure, tooth) * (0.41 + 0.72 * grain.y);
	vec3 night = mix(vec3(0.041, 0.107, 0.22), vec3(0.28, 0.063, 0.067), area) + 0.16 * broad;
	night += red * vec3(0.87, 0.11, 0.082) + blue * vec3(0.02, 0.38, 0.81) + gold * vec3(0.76, 0.55, 0.17);
	vec3 day = mix(vec3(0.75, 0.92, 0.94), vec3(1.0, 0.83, 0.61), area) - 0.18 * broad;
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

// Each sheet is cut on a jittered lattice. Shared vertices keep adjoining
// triangles watertight, including when the viewport is resized.
vec2 crease_vertex(vec2 id) {
	return id + 0.57 * (vec2(random_noise(id + 7.0), random_noise(id - 23.0)) - 0.5);
}

float cross_2d(vec2 a, vec2 b) {
	return a.x * b.y - a.y * b.x;
}

vec3 origami(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	vec2 grid = vec2(p.x + p.y * 0.28, p.y) / vec2(85.0, 64.0);
	vec2 nearest = floor(grid + 0.5);
	vec2 centre = grid;
	float edge = -2.0;
	vec2 slope = vec2(0.0);
	vec3 bary = vec3(0.0);
	for (int j = -1; j <= 0; j++) {
		for (int i = -1; i <= 0; i++) {
			vec2 base = nearest + vec2(float(i), float(j));
			vec2 a = crease_vertex(base);
			vec2 b = crease_vertex(base + 1.0);
			vec2 c = crease_vertex(base + (cross_2d(b - a, grid - a) > 0.0 ? vec2(0.0, 1.0) : vec2(1.0, 0.0)));
			float inv = 1.0 / cross_2d(b - a, c - a);
			float u = cross_2d(grid - a, c - a) * inv;
			float v = cross_2d(b - a, grid - a) * inv;
			float dist = min(min(u, v), 1.0 - u - v);
			if (dist > edge) {
				edge = dist;
				bary = vec3(u, v, 1.0 - u - v);
				centre = (a + b + c) / 3.0;
				float h = random_noise(floor(a + 0.5));
				float hb = random_noise(floor(b + 0.5)) - h;
				float hc = random_noise(floor(c + 0.5)) - h;
				vec2 axis = (hb * (c - a) - hc * (b - a)) * inv;
				slope = vec2(axis.y, -axis.x);
			}
		}
	}
	vec2 point = centre * vec2(85.0, 64.0);
	point.x -= 0.28 * point.y;
	float density = plate_at(point / size, 4.35);
	float fold = dot(normalize(vec3(slope, 0.54)), vec3(-0.6, -0.61, 0.48));
	float light = clamp(0.43 + 0.46 * fold + 0.26 * density + 0.16 * (bary.x - bary.y), 0.0, 1.0);
	float seam = exp(-max(0.0, edge) * 145.0);
	float occlusion = exp(-abs(bary.y) * 10.0);
	vec3 shadow = stock(vec3(0.12, 0.043, 0.13), vec3(0.39, 0.107, 0.13));
	vec3 middle = stock(vec3(0.58, 0.148, 0.13), vec3(0.98, 0.57, 0.39));
	vec3 highlight = stock(vec3(1.0, 0.82, 0.52), vec3(1.0, 0.98, 0.81));
	vec3 paper_face = mix(shadow, middle, smoothstep(0.01, 0.67, light));
	paper_face = mix(paper_face, highlight, smoothstep(0.6, 1.0, light));
	return paper_face * (1.0 - 0.23 * occlusion) + (0.21 * light - 0.038) * seam;
}

// Trace a ray through an isometric height field. In grid space the view
// direction is (1, 1, 1). Visit the next cell boundary, not a fixed depth slice.
float relief_height(vec2 cell, vec2 size, float pitch) {
	vec2 centre = cell + 0.5;
	vec2 p = vec2(0.8660254 * (centre.x - centre.y), 0.5 * (centre.x + centre.y)) * pitch;
	float value = plate_at(p / size, 4.6);
	float height = 0.27 + 0.89 * value_noise(cell * 0.16) + 0.88 * random_noise(cell) + 0.95 * value;
	return floor(4.0 * height) * 0.25;
}

vec3 isometric(vec2 uv, vec2 size) {
	float pitch = 33.0;
	vec2 p = uv * size / pitch;
	vec2 ray = p.y + vec2(p.x, -p.x) * 0.57735027;
	float depth = 3.01;
	int face = 0;
	vec2 coord = vec2(0.0);
	vec2 cell = vec2(0.0);
	for (int i = 0; i < 8; i++) {
		vec2 position = ray + depth;
		cell = floor(position);
		vec2 d = fract(position);
		float exit_z = depth - min(d.x, d.y);
		float height = relief_height(cell, size, pitch);
		if (height > exit_z) {
			if (height <= depth) {
				face = 0;
				depth = height;
				coord = fract(ray + height);
			} else {
				coord = vec2(face == 1 ? d.y : d.x, height - depth);
			}
			break;
		}
		face = d.x < d.y ? 1 : 2;
		depth = exit_z - 0.0001;
	}
	float distance = min(min(coord.x, 1.0 - coord.x), face == 0 ? min(coord.y, 1.0 - coord.y) : coord.y);
	float lip = exp(-abs(distance) * 71.0);
	float occlusion = face == 0 ? 0.16 * exp(-distance * 6.0) : 0.24 * clamp(coord.y, 0.0, 1.0);
	float diffuse = face == 0 ? 0.86 : (face == 1 ? 0.24 : 0.51);
	float glow = clamp(0.24 * depth + 0.29 * random_noise(cell + 9.0), 0.0, 1.0);
	vec3 ceramic = mix(vec3(0.1, 0.24, 0.59), vec3(0.51, 0.92, 1.0), glow);
	if (random_noise(cell - 11.0) > 0.92) ceramic = vec3(1.0, 0.51, 0.18);
	vec3 tower = ceramic * (diffuse - occlusion + 0.14 * glow) + 0.3 * lip;
	return stock(tower, mix(vec3(0.97, 0.94, 0.87), tower, 0.67));
}

// Fold radial distance as well as azimuth. All twelve mirrored sectors
// see the same narrow strip of the real screen through differently cut facets.
vec3 mirror_cut(vec2 uv, vec2 size) {
	vec2 p = (uv - 0.5) * size;
	float radius = length(p) / min(size.x, size.y);
	float angle = azimuth(p) * 1.9098593;
	float axis = abs(fract(angle + 0.5) - 0.5) * 2.0;
	float sector = axis * 0.26179939;
	vec2 q = radius * vec2(cos(sector), sin(sector));
	vec2 diamond = 4.6 * vec2(q.x + 1.74 * q.y, q.x - 1.74 * q.y);
	vec2 local = abs(fract(diamond) - 0.5) * 2.0;
	float bevel = min(local.x, local.y);
	float facet = abs(local.x - local.y);
	vec2 at = vec2(0.026, 0.044) + local * vec2(0.364, 0.88);
	float print_value = plate_at(at, 2.84);
	float reflection = plate_at(vec2(0.97, 0.95) - at.yx * 0.86, 3.75);
	float glint = exp(-bevel * 36.0) + 0.61 * exp(-facet * 73.0);
	float tilts = 0.5 + 0.5 * cos(3.14159 * dot(floor(diamond), vec2(1.0, 0.5)) + 0.14 * signal_time);
	float cut = local.x > local.y ? 0.78 : 0.38;
	float level = 0.136 + cut * (0.66 * tilts + 0.54 * facet) + 0.42 * print_value + 0.24 * reflection;
	vec3 jewel = mix(vec3(0.059, 0.44, 0.72), vec3(0.69, 0.15, 0.67), local.x);
	jewel = mix(jewel, vec3(0.99, 0.72, 0.31), smoothstep(0.72, 0.93, local.y));
	vec3 color = pow(max(0.0, level), 1.44) * jewel + vec3(0.36, 0.41, 0.48) * glint;
	return stock(vec3(0.032, 0.04, 0.13) + color, mix(vec3(0.98, 0.92, 1.0), color, 0.53) + 0.22 * glint);
}

// One turn advances by an integer number of arms. Wrapping only that
// periodic coordinate keeps both sides of the atan seam identical.
vec3 logarithmic_spiral(vec2 uv, vec2 size) {
	vec2 p = (uv - 0.5) * size;
	float radius = max(1.0, length(p));
	float r = log(radius / min(size.x, size.y));
	float angle = azimuth(p);
	float lane = 2.88 * r - 0.63661977 * angle + 0.08 * signal_time;
	float t = fract(lane);
	float face = sqrt(max(0.0, 1.0 - (2.0 * t - 1.0) * (2.0 * t - 1.0)));
	vec2 polar = vec2(cos(angle + r * 0.63), sin(angle + r * 0.63));
	vec2 at = 0.5 + polar * (0.12 + 0.36 * t);
	float map = plate_at(at, 3.6);
	float etch = engraved_line(lane * 74.0, 7.4, 0.46);
	float edge = exp(-abs(t - 0.061) * 116.0) + 0.38 * exp(-abs(t - 0.099) * 178.0);
	float shine = exp(-abs(t - 0.29 - 0.2 * polar.y - 0.067 * map) * 13.0);
	float shadow = 1.0 - smoothstep(0.16, 1.0, t);
	float value = face * (0.12 + 0.41 * shadow + 0.16 * polar.x + 0.29 * map);
	vec3 color = mix(vec3(0.052, 0.026, 0.085), vec3(0.97, 0.47, 0.1), value);
	color += vec3(1.0, 0.77, 0.39) * (0.44 * shine + 0.79 * edge + 0.14 * etch);
	color *= smoothstep(1.0, 23.0, radius);
	return stock(color, mix(vec3(1.0, 0.925, 0.66), color, 0.72));
}

// A stack of cut paper sheets. The local height gradient gives both the
// width of the exposed paper edge and the length of its shadow in pixels.
vec3 topography(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	float broad = plate_at(uv, 5.8);
	float detail = plate_at(uv, 3.45);
	vec2 field = p * 0.0033;
	vec2 drift = vec2(fractal_noise(field * 1.7), fractal_noise(field * 1.6 + 14.0));
	float contour = fractal_noise(field + 0.79 * drift);
	float h = 13.6 * contour + 3.7 * broad + 1.1 * detail;
	vec2 slope = vec2(dFdx(h), dFdy(h)) * pattern_scale;
	float span = max(0.019, length(slope));
	float aspect = dot(slope / span, vec2(0.66, 0.75));
	float u = fract(h);
	float level = (floor(h) + smoothstep(1.0 - min(span, 0.44), 1.0, u)) / 13.0;
	float coast = exp(-min(u, 1.0 - u) / (0.76 * span));
	float lip = exp(-u / (1.67 * span)) * max(0.0, aspect);
	float shade = exp(-(1.0 - u) / (4.1 * span)) * max(0.0, -aspect);
	float index_line = 1.0 - smoothstep(0.02, 0.11, abs(fract(h / 3.0 + 0.5) - 0.5));
	vec3 ocean = mix(vec3(0.017, 0.065, 0.19), vec3(0.039, 0.51, 0.51), smoothstep(0.19, 0.58, level));
	vec3 land = mix(ocean, vec3(0.95, 0.86, 0.51), smoothstep(0.565, 0.82, level));
	vec3 base = stock(land * 0.79, mix(vec3(1.0, 0.944, 0.82), land, 0.73));
	vec3 ink = stock(vec3(0.98, 0.85, 0.44), vec3(0.36, 0.18, 0.048));
	vec3 sheet = mix(base, ink, coast * (0.19 + 0.67 * index_line));
	return sheet * (1.0 - 0.59 * shade) + 0.38 * lip;
}
