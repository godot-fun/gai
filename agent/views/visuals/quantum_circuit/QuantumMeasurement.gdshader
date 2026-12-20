shader_type canvas_item;
render_mode unshaded;

// One local pass above the expanding shock and below the result typography.
// The origin is the receiver center. Distances are in socket radii, and
// age is signed time since the leading edge touched the left electrode.
uniform vec2 origin;
uniform vec2 span;
uniform float travel;
uniform float iris;
uniform float shell;
uniform vec4 accent : source_color;
uniform vec4 spectral : source_color;
uniform vec4 result : source_color;
uniform vec4 glint : source_color;
uniform vec4 surface : source_color;
uniform bool light_mode;
uniform float age;
uniform float flight;
uniform float capture;
uniform vec2 reflected;
uniform float reveal;
uniform float afterglow;
uniform float settle;

float beam(float d, float w) {
	float u = d / w;
	return 1.0 / (1.0 + u * u);
}

// Radiance components describe the body of the light, its spectral fringe
// and the white-hot highlights. All three share one exposure curve.
vec3 focus(vec2 p, float px) {
	float d = length(p);
	float point = beam(d, 0.128) + 0.39 * beam(d, 0.37);
	float ray = beam(p.x, 1.2 * px) * beam(p.y, 0.88);
	float streak = beam(p.y, px) * beam(p.x, 1.48);
	float halo = beam(d, 0.63);
	float taper = 1.0 - smoothstep(1.34, 4.45, d);
	return vec3(0.39 * halo, point + 0.36 * halo, 1.97 * point + 0.87 * ray + streak) * taper;
}

// Travel with the beam, decoupling the faster pinpoints from the
// slower ion trails. The seed of a point stays fixed as it moves.
float drift(float x, float y, float spread, float px, float side) {
	float v = (1.24 + 0.37 * side) * (travel + 1.4);
	float cell = (x - v * age) * 1.19 + 0.86 * side;
	vec3 seed = fract(sin(floor(cell) * vec3(27.19, 49.87, 68.15) + side) * vec3(4234.0, 1867.0, 2759.0));
	float dx = fract(cell) - 0.45 - 0.28 * seed.x;
	float dy = y - side * (0.12 + 0.82 * seed.y) * spread;
	float tip = beam(dx, 1.21 * px);
	float trail = beam(dx + 0.07, 0.13) * (1.0 - smoothstep(-0.16, 0.0, dx));
	return (tip + 0.50 * trail) * beam(dy, px * 0.78) * spread * (0.27 + seed.z);
}

