// Curved eaves, rafters, paper screens and a suspended lantern at each corner.
// The builder can vary the storey count independently for a village or a palace.
vec4 pagoda(vec2 p, float levels, float seed, float depth, vec2 aa) {
	float y = p.y * (levels + 0.74);
	float tier = min(levels - 1.0, floor(y));
	float h = y - tier;
	float height = tier / levels;
	float taper = 1.0 - (0.43 + 0.16 * seed) * height;
	float x = abs(p.x) / taper;
	float dx = aa.x / taper;
	float dy = aa.y * (levels + 0.74);
	float windows = mix(3.0, 6.0, seed);
	vec2 cell = vec2(floor(x * windows), tier);
	float rnd = hash21(cell + seed * 8.7 + sign(p.x));
	vec3 amber = flame_color(0.31 + 0.49 * rnd);
	vec3 timber = mix(nightside.rgb, jewel.rgb, 0.186) * (0.039 + 0.076 * (1.0 - depth));
	float lit = mix(0.137, 0.59, smoothstep(0.26, 0.47, rnd));
	lit *= 0.89 + 0.12 * cos(voyage.x * (0.87 + 1.47 * seed) + rnd * 42.5);
	float body = cover(x - 0.552, dx);
	float railing = cover(x - 0.735, dx) * cover(h - 0.173, dy);
	float beams = stroke(repeat_center(x, windows), 0.095, dx * windows);
	float grid = stroke(repeat_center(x, windows * 4.0), 0.069, dx * windows * 4.0);
	float lattice = stroke(abs(h - 0.357) - 0.116, 0.014, dy);
	float pane = cover(abs(h - 0.331) - 0.207, dy) * (1.0 - beams) * (1.0 - lattice);
	pane *= 1.0 - 0.43 * grid;
	pane *= 0.56 + 0.44 * sin(5.91 * h);
	float bars = stroke(repeat_center(x, 12.0), 0.137, dx * 12.0);
	float deck = stroke(h - 0.151, 0.021, dy) + stroke(h - 0.03, 0.019, dy);
	vec3 pigment = timber + amber * (pane * lit + 0.087 * beams + 0.046);
	float mask = max(body, railing);
	pigment = mix(pigment, timber + amber * (0.164 * bars + 0.34 * deck), railing);
	// Lift the tips of each tier, then sweep back to a narrow ridgeline.
	float roll = x * x * x * x;
	float lower = 0.509 + 0.073 * x * x + 0.119 * roll;
	float upper = 0.976 - 0.376 * smoothstep(0.26, 0.96, x) + 0.148 * roll;
	if (tier >= levels - 1.0) {
		upper += 0.23 * square(1.0 - min(x * 1.57, 1.0));
		mask *= cover(h - upper + 0.051, dy);
	}
	float roof = cover(max(lower - h, h - upper), dy) * cover(x - 0.94, dx);
	float tile = square(0.5 + 0.5 * cos(163.0 * x / max(0.51, 1.16 - 0.54 * h)));
	tile = mix(tile, 0.42, smoothstep(0.012, 0.04, dx));
	vec3 glaze = mix(nightside.rgb, air.rgb, 0.38 + 0.44 * tile) * (0.029 + 0.079 * tile);
	glaze += daystar.rgb * (0.093 + 0.173 * tile) * glow_line(h - lower, 0.113);
	pigment = mix(pigment, glaze, roof);
	mask = max(mask, roof);
	vec3 light = vec3(0.0);
	float trim = filament(h - lower, 0.022, dy) * 0.52 + filament(h - upper, 0.016, dy) * 0.416;
	light += mix(amber, daystar.rgb, 0.38) * trim * cover(x - 0.98, dx);
	float hook = 0.788 + 0.014 * sin(2.16 * voyage.x + 6.51 * tier + sign(p.x));
	vec2 q = vec2((x - hook) * 1.79, h - 0.399);
	float tether = filament(q.x, 0.0081, dx) * cover(abs(q.y - 0.091) - 0.141, dy);
	float tassel = filament(q.x, 0.009, dx) * cover(abs(q.y + 0.152) - 0.071, dy);
	float shell = length(q * vec2(1.23, 0.91));
	vec3 red = vec3(1.0, 0.061, 0.009);
	light += amber * (0.18 * tether + 0.36 * tassel);
	light += red * (0.43 * cover(shell - 0.082, dy) + 0.42 * glow_line(shell, 0.133));
	light += streetlight(q, dy) * 1.38;
	if (tier >= levels - 1.0) {
		float knob = 0.051 * square(sin(25.0 * h)) * (1.0 - smoothstep(1.23, 1.57, h));
		light += daystar.rgb * filament(x, 0.014 + knob, dx) * smoothstep(0.85, 1.12, h) * 0.75;
		light += streetlight(vec2(x, h - 1.599), dy) * 1.68;
	}
	if (h > 0.731 && tier + 1.0 < levels) {
		mask = max(mask, cover(x - 0.533, dx));
	}
	pigment += mix(air.rgb, daystar.rgb, 0.32) * pow(1.0 - depth, 2.0) * 0.106;
	float attenuation = mix(0.41, 1.0, smoothstep(0.52, 0.84, depth));
	return vec4((pigment * mask + light) * attenuation, mask);
}

