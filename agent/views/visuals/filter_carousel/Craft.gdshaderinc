// Knit stitches are two curved legs with overlapping heads and feet.
// Work in yarn radii so that the twist and the soft seam stay attached
// to the loop under both the tension of the cable and the larger fold.
float yarn_loop(vec2 at) {
	vec2 cell = floor(at + 0.5);
	vec2 q = at - cell;
	float turn_back = smoothstep(-0.035, 0.035, q.x) * 2.0 - 1.0;
	float wool = 0.0;
	for (int i = -1; i <= 1; i++) {
		float row = float(i);
		vec2 stitch = cell + vec2(0.0, row);
		float seed = random_noise(stitch);
		float y = q.y - row;
		float x = abs(q.x + 0.028 * (seed - 0.5)) - (0.244 - 0.025 * seed);
		vec2 local = vec2(x + 0.285 * y, y - 0.45 * x);
		local.x -= 0.22 * local.y * local.y;
		float side = local.x * 3.91;
		float tip = max(abs(local.y) - 0.316, 0.0) * 2.63;
		float depth = max(0.0, 1.0 - side * side - tip * tip);
		float h = sqrt(depth);
		float ply = (local.y * 3.05 - 0.73 * asin(clamp(side, -1.0, 1.0))) * 6.28318 + seed;
		float fibres = value_noise(vec2(local.x * 32.0 + local.y * 16.0, local.y * 5.0) + stitch * 17.0);
		float pile = 0.85 + 0.096 * cos(ply) + 0.32 * (fibres - 0.45) + 0.18 * seed;
		float shade = (0.32 + 0.65 * h - 0.21 * side * turn_back - 0.26 * local.y) * smoothstep(0.0, 0.68, h);
		wool = max(wool, shade * pile);
	}
	wool = mix(wool, 0.17 + 0.14 * cos(6.283185 * (q.y + 0.37)), smoothstep(0.424, 0.5, abs(q.x)));
	return 0.195 + 0.84 * wool;
}

vec2 knit_strain(vec2 p) {
	return vec2(sin(0.016 * p.x + 0.022 * p.y - 0.82 * signal_time), cos(0.028 * p.x - 0.0067 * p.y + 1.07 * signal_time));
}

vec3 cable_knit(vec2 uv, vec2 size) {
	float t = signal_time;
	vec2 p = uv * size;
	float ink = plate_at(uv, 4.33);
	vec2 strain = knit_strain(p);
	float flex = strain.x;
	float stretch = strain.y;
	vec2 fold = vec2(5.1 * flex + 2.4 * stretch, 4.7 * stretch + 2.8 * flex);
	vec2 q = turn(p + fold, -0.214) / vec2(22.0, 17.25);
	float wave = cos(0.64 * q.x - 0.22 * q.y + 0.87 * t);
	float column = floor(q.x / 10.0 + 0.5);
	float x = q.x - column * 10.0;
	float phase = q.y * 0.364 + PI * column + 0.153 * flex + 0.115 * wave;
	float twist = (1.71 + 0.11 * stretch) * sin(phase);
	float reach = 0.622 * cos(phase);
	float welt = smoothstep(2.78, 3.73, abs(x));
	float flute = 0.5 + 0.5 * cos(PI * x);
	float light = yarn_loop(vec2(q.x, -q.y)) * mix(0.35, 0.55 + 0.38 * flute, welt);
	// Draw the upper strand last. Reverse their order where the
	// strands have separated, so no crossing can pop into view.
	float over = reach < 0.0 ? -1.0 : 1.0;
	for (int i = 0; i < 2; i++) {
		float strand = i == 0 ? -over : over;
		float slope = reach * strand;
		float across = (x - strand * twist) * inversesqrt(1.0 + slope * slope);
		if (abs(across) >= 2.2) continue;
		float along = q.y * 1.08 + (x - strand * twist) * slope / (1.0 + slope * slope);
		float layer = 0.5 + 0.5 * strand * cos(phase);
		float cable = yarn_loop(vec2(across, along));
		float weight = 1.0 - smoothstep(1.24, 1.58, abs(across));
		float bevel = sqrt(max(0.0, 1.0 - 0.4 * across * across));
		float cast_shadow = (1.0 - smoothstep(1.32, 2.15, abs(across))) * smoothstep(0.0, 0.26, abs(reach));
		light *= 1.0 - cast_shadow * 0.65;
		light = mix(light, cable * (0.54 + 0.43 * bevel + 0.21 * layer - 0.12 * across), weight);
	}
	float nap = value_noise(p / 1.47);
	float shading = 0.89 + 0.19 * wave + 0.092 * flex + 0.102 * stretch + 0.13 * ink * wave + 0.24 * (nap - 0.5);
	vec3 cable_dye = stock(vec3(0.98, 0.75, 0.49), vec3(1.0, 0.97, 0.89));
	vec3 rib_dye = stock(vec3(0.15, 0.62, 0.73), vec3(0.82, 0.49, 0.47));
	vec3 dye = mix(cable_dye, rib_dye, smoothstep(3.35, 3.59, abs(x)));
	vec3 shadow = stock(vec3(0.092, 0.068, 0.072), vec3(0.32, 0.23, 0.21));
	vec3 wool = mix(shadow, dye, light * shading);
	return wool + stock(vec3(0.43, 0.32, 0.18), vec3(-0.41, -0.32, -0.27)) * ink;
}