// The beam runs from the QPU iris to the near electrode. Four thin
// currents exchange depth in a narrowing guide behind a single bright head.
vec3 transfer(vec2 p, float px, float room) {
	float x = p.x + 1.0 + travel;
	float u = clamp(x / travel, 0.0, 1.0);
	float lag = travel * flight - x;
	float open = smoothstep(0.0, 0.08, flight);
	float fed = smoothstep(-0.09, 0.03, lag) * open;
	float y = p.y;
	float tube = smoothstep(-0.04, 0.18, x) * (1.0 - smoothstep(-1.03, -0.96, p.x));
	float filament = beam(y, px);
	float body = beam(y, 0.086);
	float fog = beam(y, 0.40);
	// After impact a reflected packet leaves a thinning trail toward the iris.
	float dx = p.x - reflected.x;
	float cooling = reveal * smoothstep(0.0, 4.8, dx);
	float echo = (beam(dx, 0.21) + 0.41 * beam(dx - 0.51, 1.07)) * reflected.y;
	echo *= smoothstep(-0.04, 0.08, x) * (1.0 - smoothstep(-1.72, -0.97, p.x));
	// A pair of tails stretches behind the returning pin. The ends are
	// drawn back together as they enter the convex face of the glass.
	float returning = reflected.y * room * smoothstep(0.0, 0.86, dx) * (1.0 - smoothstep(0.04, 0.69, dx / travel));
	float width = 0.26 * sin(PI * u) * (0.69 + 0.31 * cos(2.4 * x + 14.0 * age));
	float tails = beam(abs(y) - width, px * 0.83) * returning;
	float current = 1.0 - smoothstep(0.01, 0.37, age + u * 0.08);
	float crest = exp(-max(0.0, lag) * 0.36);
	float coil = 0.0;
	float sparks = 0.0;
	if (room > 0.0 && fed > 0.0 && tube > 0.0 && current > 0.0 && abs(y) < 1.8) {
		float spread = sin(PI * u) * smoothstep(0.0, 1.54, lag) * room;
		float phase = u * TAU * 1.41 - 22.0 * age;
		for (int i = 0; i < 4; i++) {
			float a = phase + float(i) * 0.5 * PI;
			a += 0.24 * sin(a * 1.59 + float(i) - 11.3 * age);
			float bend = sin(a) * 0.58 + 0.054 * sin(3.0 * a - age * 17.3);
			float dy = y - bend * spread;
			float line = beam(dy, px * 0.86);
			float depth = 0.59 + 0.41 * cos(a);
			coil += (line + 0.20 * beam(dy, 0.12)) * depth;
			float wave = 0.5 + 0.5 * sin(2.45 * x - age * 45.0 + float(i) * 1.81);
			sparks += line * pow(wave, 18.0) * depth;
		}
		coil *= spread;
		sparks *= spread;
		sparks += 0.58 * (drift(x, y, spread, px, 1.0) + drift(x, y, spread, px, -1.0));
	}
	float light = (0.86 + 1.19 * crest) * current + 1.63 * echo;
	vec3 energy = vec3((0.31 - 0.25 * cooling) * filament + light * (0.56 * body + 0.22 * fog),
		(0.62 * coil + 0.13 * fog) * current + 0.28 * echo * fog,
		light * (0.56 * filament + 0.13 * body) + current * (0.23 * coil + 1.84 * sparks));
	energy += vec3(0.39, 0.14, 0.31) * tails;
	energy *= fed * tube;
	// Catch the light on the exit pupil and the curved boundary of the glass.
	float r = length(vec2(x + iris, y));
	float port = beam(r - iris - 0.10, 1.25 * px) * beam(y, 0.54);
	float lens = beam(r - 0.72 * shell, 1.36 * px) * beam(y, 0.75);
	float launch = (1.0 - smoothstep(0.09, 0.76, flight)) * open;
	float rim = port * launch + lens * fed * (0.54 * current + echo);
	energy += vec3(0.42, 0.63, 0.97) * rim * room;
	energy += focus(vec2(lag, y), px) * open * (1.0 - smoothstep(0.0, 0.09, age));
	energy += focus(vec2(dx * 0.74, y * 1.23), px) * echo * room * 0.55;
	return energy;
}

// A reflection splits at nine o'clock. Both arcs meet opposite the
// incoming beam. The two circulating currents inside spiral onto one state.
vec3 receiver(vec2 p, float r, float a, float px, float ready) {
	float d = r - 1.0;
	float face = 0.5 + 0.5 * cos(a + 2.31);
	float key = pow(face, 6.0) + 0.73 * pow(1.0 - face, 10.0);
	float tick = smoothstep(0.55, 0.89, cos(24.0 * a)) * beam(d - 0.23, px * 0.83);
	float bevel = beam(d, 1.04 * px);
	float etch = beam(d - 0.135, 0.81 * px);
	float edge = (0.48 + key * 0.87) * bevel;
	float interior = beam(d + 0.13, 0.139);
	float shoulder = beam(d + 0.087, 0.78 * px) * key;
	vec3 light = vec3(edge + 0.25 * interior + 0.25 * etch, 0.21 * tick, 0.80 * key * edge + 0.43 * shoulder);
	float angle = PI - abs(a);
	float lag = capture * PI - angle;
	float passing = beam(lag, 0.18) + 0.48 * beam(lag - 0.22, 0.36);
	float trail = smoothstep(-0.1, 0.05, lag) * exp(-0.84 * max(lag, 0.0));
	float energize = (1.17 * trail + 2.05 * passing) * afterglow;
	float track = beam(d - 0.039, px) + 0.28 * beam(d, 0.13);
	light += vec3(0.63 * interior, 0.88 * etch + 0.42 * tick, 1.82 * track) * energize;
	vec2 contact = vec2(p.x + cos(PI * capture), abs(p.y) - sin(PI * capture));
	light += focus(contact * 2.13, px) * afterglow * (1.0 - reveal);
	// Two narrow softboxes reflected in the front of the curved lens.
	float z = sqrt(max(0.0, 1.0 - r * r));
	vec2 reflected_ray = p * (2.0 * z);
	float strip = beam(dot(reflected_ray, vec2(0.48, 0.88)) + 0.946, 0.038);
	float highlight = strip * beam(reflected_ray.x + 0.34, 0.29);
	float glancing = beam(z - 0.51, 0.085) * pow(max(0.0, p.y), 3.0);
	float shine = (highlight * 0.64 + glancing * 0.49) * (1.0 - smoothstep(0.91, 1.0, r));
	light += vec3(0.26, 0.34, 0.74) * shine;
	float phase = a - age * 8.6 + r * 3.5;
	float radius = 0.47 * (1.0 - capture) + 0.096;
	float band = beam(r - radius - 0.096 * sin(phase * 2.0), px);
	float lobes = 0.5 + 0.5 * cos(2.0 * phase);
	float orbit = (band * (0.24 + 0.84 * lobes) + 0.15 * interior) * (1.0 - reveal);
	float pupil = beam(r, 0.27) * capture * (1.0 - reveal);
	float wake = 0.5 + 0.5 * sin(2.0 * phase + 2.7 * r);
	float curl = 0.1 + 0.05 * sin(5.0 * a - 2.9 * r + phase);
	orbit += 0.33 * wake * beam(r - radius - curl, 1.26 * px) * (1.0 - reveal);
	light += vec3(0.35 * orbit, 0.64 * orbit + pupil, orbit * pow(lobes, 8.0) + 0.44 * pupil);
	return light * ready;
}