vec4 moon_bridge(vec2 p, vec2 aa) {
	float x = abs(p.x);
	float arch = 0.64 * (1.0 - x * x);
	float gap = arch - 0.127 - 0.21 * x * x;
	float dy = aa.y;
	float wall = cover(max(gap - p.y, p.y - arch), dy);
	float stair = cover(x - 0.98, aa.x);
	float brick = noise(vec2(floor(p.x * 27.0 + 0.5 * floor(p.y * 25.0)), floor(p.y * 25.0)));
	float runner = p.y - arch;
	float fence = stroke(repeat_center(p.x, 12.0), 0.098, aa.x * 12.0) * cover(abs(runner - 0.054) - 0.071, dy);
	fence = max(fence, stroke(runner - 0.107, 0.014, dy));
	float shade = max(wall, fence) * stair;
	vec3 stone = nightside.rgb * (0.038 + 0.063 * brick) + air.rgb * 0.016;
	vec3 color = (stone + daystar.rgb * 0.052 * fence) * shade;
	float tracing = 0.226 * filament(runner, 0.015, dy) + 0.23 * filament(p.y - gap, 0.018, dy);
	tracing += 0.18 * filament(runner - 0.111, 0.009, dy);
	color += flame_color(0.49) * tracing * stair;
	vec2 post = vec2(repeat_center(p.x, 3.0) * 1.15, runner - 0.222);
	float rod = stroke(post.x, 0.011, aa.x * 3.0) * cover(abs(post.y + 0.116) - 0.118, dy);
	color += flame_color(0.31) * (0.12 * rod + 0.41 * glow_line(length(post), 0.079));
	color += streetlight(post, aa.y) * 1.72;
	return vec4(color, max(shade, rod));
}

// A vermilion gateway, a plaque, gilded brackets and a pair of votive lamps.
vec4 shrine_gate(vec2 p, vec2 aa) {
	float x = abs(p.x);
	float y = p.y;
	float post = x - (0.613 - 0.074 * y);
	float width = 0.046 + 0.019 * (1.0 - smoothstep(0.14, 0.16, y));
	float column = max(abs(post) - width, y - 0.86);
	float brace = box_distance(p - vec2(0.0, 0.672), vec2(0.819, 0.026));
	float sweep = 0.112 * square(x * x);
	float lintel = box_distance(vec2(x, y - 0.813 - sweep), vec2(0.919, 0.043));
	float plaque = box_distance(vec2(x, y - 0.75), vec2(0.068, 0.08));
	float dist = min(min(column, brace), min(lintel, plaque));
	float beam = 0.51 + 0.49 * cos(36.0 * post - 0.73);
	float cap = max(abs(post) - 0.077, abs(y - 0.171) - 0.024);
	float mask = cover(min(dist, cap), aa.y);
	float black = 1.0 - smoothstep(0.158, 0.174, y);
	black = max(black, cover(plaque - 0.003, aa.y));
	black = max(black, cover(lintel + 0.014, aa.y));
	vec3 paint = vec3(0.43, 0.029, 0.006) * (0.27 + 0.63 * beam);
	paint = mix(paint, nightside.rgb * 0.057, black);
	vec3 gold = flame_color(0.63);
	float bell = filament(cap, 0.004, aa.y);
	float glints = filament(dist, 0.003, aa.y);
	float seal = filament(plaque + 0.012, 0.0034, aa.y);
	seal += filament(length(vec2(x, y - 0.749)) - 0.036, 0.004, aa.y);
	vec3 color = paint * mask + gold * (0.52 * bell + 0.27 * glints + 0.53 * seal);
	float swing = 0.016 * sin(1.99 * voyage.x + sign(p.x));
	float rope = filament(x - 0.776 - swing * (0.67 - y), 0.0024, aa.x);
	color += gold * rope * 0.43 * cover(abs(y - 0.561) - 0.104, aa.y);
	vec2 q = vec2(x - 0.776 - 0.21 * swing, y - 0.445);
	float r = length(q * vec2(1.36, 0.94));
	color += vec3(1.0, 0.071, 0.013) * (0.58 * cover(r - 0.063, aa.y) + 0.47 * glow_line(r, 0.068));
	color += streetlight(q * 1.43, aa.y);
	return vec4(color, mask);
}

// Hanging lanterns are fixed at two independent supports. The string
// sags between them while each pendulum responds with a different lag.
vec4 silk_rope(vec2 p, float seed, vec2 aa) {
	float line = 0.61 + 0.29 * square(p.x) + 0.062 * p.x;
	float count = floor(4.0 + seed * 6.0);
	float j = floor(p.x * count + 0.5);
	float loc = j / count;
	float v = 0.61 + 0.29 * square(loc) + 0.062 * loc;
	vec2 q = vec2((p.x - loc) * count, (p.y - v) * 1.83);
	q = turn(0.088 * sin(1.82 * voyage.x + 0.384 * j + seed * 13.7)) * q;
	float wire = filament(p.y - line, 0.004, aa.y) + filament(q.x, 0.012, aa.x * count) * cover(abs(q.y + 0.19) - 0.19, aa.y);
	vec2 bulb = q + vec2(0.0, 0.534);
	float r = length(bulb * vec2(1.16, 0.89));
	float mask = cover(r - 0.191, aa.y);
	float gold = filament(abs(bulb.y) - 0.198, 0.016, aa.y);
	float silk = 0.73 + 0.19 * cos(111.0 * bulb.y) + 0.29 * sin(j * 5.7);
	float twinkle = 0.73 + 0.204 * cos(2.31 * voyage.x + j * 1.36);
	vec3 red = mix(vec3(1.0, 0.076, 0.012), daystar.rgb, 0.31 * square(cos(j * 3.54)));
	vec3 color = flame_color(0.64) * (0.31 * wire + 0.56 * gold * cover(abs(bulb.x) - 0.113, aa.x));
	color += red * twinkle * (0.63 * silk * mask + 0.41 * glow_line(r, 0.31));
	color += streetlight(bulb * 0.4, aa.x);
	return vec4(color, mask * 0.78) * (1.0 - smoothstep(0.91, 1.0, abs(p.x)));
}
