// Ink and pigment

vec2 bent_bristles(vec2 q, float seed) {
	q.y += (seed - 0.41) * q.x * q.x * 0.69;
	return q;
}

// Height, brush grooves, wet paint and the advancing edge in stroke space.
vec4 knife_profile(vec2 q, vec2 id, float seed, float density, float tip, float settle) {
	q = bent_bristles(q, seed);
	float bristle = value_noise(vec2(q.x, q.y * 7.2) + id * 18.0);
	float d = length(vec2(q.x, q.y * 0.9)) + 0.23 * abs(q.x) * (bristle - 0.5);
	float reach = tip - q.x - 0.12 * (bristle - 0.5);
	float wet = smoothstep(-0.14, 0.14, reach) * settle;
	float bead = exp(-abs(reach) * 9.0) * settle;
	float edge = 1.0 - smoothstep(0.79, 0.99, d - 0.078 * wet);
	float ridge = exp(-abs(d - 0.78 - 0.078 * wet) * 14.0);
	float h = 0.27 + 0.23 * seed + 0.19 * bristle + 0.28 * ridge + 0.22 * density;
	return vec4((h + 0.32 * wet + 0.22 * bead) * edge, bristle, wet, bead);
}

// Each dab keeps its underpainting. The knife builds a wet edge in
// stroke space, then the layer settles into the grooves beneath the next pass.
vec3 impasto(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	vec2 cell = floor(p / 24.0);
	float relief = 0.0;
	vec4 heights = vec4(0.0);
	float gloss = 0.0;
	float pressure = plate_at(uv, 3.5);
	vec3 pigment = stock(vec3(0.034, 0.084, 0.14), vec3(0.96, 0.875, 0.71));
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 id = cell + vec2(float(i), float(j));
			float seed = random_noise(id);
			vec2 centre = (id + 0.5 + 0.5 * (vec2(seed, random_noise(id + 13.0)) - 0.5)) * 24.0;
			vec2 delta = p - centre;
			if (dot(delta, delta) >= 900.0) continue;
			vec2 at = centre / size;
			vec2 slope = plate_gradient(at, 12.0 / size, 4.0);
			float drift = value_noise(centre / 162.0);
			float angle = 5.2 * drift - 2.7 + (seed - 0.5) * 0.96;
			angle = mix(angle, azimuth(slope) + 1.57, smoothstep(0.04, 0.26, length(slope)));
			vec2 axis = vec2(cos(angle), sin(angle));
			vec2 radii = vec2(23.0 + 5.5 * seed, 9.0 + 6.0 * seed);
			vec2 q = vec2(dot(delta, axis), dot(delta, vec2(-axis.y, axis.x))) / radii;
			// The wet edge extends to 1.068. Include the four slope
			// samples and the maximum bristle displacement before culling.
			vec2 support_axis = bent_bristles(q, seed) * vec2(1.0, 0.9);
			float limit = 1.17 + 0.115 * abs(q.x);
			if (dot(support_axis, support_axis) > limit * limit) continue;
			float density = plate_at(at, 4.0);
			float rhythm = 0.248 * signal_time - dot(id, vec2(0.064, 0.029)) + drift + 0.27 * seed;
			float phase = fract(rhythm + 0.094 * sin(0.72 * signal_time - 5.3 * drift));
			float tip = 2.48 * smoothstep(0.0, 0.51, phase) - 1.25;
			float settle = 1.0 - smoothstep(0.49, 0.98, phase);
			float support = 1.0 - smoothstep(28.0, 30.0, length(delta));
			vec4 paint = knife_profile(q, id, seed, density, tip, settle);
			float h = paint.x * support;
			float bristle = paint.y;
			float wet = paint.z;
			float bead = paint.w;
			// Centred slopes at a fixed distance on the painting
			// avoid pairing adjacent pixels into broken, two-pixel highlights.
			vec2 dx = vec2(axis.x, -axis.y) * 0.62 / radii;
			vec2 dy = axis.yx * 0.62 / radii;
			vec4 around = vec4(knife_profile(q + dx, id, seed, density, tip, settle).x,
				knife_profile(q - dx, id, seed, density, tip, settle).x,
				knife_profile(q + dy, id, seed, density, tip, settle).x,
				knife_profile(q - dy, id, seed, density, tip, settle).x);
			heights = max(heights, support * around);
			float mix_paint = smoothstep(0.0, 0.18, h - relief);
			float zone = value_noise(centre * 0.005 + 7.4) + 0.26 * density;
			vec3 blue = mix(vec3(0.037, 0.11, 0.34), vec3(0.046, 0.64, 0.69), seed);
			vec3 warm = mix(vec3(0.86, 0.23, 0.097), vec3(1.0, 0.85, 0.34), seed);
			vec3 dab = mix(blue, warm, smoothstep(0.47, 0.62, zone + 0.16 * (seed - 0.5) + 0.14 * (wet - 0.43)));
			dab = mix(dab, vec3(1.0, 0.93, 0.76), 0.46 * density + 0.22 * bristle + 0.17 * bead);
			pigment = mix(pigment, dab * (0.83 + 0.34 * wet), mix_paint);
			gloss = mix(gloss, wet, mix_paint);
			relief = max(relief, h);
		}
	}
	vec2 slope = (heights.xz - heights.yw) / 1.24;
	float rake = 0.96 + 0.78 * sin(0.73 * signal_time) + 0.26 * sin(1.3 * signal_time + 4.7 * uv.x);
	float light = dot(normalize(vec3(-slope, 0.21)), vec3(-0.79 * cos(rake), -0.79 * sin(rake), 0.61));
	float glint = pow(max(0.0, light), 9.0) * (0.18 + 0.38 * gloss);
	vec3 color = pigment * (0.46 + 0.38 * light + 0.19 * pressure) + glint;
	return stock(color * 0.88, mix(vec3(1.0, 0.94, 0.8), color, 0.76));
}