// Slivers accelerate away from the contact. Their angular coordinates
// remain constant, so they leave stable, progressively shorter tails.
float shards(float r, float a, float px) {
	float cell = (a + 0.04) * 41.0 / TAU;
	float id = mod(floor(cell), 41.0);
	vec3 seed = fract(sin(id * vec3(23.68, 17.53, 62.79) + 9.2) * vec3(1182.0, 2889.0, 6168.0));
	float t = (age - 0.023 - 0.097 * seed.x) / (0.29 + seed.z * 0.38);
	float life = smoothstep(0.0, 0.1, t) * (1.0 - smoothstep(0.19, 1.0, t));
	t = clamp(t, 0.0, 1.0);
	float reach = 1.05 + 2.76 * seed.y;
	float lag = 0.94 + reach * t * (2.0 - t) - r;
	float cross_track = (fract(cell) - 0.5 + (seed.z - 0.5) * 0.63) * r * TAU / 41.0;
	float tip = beam(lag, 1.42 * px);
	float trail = beam(lag, (1.0 - t) * reach * 0.092 + px) * smoothstep(-px, px, lag);
	return (tip + trail * 0.37) * beam(cross_track, px * 0.89) * life * (0.34 + seed.x * 1.15) * smoothstep(1.05, 1.28, r);
}

