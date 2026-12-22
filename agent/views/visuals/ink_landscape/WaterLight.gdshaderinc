uniform vec3 moon_pool;
uniform vec4 ship_at;
uniform float ship_strength = 0.0;

// The keel keeps a trail along its previous course. Long waves and the
// little crests at the bow break the reflected sun on different scales.
vec2 eddies(vec2 p, float aspect, vec2 slope) {
	if (ship_strength < 0.02 || season == WINTER || season == SUMMER || ship_at.z <= 0.0) {
		return slope;
	}
	vec2 eye = vec2(season == AUTUMN ? 1.0 - p.x : p.x, p.y);
	vec2 q = (eye - ship_at.xy) / ship_at.zw;
	if (abs(q.y) > 49.0 || q.x < -55.0 || q.x > 298.0) { return slope; }
	float slope_y = season == AUTUMN ? 0.156 : (season == JADE ? -0.025 : -0.135);
	float lane = q.y - q.x * slope_y / aspect;
	float aft = abs(lane) - (q.x + 42.0) * 0.107;
	float lengthwise = smoothstep(-55.0, -25.0, q.x) * (1.0 - smoothstep(124.0, 296.0, q.x));
	float wake = 1.0 - smoothstep(0.74, 17.6, abs(aft));
	vec2 arc = vec2(sin(q.x * 0.119 - current * 2.3), cos(aft * 0.67 - current * 1.39));
	return slope + arc * (0.52 * wake * lengthwise * ship_strength);
}

vec4 riverbed(vec4 ground, vec2 p, float aspect, float depth, vec2 slope, float water, float fibre) {
	if (p.y < 0.62) { return ground; }
	vec2 q = (p + vec2(0.0031, 0.0059) * slope) * vec2(aspect, 1.0);
	float shallow = smoothstep(0.37, 0.92, depth) * (1.0 - smoothstep(0.28, 0.99, p.x));
	shallow += 0.71 * smoothstep(0.63, 0.956, p.x) * smoothstep(0.31, 0.94, depth);
	float pool = smoothstep(0.21, 0.74, noise(q * vec2(9.41, 17.8)));
	float opacity = shallow * pool * smoothstep(1.45, 2.83, spread) * (1.0 - smoothstep(0.916, 1.042, p.y));
	if (opacity > 0.004) {
		vec2 gravel = q * vec2(44.7, 93.8);
		gravel += vec2(0.61 * sin(gravel.y * 0.46), 0.56 * sin(gravel.x * 0.57));
		vec2 cell = floor(gravel);
		vec2 pos = fract(gravel) - 0.5;
		pos += (vec2(grain(cell + 1.71), grain(cell + 11.6)) - 0.5) * 0.375;
		pos.x += 0.467 * pos.y * (grain(cell) - 0.66);
		float r = length(pos);
		float rock = 1.0 - smoothstep(0.072, 0.194 + 0.193 * grain(cell + 7.19), r + 0.029 * fibre);
		rock *= smoothstep(0.24, 0.65, grain(cell + 11.34));
		float highlight = smoothstep(-0.27, 0.181, -pos.y + 0.03 * fibre);
		vec3 stone = mix(vec3(0.098, 0.269, 0.266), vec3(0.959, 0.847, 0.584), grain(cell + 58.1) * highlight);
		ground = glaze(ground, stone, opacity * (0.074 + rock * 0.246));
		float x = q.x * 27.31 + 0.23 * sin(1.31 * q.x) + 0.159 * sin(10.13 * q.y + wind * 0.463);
		float blade = fract(x) - 0.317 * (grain(vec2(floor(x), 1.739)) - 0.5);
		float h = (0.991 - q.y) * (4.8 + grain(floor(vec2(x, 31.71))) * 8.66);
		float sweep = sin(h * 5.13 - wind * 0.84 + 0.771 * floor(x)) * 0.17 * h;
		float distance = abs(blade - 0.5 - sweep - h * 0.13);
		float grass = 1.0 - smoothstep(0.001, max(0.003, 0.114 * (1.0 - h)), distance);
		float clump = smoothstep(0.48, 0.87, noise(vec2(floor(x) * 0.32, 14.2))) * (1.0 - smoothstep(0.83, 1.0, h));
		ground = glaze(ground, vec3(0.109, 0.429, 0.359), grass * clump * shallow * 0.33 * opacity * smoothstep(1.45, 2.73, spread));
	}
	// The dark pad and thin stem lie above the gravel. A softer displaced
	// ray in addition to the mirror gives the lotus its underwater shadow.
	vec2 leaf = (p - bough_rect.xy) / bough_rect.zw - vec2(0.024, 0.091) + 0.054 * slope;
	if (leaf.x < 0.99 && leaf.y < 1.0 && leaf.y > 0.27) {
		float pad = load_ink(bough, leaf, 4.37);
		ground = glaze(ground, vec3(0.043, 0.188, 0.161), 0.351 * pad * water);
	}
	float glimmer = abs(noise(q * vec2(39.97, 75.3) + current * 0.32) - noise(q * vec2(33.19, 88.1) - current * 0.21));
	float flicker = 1.0 - smoothstep(0.004, 0.067, glimmer);
	return glaze(ground, MOON, opacity * flicker * 0.26 * water);
}

// One tail stroke reaches the water under the moon. The displaced image
// separates into silver slivers, then the original unbroken ellipse returns.
vec4 broken_moon(vec4 ground, vec2 p, float aspect, vec2 slope, float reach, float flakes, float water) {
	vec2 local = (p - moon_pool.xy) * vec2(aspect, 2.76);
	float d = length(local);
	if (d > 0.364) { return ground; }
	float t = max(0.0, moon_pool.z);
	float phase_at = t - d * 7.81;
	float wave = smoothstep(0.0, 0.161, phase_at) * (1.0 - smoothstep(0.38, 2.861, phase_at));
	float agitation = wave * (1.0 - smoothstep(0.14, 0.382, d));
	float crests = sin(phase_at * 15.1 - 1.09 * slope.x);
	vec2 pulse = local / max(0.0001, d) * agitation * crests;
	vec2 ray = local + vec2(0.014, 0.025) * slope + (pulse * 0.047 + 0.2 * agitation * slope);
	float radius = sun_radius * 0.921;
	vec2 uv = ray / radius;
	float disc = 1.0 - smoothstep(0.85, 1.06, length(uv));
	float curve = terminator() * sqrt(max(0.0, 1.0 - uv.y * uv.y));
	float side = (phase <= 0.5 ? uv.x : -uv.x) - curve;
	if (night) { disc *= smoothstep(-0.11, 0.095, side); }
	float pieces = smoothstep(0.24, 0.843, flakes + slope.y * 0.58);
	float image = disc * (0.23 + 0.39 * pieces - agitation * 0.13);
	float sparkle = smoothstep(0.81, 0.993, crests) * agitation * (0.14 + 0.52 * pieces);
	float light = reach * water * skylight() * (night ? 1.13 : 0.64);
	return glaze(ground, night ? MOON : vec3(0.428, 0.735, 0.76), (image + sparkle) * light);
}