vec2 wash_phase(vec2 q, float pulp) {
	return vec2(1.21 * signal_time + 3.8 * pulp + 1.71 * q.x - 1.27 * q.y, 0.81 * signal_time + 1.83 * q.y - 5.3 * pulp);
}

// Let water pull the two pigment fronts through a stationary fibre map.
// The more mobile blue leaves a dark rim, the granulating ochre lags behind.
vec3 watercolor(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	float t = signal_time;
	float rough = fractal_noise(p * 0.067);
	float fibres = value_noise(p * vec2(0.38, 0.68));
	vec2 bleed = vec2(rough - 0.5, fractal_noise(p * 0.053 + 8.2) - 0.5);
	float density = plate_at(uv + 15.0 * bleed / size, 3.6);
	float wash = plate_at(uv, 5.8);
	vec2 q = p * 0.0043 + 0.14 * bleed;
	float pulp = fractal_noise(q * 1.71);
	vec2 phase = wash_phase(q, pulp);
	float feed = phase.x;
	float bloom = sin(feed) + 0.42 * sin(1.67 * t + 4.3 * q.y + 2.7 * wash);
	vec2 current = 0.108 * vec2(cos(feed), sin(phase.y));
	float wet = fractal_noise(q + 0.51 * wash + pulp * 0.68 + current);
	float dry = fractal_noise(q * 1.48 + vec2(wet, rough * 0.14) - current.yx * 0.48 + 21.0);
	float cobalt = wet + 0.24 * density + 0.056 * (fibres - 0.5) + 0.085 * bloom;
	float ochre = dry + 0.14 * wash + 0.12 * (rough - 0.5) + 0.082 * sin(feed - 1.62 + dry * 1.78);
	float first = 0.14 * smoothstep(0.26, 0.43, cobalt) + 0.38 * smoothstep(0.433, 0.5, cobalt);
	first += 0.38 * smoothstep(0.56, 0.69, cobalt) + 0.37 * exp(-abs(cobalt - 0.458) * 75.0);
	float second = 0.73 * smoothstep(0.54, 0.67, ochre) + 0.36 * exp(-abs(ochre - 0.567) * 72.0);
	float settling = exp(-abs(cobalt - 0.525 - 0.035 * cos(feed)) * 47.0) * (1.0 - rough);
	float granule = (fibres - 0.5) * (0.1 + 0.12 * settling) + (rough - 0.5) * 0.23;
	vec3 sheet = stock(vec3(0.054, 0.101, 0.15), vec3(0.995, 0.941, 0.815)) + granule;
	vec3 blue = stock(vec3(0.087, 0.68, 0.58), vec3(0.027, 0.37, 0.39));
	vec3 rust = mix(vec3(0.87, 0.09, 0.14), vec3(1.0, 0.63, 0.42), smoothstep(0.51, 0.72, ochre));
	vec3 image = mix(sheet, blue + granule, clamp(first - 0.28 * settling, 0.0, 1.0));
	return mix(image, rust + granule, second) + stock(vec3(0.26), vec3(-0.31)) * abs(density - wash);
}