// The small receiver radiates on a different scale from the QPU. A
// sharp vertical flare gives way to two rings and a softer residual halo.
vec3 discharge(vec2 p, float r, float a, float px, float room) {
	float t = clamp((age - 0.021) / 0.53, 0.0, 1.0);
	float reach = mix(1.03, 3.11, room);
	float wind = sin(5.0 * a + 1.51 * cos(7.0 * a - 6.3 * age));
	float ridge = 0.050 * sin(9.0 * a + 1.74 * wind);
	float d = r - 1.13 - reach * t * (2.0 - t) - ridge;
	float arc = 0.53 + 0.47 * cos(3.0 * a + 1.5 * sin(5.0 * a) + t * 3.2);
	float edge = (beam(d, px) + beam(d + 0.128, px) * 0.32) * arc;
	float haze = 0.44 * beam(d + 0.07, 0.19) + 0.21 * beam(d, 0.39);
	float power = afterglow * smoothstep(0.0, 0.09, t) * (1.0 - smoothstep(0.32, 1.0, t));
	// A thin, torn film trails the rim. It separates into arcs as the
	// wave loses energy, retaining a violet fringe on the cooling side.
	float z = -d + 0.045 * wind;
	float phase = 13.0 * z + 2.6 * wind + 0.96 * cos(12.0 * a + 6.0 * z);
	float ripple = 0.5 + 0.5 * cos(phase + 0.56 * sin(phase * 1.7 + 9.0 * a));
	float film = ripple * ripple * smoothstep(0.0, 0.14, z) * exp(-1.94 * max(0.0, z));
	float broken = 0.64 + 0.36 * sin(7.0 * a - 2.8 * wind + 8.2 * t);
	float veil = 0.86 * film * broken * smoothstep(1.12, 1.38, r);
	vec3 light = vec3(haze + veil, 0.91 * beam(d - 0.055, px) + 0.42 * veil, edge * 1.90 + 0.87 * veil);
	light *= power * mix(1.0, broken, smoothstep(0.22, 0.88, t));
	float spark = shards(r, a, px) * room;
	float fan = 0.5 + 0.5 * sin(a * 17.0 + 3.1 * sin(9.0 * a));
	float rays = pow(fan, 6.0) * beam(r - 1.1, 0.90) * (1.0 - smoothstep(1.1, 3.57, r));
	float flash = afterglow * (1.0 - smoothstep(0.016, 0.16, age));
	float shaft = beam(p.x, 0.98 * px) * beam(p.y, 2.34);
	shaft += 0.46 * beam(p.x - 0.106, px * 0.61) * beam(p.y, 1.93);
	float streak = beam(p.y, 0.89 * px) * beam(p.x, 3.04);
	float glow = beam(r, 0.89);
	float glass = smoothstep(0.62, 1.14, r);
	light += vec3(0.36 * glow + 0.48 * rays, glow + 0.63 * rays, 1.33 * shaft + 0.86 * streak + 0.64 * rays) * flash;
	light += vec3(0.29, 0.61, 1.21) * spark;
	light += vec3(0.31, 0.12, 0.018) * afterglow * beam(r - 1.1, 0.59);
	light *= mix(0.035, 1.0, glass);
	light *= 1.0 - smoothstep(1.70 + 1.41 * room, 3.10 + 2.06 * room, r);
	return light;
}

void fragment() {
	vec2 p = UV * span - origin;
	float r = length(p);
	float a = atan(p.y, p.x + 0.00001);
	float px = clamp(fwidth(p.x) * 0.78, 0.012, 0.065);
	float room = smoothstep(0.3, 6.3, travel);
	float ready = smoothstep(0.03, 0.79, flight);
	vec3 light = transfer(p, px, room);
	float body = 0.0;
	if (r < 1.66) {
		body = ready * (1.0 - smoothstep(0.94, 1.01, r));
		light += receiver(p, r, a, px, ready) * (1.0 - smoothstep(1.36, 1.66, r));
	}
	if (age > 0.0 && afterglow > 0.0) {
		light += discharge(p, r, a, px, room);
		float lock = smoothstep(0.79, 1.0, capture) * (1.0 - reveal);
		light += focus(p - vec2(1.0, 0.0), px) * lock;
	}
	vec3 hue = mix(accent.rgb, result.rgb, settle);
	vec3 edge = mix(spectral.rgb, result.rgb, settle * 0.76);
	vec3 white = light_mode ? mix(edge, glint.rgb, 0.65) : mix(glint.rgb, vec3(1.0), 0.89);
	float energy = dot(light, vec3(1.0));
	float gain = mix(0.60, 1.0, room) * (light_mode ? 0.52 : 1.11);
	float exposure = 1.0 - exp(-energy * gain);
	// The engraved ket is revealed on a dark glass seat after lock.
	exposure *= mix(1.0, smoothstep(0.56, 0.94, r), reveal);
	vec3 tint = mix(hue, edge, light.y / max(light.x + light.y, 0.0001));
	float hot = light.z / max(energy, 0.0001);
	vec3 color = mix(tint, white, mix(1.0, hot, exp(-0.73 * light.z)));
	float alpha = exposure + (1.0 - exposure) * body;
	vec3 seat = mix(surface.rgb, hue, 0.030 + 0.105 * smoothstep(0.64, 0.95, r));
	color = mix(seat, color, exposure / max(0.0001, alpha));
	float pupil = length(p + vec2(travel + 1.0 + iris, 0.0)) - iris;
	vec2 margin = min(UV, 1.0 - UV) * span;
	float clip = smoothstep(0.0, 0.90, min(margin.x, margin.y));
	COLOR = vec4(color, alpha * clip * smoothstep(-0.025, 0.11, pupil) * COLOR.a);
}