// Reconstruct the original bands of pigment by undoing successive comb strokes.
// Alternate transverse and lengthwise shears pull thin trails through
// the previous stroke without swapping the order of the colours.
float dye_band(float z, float centre, float width, float blur) {
	float d = abs(fract(z - centre + 0.5) - 0.5);
	float coverage = smoothstep(-blur, blur, width - d);
	return mix(coverage, 2.0 * width, smoothstep(0.14, 0.47, blur));
}

float marble_rake(vec2 q) {
	return sin(0.73 * signal_time - q.y * 0.81 + q.x * 0.64);
}

vec3 combed_marble(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	float t = signal_time;
	float soak = plate_at(uv, 4.45);
	float tooth = value_noise(p / 3.2);
	float pool = fractal_noise(p / 162.0);
	vec2 q = turn(p, 0.147) / vec2(152.0, 217.0);
	q += (pool - 0.5) * 0.175 + (tooth - 0.5) * 0.0024;
	float rake = marble_rake(q);
	q.x += 0.065 * sin(2.8 * q.y + 0.19 * t) + 0.031 * rake;
	q.y += 0.047 * sin(2.97 * q.x - 0.23 * t + 0.17 * rake);
	// Vorticity dies out at each boundary. Offset alternate rows so that
	// the curls nest in the hollows left by the previous pass.
	vec2 pool_id = floor(q);
	vec2 swirl = vec2(0.5 * mod(pool_id.y, 2.0), 0.0);
	vec2 centre = floor(q - swirl) + 0.5 + swirl;
	vec2 arm = q - centre;
	float wind = 1.0 - smoothstep(0.0, 0.248, dot(arm, arm));
	q = centre + turn(arm, wind * (1.3 + 0.53 * rake));
	q.x += (0.062 + 0.035 * rake) * cos(6.283185 * q.y);
	float tooth_path = cos(6.283185 * q.x);
	q.y += (0.391 + 0.074 * sin(0.42 * t + q.x)) * tooth_path / (1.43 - 0.54 * tooth_path);
	q.x += 0.075 * sin(4.2 * q.y - 0.25 * t + 0.42 * soak);
	vec2 river = q + 0.029 * sin(q.yx * 5.9 + 0.43 * t);
	float sheet = river.y * 2.05 + 0.17 * river.x + 0.134 * cos(3.14 * river.x + 0.43 * t);
	float z = sheet + 0.117 * pool + 0.17 * soak;
	float blur = 0.008 + 0.81 * fwidth(z) * pattern_scale;
	float blue = dye_band(z, 0.27, 0.192, blur);
	float red = dye_band(z, 0.61, 0.077, blur);
	float gold = dye_band(z, 0.805, 0.037, blur) + dye_band(z, 0.137, 0.016, blur);
	float cream = dye_band(z, 0.441, 0.032, blur) + dye_band(z, 0.913, 0.018, blur);
	float stria = dye_band(z, 0.572, 0.016, blur) + dye_band(z, 0.237, 0.021, blur);
	vec3 ink = stock(vec3(0.008, 0.038, 0.112), vec3(0.925, 0.874, 0.72));
	vec3 teal = mix(vec3(0.013, 0.28, 0.35), vec3(0.04, 0.89, 0.67), smoothstep(0.12, 0.82, pool + 0.23 * rake));
	vec3 accent = mix(vec3(0.036, 0.17, 0.52), vec3(0.965, 0.21, 0.097), smoothstep(0.19, 0.68, pool - 0.24 * rake));
	vec3 pigment = mix(ink, teal, blue);
	pigment = mix(pigment, accent, red);
	pigment = mix(pigment, stock(vec3(1.0, 0.945, 0.79), vec3(0.032, 0.089, 0.18)), cream);
	pigment = mix(pigment, vec3(0.98, 0.64, 0.19), gold);
	pigment *= 0.82 + 0.10 * tooth + 0.24 * pool - 0.46 * stria;
	return pigment + stock(vec3(0.29, 0.39, 0.36), vec3(-0.32, -0.39, -0.37)) * soak;
}