// Each pass draws in the local direction of a fixed hatch. A loaded
// tip pushes into the paper, lifts, and leaves a fainter stroke underneath.
float pencil_stroke(vec2 axis, vec2 stroke, float pressure, float tooth, float cycle) {
	vec2 grid = axis / stroke;
	grid.x += random_noise(vec2(floor(grid.y), 7.0));
	vec2 id = floor(grid);
	vec2 local = fract(grid) - 0.5;
	float weight = random_noise(id);
	float tilt = (random_noise(id + 19.0) - 0.5) * 0.48;
	float bend = (weight - 0.5) * (0.28 - 1.2 * local.x * local.x);
	float d = abs(local.y + local.x * tilt + bend + 0.13 * (tooth - 0.5));
	float taper = 1.0 - smoothstep(0.11 + 0.17 * weight, 0.5, abs(local.x));
	float phase = fract(cycle - 0.28 * id.x - 0.054 * id.y + 0.124 * weight + 0.21 * sin(id.y * 0.17));
	float tip = 1.32 * smoothstep(0.0, 0.32, phase) - 0.66 - local.x + 0.056 * (tooth - 0.5);
	float set_wax = 1.0 - smoothstep(0.47, 0.97, phase);
	float laid = smoothstep(-0.085, 0.073, tip) * set_wax;
	float drag = exp(-abs(tip) * 12.0) * set_wax;
	float radius = (0.11 + 0.23 * pressure + 0.089 * laid + 0.06 * drag) * taper;
	float wax = 1.0 - smoothstep(radius * 0.45, radius + 0.04, d);
	float deposit = (0.3 + 1.04 * laid + 0.43 * drag) * (0.55 + 0.45 * weight);
	return wax * taper * deposit * (0.43 + 0.77 * tooth);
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
	float beat = 0.076 * sin(1.39 * signal_time) + 0.057 * sin(2.07 * signal_time);
	float red = pencil_stroke(tracks, vec2(87.0, 8.3), pressure, tooth, 0.331 * signal_time + beat) * (0.12 + 0.86 * area);
	float blue = pencil_stroke(turn(axis - 32.0 * grain.yx, -1.14), vec2(74.0, 11.0), pressure, tooth, 0.288 * signal_time + 0.47 - beat) * (1.0 - 0.91 * area);
	float gold = pencil_stroke(turn(tracks, 0.14), vec2(52.0, 7.1), pressure, tooth, 0.376 * signal_time - 0.26) * (0.41 + 0.72 * grain.y);
	vec3 night = mix(vec3(0.041, 0.107, 0.22), vec3(0.28, 0.063, 0.067), area) + 0.16 * broad;
	night += red * vec3(0.87, 0.11, 0.082) + blue * vec3(0.02, 0.38, 0.81) + gold * vec3(0.76, 0.55, 0.17);
	vec3 day = mix(vec3(0.75, 0.92, 0.94), vec3(1.0, 0.83, 0.61), area) - 0.18 * broad;
	day -= red * vec3(0.096, 0.72, 0.6) + blue * vec3(0.94, 0.56, 0.18) + gold * vec3(0.028, 0.32, 0.73);
	return stock(night, day) + 0.17 * (pulp - 0.5);
}

// Rock the plate under raking light. The two walls of a groove catch
// the light in succession. Deeper cuts carry more ink and a wider gold lip.
vec2 engraving_pressure(vec2 axis, vec2 scroll) {
	float t = signal_time;
	float rake = 0.014 * axis.x + 0.008 * axis.y - 1.54 * t + 0.84 * scroll.x * scroll.y;
	float load = cos(rake) + 0.49 * sin(0.011 * axis.y + 1.21 * t - scroll.x);
	float stress = 0.56 * sin(rake + 0.85 * scroll.y) + 0.44 * sin(axis.y * 0.013 + 0.94 * t);
	return vec2(load, stress);
}

vec3 intaglio(vec2 uv, vec2 size) {
	vec2 axis = turn(uv * size, -0.36);
	float fine = plate_at(uv, 1.75);
	float broad = plate_at(uv, 4.5);
	float key = smoothstep(0.04, 0.36, abs(fine - broad));
	float warp = 15.0 * broad + 4.5 * fine;
	vec2 scroll = sin(axis * vec2(0.024, 0.032));
	vec2 pressure = engraving_pressure(axis, scroll);
	float load = pressure.x;
	float stress = pressure.y;
	float a = axis.y + 23.0 * scroll.x * scroll.y + warp + 3.65 * stress;
	float b = axis.x - 23.0 * scroll.y + 18.0 * scroll.x - warp - 2.72 * load;
	float first = engraved_line(a, 11.0, 0.84 + 0.72 * fine + 0.22 * load);
	float second = engraved_line(b, 11.7, 0.59 + 0.48 * broad - 0.18 * stress);
	float trim = engraved_line(a - 2.05 - 0.34 * load, 11.0, 0.66);
	float reverse = engraved_line(a + 1.74, 11.0, 0.49);
	float backing = engraved_line(b + 3.2, 46.8, 1.54);
	float flash = smoothstep(-0.2, 1.2, load + 0.52 * scroll.y * cos(0.024 * axis.x));
	float bevel = smoothstep(0.12, 1.23, -load + 0.27 * scroll.x);
	vec3 field = stock(vec3(0.095, 0.06, 0.115), vec3(1.0, 0.94, 0.76));
	vec3 ink = stock(vec3(0.91, 0.49, 0.17), vec3(0.29, 0.104, 0.047));
	float density = 0.054 + 0.25 * broad + 0.22 * key + 0.61 * first + 0.34 * second + 0.095 * backing;
	vec3 color = mix(field, ink, min(1.0, density));
	float lip = trim * (0.16 + 0.84 * flash) + reverse * (0.09 + 0.76 * bevel);
	color += stock(vec3(0.21, 0.096, 0.017), vec3(-0.069, -0.117, -0.215)) * flash * (0.48 + first);
	return mix(color, stock(vec3(1.0, 0.94, 0.62), vec3(0.84, 0.42, 0.04)), min(1.0, lip));
}

// Spatial transformations

vec2 crease_phase(vec2 id) {
	return vec2(1.23, 0.91) * signal_time + vec2(-dot(id, vec2(0.83, 0.49)), dot(id, vec2(-0.34, 1.37)));
}

// The sheet moves at its shared vertices. Keep each projection within
// a quarter cell so that even the steepest fold cannot invert a triangle.
vec3 crease_vertex(vec2 id) {
	vec2 jitter = vec2(random_noise(id + 7.0), random_noise(id - 23.0)) - 0.5;
	vec2 waves = crease_phase(id);
	float phase = waves.x;
	float buckle = waves.y;
	float hinge = 2.0 * mod(id.x + id.y, 2.0) - 1.0;
	vec2 shift = vec2(cos(phase + jitter.y), sin(buckle - jitter.x));
	float height = 0.55 * (random_noise(id) - 0.5) + 0.32 * sin(phase) + 0.21 * cos(buckle);
	height += 0.24 * hinge * sin(phase * 0.67 - buckle * 0.28 + 2.1 * jitter.x);
	return vec3(id + 0.36 * jitter + 0.065 * shift, height);
}