// A continuous offset screen. At half tone the spots meet at the
// corners and become an inverse lattice of paper holes. Ink gain, plate
// registration and the pressure under the nip vary independently.
float screen_ink(vec2 q, float angle, float weight, float pitch) {
	vec2 grid = turn(q, angle) * (6.283185 / pitch);
	vec2 phase = cos(grid);
	float stamp = 0.5 - 0.25 * (phase.x + phase.y);
	float feather = (0.98 + 2.11 * length(sin(grid))) / pitch;
	return 1.0 - smoothstep(weight - feather, weight + feather, stamp);
}

vec3 offset_rosette(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	float t = signal_time;
	vec2 v = turn(p, -0.41) / 104.0;
	float impression = plate_at(uv, 3.75);
	float key = plate_at(uv, 1.46);
	float bend = sin(v.y * 0.62 - v.x * 0.57 + 0.53 * t);
	float roller = cos(0.57 * t - v.x * 1.27 + v.y * 0.45);
	float a = sin(1.24 * v.y + 1.71 * sin(0.81 * v.x + 0.264 * t) + 0.123 * t);
	float b = sin(1.43 * v.x + 1.87 * cos(0.62 * v.y - 0.281 * t) - 0.23 * t);
	float c = sin(1.46 * v.y - 0.87 * v.x + 0.94 * bend + 0.347 * t);
	float edge = 1.0 - smoothstep(0.005, 0.089, abs(a + 0.049 * roller));
	float black = (light_stock() ? 0.021 : 0.145) + 0.61 * smoothstep(0.13, 1.56, a - b) + 0.13 * roller + 0.39 * key;
	float cyan = 0.11 + 0.78 * smoothstep(-0.53, 0.42, a) + 0.125 * bend - 0.19 * impression;
	float magenta = 0.104 + 0.79 * smoothstep(-0.21, 0.56, b) - 0.117 * roller;
	float yellow = 0.073 + 0.89 * smoothstep(-0.28, 0.38, c - a * 0.79) - 0.094 * bend;
	float grain = value_noise(p / 1.9) - 0.5;
	vec2 roll = vec2(roller, bend);
	float C = screen_ink(p + 2.2 * roll, 0.2618, cyan + grain * 0.082, 13.3);
	float M = screen_ink(p - 2.2 * roll.yx, 1.309, magenta + grain * 0.079, 13.3);
	float Y = screen_ink(p + 1.6 * roll.yx, 0.0, yellow + grain * 0.059, 13.7);
	float K = screen_ink(p, 0.785398, black + grain * 0.068, 13.3);
	vec3 sheet = vec3(1.0, 0.947, 0.799) + grain * 0.086;
	sheet *= mix(vec3(1.0), vec3(0.015, 0.786, 1.1), C);
	sheet *= mix(vec3(1.0), vec3(1.0, 0.063, 0.48), M);
	sheet *= mix(vec3(1.0), vec3(0.99, 0.935, 0.061), Y);
	vec3 carbon = vec3(0.035, 0.038, 0.113) + 0.045 * grain;
	vec3 print_color = mix(sheet, carbon, max(edge, K));
	print_color = mix(print_color, carbon, light_stock() ? 0.0 : 0.16 * clamp(cyan, 0.0, 1.0));
	return print_color + stock(vec3(0.35, 0.42, 0.51), vec3(-0.36, -0.39, -0.42)) * impression;
}

// Route paired copper buses through opposing corners. The lanes are
// symmetric about each port, so either reflection can meet the next tile.
// The light travels in the etched tracks and in their plated through-holes.
vec3 circuit_traces(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	float t = signal_time;
	float load = plate_at(uv, 4.2);
	const float pitch = 148.0;
	vec2 q = p / pitch;
	vec2 cell = floor(q);
	vec2 f = fract(q);
	float seed = random_noise(cell + 47.0);
	if (seed < 0.5) f.x = 1.0 - f.x;
	float half_bus = step(1.0, f.x + f.y);
	vec2 v = mix(f, 1.0 - f, half_bus);
	float bend = dot(v, vec2(0.70710678));
	bool junction = seed > 0.73;
	vec2 port = seed > 0.865 ? f : f.yx;
	float run = min(port.x, 1.0 - port.x);
	float radius = max(max(v.x, v.y), bend);
	if (junction) {
		radius = run < 0.22 ? port.y : port.x;
	}
	float track = floor((radius - 0.5) * 14.0) + 3.0;
	float strand = min(track, 5.0 - track);
	float lane = 0.5 + (track - 2.5) / 14.0;
	float edge = abs(radius - lane) * pitch;
	float band = step(0.0, track) * step(track, 5.0);
	float id = 0.25 + 0.43 * strand;
	float address = random_noise(cell * 23.0 + vec2(track, half_bus));
	float power = 0.52 * sin(1.57 * t - dot(p, vec2(0.017, -0.014)) + 5.5 * id)
		+ 0.48 * sin(1.13 * t + 0.034 * p.y - 0.007 * p.x - 4.5 * id);
	float voltage = smoothstep(-0.68, 0.77, power + 0.36 * load);
	float bus = 1.0 - smoothstep(0.73, 1.79, edge - 0.85 * voltage);
	float lip = exp(-abs(edge - 2.37) * 1.66);
	float haze = exp(-0.37 * edge);
	// Vias are staggered along the mitred segment. The hole stays dark
	// as current rises and the copper annulus picks up a warm reflection.
	float along = junction ? port.y - 0.5 : (v.x - v.y) * 0.70710678;
	float pad = length(vec2(radius - lane, along - (address - 0.5) * 0.185)) * pitch;
	float mask = step(0.43, address) * (1.0 - step(0.81, address));
	float ring = (1.0 - smoothstep(3.2, 4.25, pad)) * mask;
	float drill = (1.0 - smoothstep(1.0, 1.75, pad)) * mask;
	float field = smoothstep(0.018, 0.12, abs(radius - 0.5));
	float ground = 0.53 + 0.47 * sin(dot(p, vec2(0.016, 0.012)) - 0.87 * t + 2.6 * load);
	vec3 resin = stock(vec3(0.007, 0.034, 0.049), vec3(0.86, 0.924, 0.77));
	vec3 solder = stock(vec3(0.011, 0.19, 0.14), vec3(-0.49, -0.34, -0.25));
	vec3 foil = stock(vec3(0.99, 0.57, 0.149), vec3(0.53, 0.21, 0.027));
	vec3 pulse = stock(vec3(0.08, 0.98, 0.73), vec3(0.008, 0.27, 0.23));
	vec3 metal = mix(foil, pulse, step(0.72, id));
	vec3 board = resin + solder * (0.11 + 0.83 * ground + 0.12 * mesh(p, 5.5, 0.34));
	board += solder * (0.42 + 0.31 * ground) * (1.0 - field);
	// Inside each junction the same copper layer continues through short
	// pin rows or a matrix of pads, all fixed to the substrate.
	vec2 hub = floor(q + 0.5);
	float kind = random_noise(hub + 22.0);
	vec2 d = abs(q - hub) * (pitch * (0.99 + 0.42 * kind));
	float bias = 0.5 + 0.5 * sin(1.55 * t - dot(hub, vec2(1.4, 2.5)) + kind);
	float square = max(d.x, d.y);
	vec2 socket = vec2(square, min(d.x, d.y));
	float border = 1.0 - smoothstep(0.32, 1.48, abs(square - 20.0));
	float pad_grid = length((fract((d + 4.0) / 8.0) - 0.5) * 8.0);
	float via = 1.0 - smoothstep(1.2, 2.32, abs(pad_grid - 2.0));
	float pins = ruling(socket.y, 5.6, 1.14) * smoothstep(18.0, 19.0, square) * (1.0 - smoothstep(32.0, 39.0, square));
	float nest = smoothstep(2.5, 3.7, square) * ruling(square, 5.7, 0.83);
	float motif = kind < 0.4 ? via : nest;
	float pad_field = mix(motif, pins, smoothstep(17.0, 20.0, square));
	if (kind > 0.81) {
		float disk = length(d);
		border = 1.0 - smoothstep(1.0, 2.0, abs(disk - 14.0));
		pad_field = via * (1.0 - smoothstep(16.0, 39.0, square));
	}
	float energy = bias * bias;
	board += solder * (0.51 * bias + 0.104 * pins) * (1.0 - smoothstep(25.0, 41.0, square));
	board = mix(board, mix(pulse, foil, step(0.52, kind)) * (0.43 + 0.68 * energy), 0.78 * pad_field);
	board = mix(board, foil, border * (0.28 + 0.47 * bias));
	// Interrupted lanes stop at a pair of vias without changing the port.
	float notch = step(0.81, address) * (1.0 - smoothstep(0.063, 0.078, abs(along)));
	float cap = length(vec2(radius - lane, abs(along) - 0.084)) * pitch;
	ring = max(ring * (1.0 - notch), (1.0 - smoothstep(2.89, 3.98, cap)) * step(0.81, address));
	drill = max(drill * (1.0 - notch), (1.0 - smoothstep(0.94, 1.62, cap)) * step(0.81, address));
	if (junction && run < 0.22) {
		float socket_end = (0.093 + 0.063 * id);
		float stop = length(vec2(radius - lane, run - socket_end)) * pitch;
		notch = smoothstep(socket_end, socket_end + 0.01, run);
		ring = 1.0 - smoothstep(3.31, 4.23, stop);
		drill = 1.0 - smoothstep(1.27, 1.91, stop);
	}
	vec3 trace = metal * (0.28 + 0.84 * voltage) + lip * vec3(0.25, 0.21, 0.16);
	vec3 rail = mix(board, trace, (0.27 * lip + 0.8 * bus) * (1.0 - notch));
	rail = mix(rail, foil * (0.69 + 0.59 * voltage), ring);
	rail += stock(metal, -metal) * (0.36 * haze + 0.14 * ring) * voltage * (1.0 - notch);
	rail = mix(rail, vec3(0.014, 0.025, 0.044), drill);
	return mix(board, rail, band) + stock(vec3(0.24, 0.39, 0.34), vec3(-0.26, -0.37, -0.41)) * load;
}