float cross_2d(vec2 a, vec2 b) {
	return a.x * b.y - a.y * b.x;
}

vec3 folded_sheet(vec2 p, vec2 size) {
	vec2 grid = vec2(p.x + p.y * 0.28, p.y) / vec2(85.0, 64.0);
	vec2 nearest = floor(grid + 0.5);
	vec2 centre = grid;
	float edge = -2.0;
	vec2 slope = vec2(0.0);
	vec3 bary = vec3(0.0);
	for (int j = -1; j <= 0; j++) {
		for (int i = -1; i <= 0; i++) {
			vec2 base = nearest + vec2(float(i), float(j));
			// Jitter and bend move a vertex at most 0.245 grid units.
			vec2 bound = abs(grid - base - 0.5);
			if (max(bound.x, bound.y) > 0.746) continue;
			vec3 va = crease_vertex(base);
			vec3 vb = crease_vertex(base + 1.0);
			vec2 a = va.xy;
			vec2 b = vb.xy;
			vec3 vc = crease_vertex(base + (cross_2d(b - a, grid - a) > 0.0 ? vec2(0.0, 1.0) : vec2(1.0, 0.0)));
			vec2 c = vc.xy;
			float inv = 1.0 / cross_2d(b - a, c - a);
			float u = cross_2d(grid - a, c - a) * inv;
			float v = cross_2d(b - a, grid - a) * inv;
			float dist = min(min(u, v), 1.0 - u - v);
			if (dist > edge) {
				edge = dist;
				bary = vec3(u, v, 1.0 - u - v);
				centre = (a + b + c) / 3.0;
				float hb = vb.z - va.z;
				float hc = vc.z - va.z;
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
	float occlusion = exp(-abs(bary.y) * (12.0 + 6.0 * fold)) * (1.13 - 0.71 * fold);
	vec3 shadow = stock(vec3(0.12, 0.043, 0.13), vec3(0.39, 0.107, 0.13));
	vec3 middle = stock(vec3(0.58, 0.148, 0.13), vec3(0.98, 0.57, 0.39));
	vec3 highlight = stock(vec3(1.0, 0.82, 0.52), vec3(1.0, 0.98, 0.81));
	vec3 paper_face = mix(shadow, middle, smoothstep(0.01, 0.67, light));
	paper_face = mix(paper_face, highlight, smoothstep(0.6, 1.0, light));
	return paper_face * (1.0 - 0.23 * occlusion) + (0.21 * light - 0.038) * seam;
}

// A fixed rotated footprint softens the silhouettes of moving folds.
vec3 origami(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	vec2 half_step = vec2(0.375, 0.125) / pattern_scale;
	vec2 across = vec2(-half_step.y, half_step.x);
	return 0.25 * (folded_sheet(p + half_step, size) + folded_sheet(p - half_step, size)
		+ folded_sheet(p + across, size) + folded_sheet(p - across, size));
}

// Isometric height field. The view direction is (1, 1, 1) in grid space.
const float RELIEF_PITCH = 33.0;
const float RELIEF_BIAS = 0.0001;

float relief_height(vec2 cell, vec2 size) {
	vec2 centre = cell + 0.5;
	vec2 p = vec2(0.8660254 * (centre.x - centre.y), 0.5 * (centre.x + centre.y)) * RELIEF_PITCH;
	float value = plate_at(p / size, 4.6);
	float seed = random_noise(cell);
	float grain = value_noise(cell * 0.16);
	float phase = 1.21 * signal_time - 0.52 * cell.x + 0.31 * cell.y + 1.42 * grain;
	float strike = sin(phase + 0.67 * seed);
	float crest = smoothstep(-0.83, 0.83, strike);
	float sway = cos(0.92 * signal_time + 0.68 * cell.y + 0.26 * cell.x + 1.7 * seed);
	float height = 0.14 + 0.59 * grain + 0.61 * seed + 0.82 * value + 0.74 * crest + 0.26 * sway;
	return clamp(height, 0.11, 2.93);
}

struct ReliefHit {
	vec2 cell;
	int face;
	float height;
	float margin;
	vec2 walls;
};

vec2 relief_origin(vec2 pixel) {
	vec2 p = pixel / RELIEF_PITCH;
	return p.y + vec2(p.x, -p.x) * 0.57735027;
}

// Track the clearance to the nearest grid corner and to every ledge
// along the ray, including those the ray passes just above.
ReliefHit intersect_relief(vec2 ray, vec2 size) {
	float margin = abs(fract(ray.x - ray.y + 0.5) - 0.5);
	float depth = 3.01;
	int face = 0;
	vec2 cell = vec2(0.0);
	float height = 0.0;
	for (int i = 0; i < 8; i++) {
		vec2 position = ray + depth;
		cell = floor(position);
		vec2 d = fract(position);
		float exit_z = depth - min(d.x, d.y);
		height = relief_height(cell, size);
		margin = min(margin, abs(height - exit_z));
		if (height > exit_z) {
			margin = min(margin, abs(height - depth));
			if (height <= depth) face = 0;
			break;
		}
		face = d.x < d.y ? 1 : 2;
		depth = exit_z - RELIEF_BIAS;
	}
	vec2 walls = vec2(0.0);
	if (face == 0) {
		walls.x = relief_height(cell - vec2(1.0, 0.0), size) - height;
		walls.y = relief_height(cell - vec2(0.0, 1.0), size) - height;
	}
	return ReliefHit(cell, face, height, margin, walls);
}

vec3 ceramic_sample(ReliefHit hit, vec2 ray) {
	int face = hit.face;
	vec2 cell = hit.cell;
	float depth = hit.height;
	vec2 coord = fract(ray + depth);
	if (face != 0) {
		vec2 plane = (cell + 1.0) - ray;
		depth = (face == 1 ? plane.x : plane.y) - RELIEF_BIAS;
		vec2 d = ray + depth - cell;
		coord = vec2(face == 1 ? d.y : d.x, hit.height - depth);
	}
	float distance = min(min(coord.x, 1.0 - coord.x), face == 0 ? min(coord.y, 1.0 - coord.y) : coord.y);
	float lip = exp(-abs(distance) * 71.0);
	float occlusion = face == 0 ? 0.16 * exp(-distance * 6.0) : 0.24 * clamp(coord.y, 0.0, 1.0);
	if (face == 0) {
		float shadow = max(hit.walls.x - 1.25 * coord.x, hit.walls.y - 1.25 * coord.y);
		occlusion += 0.28 * smoothstep(-0.09, 0.39, shadow);
	}
	float diffuse = face == 0 ? 0.86 : (face == 1 ? 0.24 : 0.51);
	float glow = clamp(0.24 * depth + 0.29 * random_noise(cell + 9.0), 0.0, 1.0);
	vec3 ceramic = mix(vec3(0.1, 0.24, 0.59), vec3(0.51, 0.92, 1.0), glow);
	if (random_noise(cell - 11.0) > 0.92) ceramic = vec3(1.0, 0.51, 0.18);
	vec3 tower = ceramic * (diffuse - occlusion + 0.14 * glow) + 0.3 * lip;
	return stock(tower, mix(vec3(0.97, 0.94, 0.87), tower, 0.67));
}

vec3 isometric(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	vec3 ceramic = vec3(0.0);
	ReliefHit hit = intersect_relief(relief_origin(p), size);
	// The eight offsets project at most 0.566 pixels along either axis.
	// Reuse one intersection only where all rays reach the same face.
	// Shade the bevel and contact shadows at each subpixel in either case.
	bool common_face = hit.margin > 0.60 / (RELIEF_PITCH * pattern_scale) + 3.0 * RELIEF_BIAS;
	for (int i = 0; i < 4; i++) {
		vec2 offset = surface_sample(i) / pattern_scale;
		vec2 a = relief_origin(p + offset);
		vec2 b = relief_origin(p - offset);
		if (common_face) {
			ceramic += ceramic_sample(hit, a) + ceramic_sample(hit, b);
		} else {
			ceramic += ceramic_sample(intersect_relief(a, size), a) + ceramic_sample(intersect_relief(b, size), b);
		}
	}
	return ceramic * 0.125;
}

float mirror_focus(float radius, out float hinge) {
	float t = 0.85 * signal_time;
	hinge = sin(1.06 * t - 5.1 * radius + 0.61 * cos(0.69 * t));
	return 0.222 * sin(0.96 * t - 6.8 * radius) + 0.095 * cos(1.38 * t + 3.4 * radius);
}

// Articulate the mirrors inside each sector. The hinge angle and
// radial spacing change independently while the twelve axes stay fixed.
vec3 mirror_cut(vec2 uv, vec2 size) {
	vec2 p = (uv - 0.5) * size;
	float t = 0.85 * signal_time;
	float radius = length(p) / min(size.x, size.y);
	float angle = azimuth(p) * 1.9098593;
	float axis = abs(fract(angle + 0.5) - 0.5) * 2.0;
	float hinge;
	float focus = mirror_focus(radius, hinge);
	float sector = axis * (0.26179939 + 0.077 * hinge);
	float ring = 4.6 * radius + focus * smoothstep(0.0, 0.17, radius);
	vec2 q = ring * vec2(cos(sector), sin(sector));
	vec2 diamond = vec2(q.x + 1.74 * q.y, q.x - 1.74 * q.y);
	vec2 local = abs(fract(diamond) - 0.5) * 2.0;
	float bevel = min(local.x, local.y);
	float facet = abs(local.x - local.y);
	vec2 at = vec2(0.026, 0.044) + local * vec2(0.364, 0.88);
	at.x += 0.058 * hinge * local.y;
	// Fold a legible reflection of the live screen into each sector. Sample
	// the actual pixel footprint so moving rules survive minification.
	vec2 footprint = fwidth(at) * size;
	float lod = clamp(log2(max(1.0, length(footprint))), 0.0, 4.9);
	float print_value = plate_at(at, lod);
	float reflection = plate_at(vec2(0.97, 0.95) - at.yx * 0.86, 3.75);
	float feather = 9.2 / (pattern_scale * min(size.x, size.y));
	float lip = 0.029 + 0.38 * feather;
	float seam = 0.017 + 0.58 * feather;
	float glint = 0.029 * exp(-bevel / lip) / lip + 0.011 * exp(-facet / seam) / seam;
	float tilt = 3.14159 * dot(diamond - 0.5, vec2(1.0, 0.5)) + 1.34 * t;
	float tilts = 0.5 + 0.5 * cos(tilt + 1.37 * hinge);
	float cut = 0.38 + 0.4 * smoothstep(-feather, feather, local.x - local.y);
	float level = 0.136 + cut * (0.66 * tilts + 0.54 * facet) + 0.89 * print_value + 0.24 * reflection;
	vec3 jewel = mix(vec3(0.059, 0.44, 0.72), vec3(0.69, 0.15, 0.67), local.x);
	jewel = mix(jewel, vec3(0.99, 0.72, 0.31), smoothstep(0.72, 0.93, local.y));
	glint *= 0.68 + 0.76 * tilts;
	vec3 color = pow(max(0.0, level), 1.44) * jewel + vec3(0.36, 0.41, 0.48) * glint;
	return stock(vec3(0.032, 0.04, 0.13) + color, mix(vec3(0.98, 0.92, 1.0), color, 0.57) + 0.22 * glint);
}

vec2 spiral_phase(float r, float angle) {
	return vec2(2.45 * r + 0.91 * signal_time, 2.0 * angle - 0.63 * signal_time + 0.82 * r);
}

// One turn advances by an integer number of arms. Wrapping only that
// periodic coordinate keeps both sides of the atan seam identical.
vec3 logarithmic_spiral(vec2 uv, vec2 size) {
	vec2 p = (uv - 0.5) * size;
	float radius = max(1.0, length(p));
	float r = log(radius / min(size.x, size.y));
	float angle = azimuth(p);
	vec2 phase = spiral_phase(r, angle);
	float wind = phase.x;
	float torsion = phase.y;
	float lane = 2.88 * r - 0.63661977 * angle + 0.086 * signal_time;
	lane += 0.096 * sin(wind) + 0.061 * sin(torsion);
	float t = fract(lane);
	float face = sqrt(max(0.0, 1.0 - (2.0 * t - 1.0) * (2.0 * t - 1.0)));
	float bearing = angle + r * 0.63 + 0.38 * cos(1.15 * signal_time + 0.81 * r);
	vec2 polar = vec2(cos(bearing), sin(bearing));
	vec2 at = 0.5 + polar * (0.12 + 0.36 * t);
	float map = plate_at(at, 3.6);
	// Analytic footprint avoids an artificial derivative at the atan seam.
	vec2 gradient = vec2(2.88 + 0.2352 * cos(wind), -0.63661977) + vec2(0.05002, 0.122) * cos(torsion);
	float width = length(gradient) / radius;
	float groove = abs(fract(lane * 10.0 + 0.5) - 0.5) / (10.0 * width);
	float feather = 0.55 / pattern_scale;
	float etch = 1.0 - smoothstep(0.46 - feather, 0.46 + feather, groove);
	etch = mix(etch, 0.2, smoothstep(0.022, 0.058, width / pattern_scale));
	float core = max(0.0086, 0.65 * width / pattern_scale);
	float edge = exp(-abs(t - 0.061) / core) + 0.38 * exp(-abs(t - 0.099) * 1.52 / core);
	edge *= 0.0086 / core;
	float shine = exp(-abs(t - 0.33 - 0.21 * polar.y - 0.067 * map - 0.072 * cos(wind)) * 13.0);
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
	float t = signal_time;
	float lift = 2.66 * field.x + 1.69 * field.y + 3.1 * drift.x - 0.93 * t;
	float fault_line = 2.2 * field.y - 3.65 * field.x + 4.2 * drift.y + 0.78 * t;
	vec2 strain = 0.065 * vec2(cos(lift), sin(fault_line));
	float contour = fractal_noise(field + 0.79 * drift + strain);
	float h = 13.6 * contour + 3.7 * broad + 1.1 * detail;
	h += 0.84 * sin(lift + 2.0 * contour) + 0.49 * cos(fault_line + 0.71 * h);
	vec2 slope = vec2(dFdx(h), dFdy(h)) * pattern_scale;
	float span = max(0.031, length(slope));
	float aspect = dot(slope / span, vec2(0.66, 0.75));
	// Fade between the two adjacent sheets across a pixel. This keeps a
	// moving paper edge and its cast shadow continuous at integer heights.
	float u = fract(h + 0.5) - 0.5;
	float feather = min(0.45, span * 0.67 / pattern_scale + 0.024);
	float above = smoothstep(-feather, feather, u);
	float level = (floor(h + 0.5) - 1.0 + above) / 13.0;
	float width = 0.76 * span + 0.019;
	float coast = exp(-u * u / (width * width)) * 0.76 * span / width;
	float upper = mix(exp(-(u + 1.0) / (1.67 * span)), exp(-max(u, 0.0) / (1.67 * span)), above);
	float lower = mix(exp(min(u, 0.0) / (4.1 * span)), exp((u - 1.0) / (4.1 * span)), above);
	float lip = upper * max(0.0, aspect);
	float shade = lower * max(0.0, -aspect);

	float index_line = 1.0 - smoothstep(0.02, 0.11, abs(fract(h / 3.0 + 0.5) - 0.5));
	vec3 ocean = mix(vec3(0.017, 0.065, 0.19), vec3(0.039, 0.51, 0.51), smoothstep(0.19, 0.58, level));
	vec3 land = mix(ocean, vec3(0.95, 0.86, 0.51), smoothstep(0.565, 0.82, level));
	vec3 base = stock(land * 0.79, mix(vec3(1.0, 0.944, 0.82), land, 0.73));
	vec3 ink = stock(vec3(0.98, 0.85, 0.44), vec3(0.36, 0.18, 0.048));
	vec3 sheet = mix(base, ink, coast * (0.19 + 0.67 * index_line));
	return sheet * (1.0 - 0.59 * shade) + 0.38 * lip;
}