// Staggered semicircles tile the metal sheet exactly. If the newest
// arc does not cover a point, the arc directly beneath it always does.
// The copper wires stay on that boundary as the enamel changes depth.
vec3 enamel_sample(vec2 p, float t) {
	const float pitch = 96.0;
	vec2 q = p / pitch;
	float row = floor(q.y) + 1.0;
	float col = floor(0.5 * (q.x - row + 1.0)) * 2.0 + row;
	vec2 local = q - vec2(col, row);
	if (dot(local, local) > 1.0) {
		col += sign(local.x);
		row -= 1.0;
		local = q - vec2(col, row);
	}
	float seed = random_noise(vec2(col, row));
	float dist = length(local);
	vec2 spoke = vec2(1.0 - local.y, local.x);
	float theta = azimuth(spoke);
	float r = length(spoke);
	float v = 0.5 * r / max(0.65, cos(theta));
	float wave = 0.92 * t + row * 0.88 - 0.55 * col + 0.94 * seed;
	float tide = sin(wave - 1.86 * v + 2.8 * theta);
	float tilt = 1.67 * theta + 0.49 * cos(0.76 * t - row) + 0.38 * tide;
	float angle = theta * (28.0 / PI);
	float lobe = fract(angle + 0.5) - 0.5;
	float radius = abs(lobe) * (PI / 28.0) * r * pitch;
	float rib = 0.5 + 0.5 * cos(lobe * 6.283185);
	float lustre = 0.5 + 0.5 * cos(tilt * 3.71 + 1.17 * sin(lobe * 6.283185) + 1.8 * v + 0.69 * wave);
	float eye = tilt * 2.62 - 0.81 * v + 0.53 * sin(lobe * 6.283185);
	float reflection = pow(max(0.0, cos(eye)), 11.0);
	float sheen = exp(-abs(cos(eye * 1.44 + 0.87 * wave)) * 11.0);
	float d = (1.0 - dist) * pitch;
	float lip = abs(d - 6.3);
	float wire = min(radius, min(d * 0.63, lip));
	float scallop = v - 0.343 - 0.038 * (1.0 - rib);
	float slope = 2.128 * sin(lobe * 6.283185) / max(r, 0.32);
	float filigree = abs(scallop) * 2.0 * pitch * inversesqrt(1.0 + slope * slope);
	wire = min(wire, filigree);
	float inset = 1.0 - smoothstep(0.29, 1.27, abs(d - 13.5 - 4.0 * rib) * 0.74);
	float bronze = 1.0 - smoothstep(0.28, 1.41, wire);
	float rolled = exp(-0.76 * wire);
	float polish = 0.5 + 0.5 * sin(7.3 * theta + wave + 2.13 * v);
	vec3 gilt = mix(vec3(0.52, 0.213, 0.056), vec3(1.14, 0.82, 0.32), 0.19 + 0.77 * polish);
	gilt += vec3(0.46, 0.37, 0.23) * exp(-abs(wire - 0.39) * 2.16);
	vec3 deep = stock(vec3(0.003, 0.021, 0.066), vec3(0.97, 0.91, 0.73));
	vec3 glaze = mix(vec3(0.018, 0.19, 0.52), vec3(0.018, 0.79, 0.58), seed);
	float thickness = (0.26 + 0.38 * lustre + 0.29 * tide + 0.18 * rib) * smoothstep(0.08, 0.61, v);
	vec3 enamel = mix(deep, glaze, thickness);
	enamel += stock(vec3(0.36, 0.46, 0.48), vec3(-0.26, -0.31, -0.31)) * reflection;
	enamel += vec3(0.19, 0.25, 0.22) * (sheen + 0.079 * cos(theta * 287.0));
	vec3 heart = mix(vec3(0.052, 0.023, 0.066), vec3(0.98, 0.37, 0.1), 0.16 + 0.71 * polish * (1.0 - rib));
	enamel = mix(heart, enamel, smoothstep(-0.009, 0.022, scallop));
	enamel *= 1.0 - 0.54 * rolled;
	enamel = mix(enamel, gilt, inset * 0.72);
	enamel = mix(vec3(0.039, 0.056, 0.094), enamel, smoothstep(5.0, 7.0, d));
	return mix(enamel, gilt, bronze);
}

vec3 cloisonne_fans(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	float soak = plate_at(uv, 4.2);
	vec2 a = vec2(0.125, 0.375) / pattern_scale;
	vec2 b = vec2(a.y, -a.x);
	float t = signal_time + 0.51 * soak;
	vec3 glass = enamel_sample(p - a, t) + enamel_sample(p + a, t);
	glass += enamel_sample(p - b, t) + enamel_sample(p + b, t);
	return glass * 0.25 + stock(vec3(0.32, 0.34, 0.27), vec3(-0.46, -0.39, -0.32)) * soak;
}
