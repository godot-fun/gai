shader_type canvas_item;
render_mode unshaded;

// One exposure for the whole register. Coordinates are in pixels from
// the left socket, not in units of a moving or re-opened wire.
uniform vec2 origin;
uniform vec2 span;
uniform float run;
uniform float hub;
uniform float bend;
uniform float head;
uniform float phase;
uniform int lanes;
uniform float spacing;
uniform int columns;
uniform float pitch;
uniform float first;
uniform ivec4 occupied;
uniform vec4 result : source_color;
uniform vec4 glint : source_color;
uniform vec4 spectral : source_color;
uniform bool light_mode;

float beam(float x, float w) {
	float u = x / w;
	return 1.0 / (1.0 + u * u);
}

// Inverse of the half-cosine in QuantumFinale.return_x. Each point keeps
// its own time since passage, even as the head brakes near the input.
float since(float x) {
	return phase - acos(clamp(2.0 * x / run - 1.0, -1.0, 1.0)) / PI;
}

// Pearly flecks lift off the wake. Cell seeds are carried to the left with
// the flow, so changing the playback rate cannot redistribute them.
float drift(vec2 p, float age, float side, float px) {
	float cell = (p.x - head * (0.25 + side * 0.084) + phase * 44.0) / 21.0;
	vec3 seed = fract(sin(vec3(63.71, 28.61, 13.95) * floor(cell) + side) * vec3(351.93, 426.82, 716.33));
	float dx = (fract(cell) - 0.5 + (seed.x - 0.5) * 0.57) * 21.0;
	float lift = smoothstep(0.0, 0.38, age);
	float y = side * (1.7 + 30.0 * seed.y) * (0.14 + lift);
	float pin = beam(dx, px * (0.81 + 0.92 * seed.x));
	float trail = beam(dx - 1.4, 2.89) * smoothstep(-0.52, 1.22, dx);
	float life = smoothstep(0.0, 0.07, age) * (1.0 - smoothstep(0.12, 0.28 + seed.z * 0.31, age));
	return beam(p.y - y, 0.87 * px) * (pin + 0.42 * trail) * life * seed.z;
}

// The returning point has a short white nucleus, long spectral wings and
// slower off-axis filaments. Their widths fall to zero at the input.
vec3 pulse(vec2 p, float age, float px) {
	float dx = p.x - head;
	float y = p.y;
	float speed = sin(PI * clamp(phase, 0.0, 1.0));
	float room = smoothstep(126.0, 610.0, run);
	float fade = 1.0 - smoothstep(0.84, 1.11, phase);
	float smear = clamp(speed * run * 0.0074, 2.0, 21.0);
	float tip = beam(length(vec2(dx * 2.2 / smear, y)), 1.95 + speed * 0.52);
	float flare = beam(y, px) * beam(dx, 42.0) + 0.69 * beam(dx, 1.08 * px) * beam(y, 10.5);
	float bloom = beam(dx, 18.0) * (0.34 * beam(y, 11.0) + 0.61 * beam(y, 3.9));
	// The fast front compresses the light into a concave sheet. A second,
	// dimmer fold trails it and disappears first when the pulse slows.
	float bow = dx - (0.048 + 0.032 * speed) * y * y;
	float edge = beam(bow - 3.0, 1.48 * px) + 0.54 * beam(bow - 8.1, 0.91 * px);
	float cone = beam(bow - 8.6, 8.6) + 0.37 * beam(bow - 21.0, 7.5);
	float aperture = speed * room * beam(y, 15.0) * (1.0 - smoothstep(18.0, 36.0, abs(y)));
	edge *= aperture;
	cone *= aperture;
	float trail = smoothstep(-0.015, 0.032, age) * exp(-max(0.0, age) * 7.1);
	float extent = smoothstep(0.0, 0.23, age) * (1.0 - smoothstep(0.28, 0.53, age));
	float current = beam(y, 1.16 * px) + 0.47 * beam(y, 4.3);
	float tails = 0.0;
	float hot = 0.0;
	if (age > 0.0 && age < 0.55) {
		float turn = p.x * 0.032 + phase * 10.6 + 0.41 * sin(p.x * 0.053 + phase * 31.0);
		// Funnel the trailing filaments into the same pin as the head.
		float throat = mix(1.0, smoothstep(0.0, 58.0, p.x), smoothstep(0.86, 1.08, phase));
		float width = (3.7 + 11.8 * room) * extent * throat;
		for (int i = 0; i < 3; i++) {
			float a = turn + float(i) * TAU / 3.0 + 0.48 * sin(21.4 * age + float(i));
			float dy = y - width * (sin(a) + 0.32 * sin(2.84 * a + phase * 2.0));
			float filament = beam(dy, 0.78 * px);
			float knots = 0.5 + 0.5 * cos(p.x * 0.093 + phase * 54.0 + float(i));
			float depth = 0.58 + 0.42 * cos(a);
			tails += depth * (filament + 0.25 * beam(dy, 3.5));
			hot += depth * filament * pow(knots, 14.0);
		}
		tails *= extent * (1.0 - smoothstep(0.10, 0.42, age));
		hot *= extent * (1.0 - smoothstep(0.09, 0.36, age));
	}
	float specks = 0.0;
	if (age > 0.0 && age < 0.59) {
		specks = drift(p, age, 1.0, px) + drift(p, age, -1.0, px);
		specks += 0.48 * (drift(p, age, 0.61, px) + drift(p, age, -0.77, px));
	}
	specks *= smoothstep(0.0, 26.0, p.x);
	float blade = 0.92 * trail * current + 0.67 * tails + 0.27 * cone;
	float veil = (0.11 * beam(y, 10.0) + 0.066 * beam(y, 23.0)) * extent;
	float spill = 0.59 * tails + 0.48 * veil + 0.97 * specks + 0.32 * cone;
	float shine = (2.99 * tip + 0.86 * flare + 0.33 * bloom) * fade;
	shine += 0.56 * trail * current + 1.52 * hot + 1.49 * specks + 0.65 * edge;
	float output_gain = 1.0 - smoothstep(0.95, 1.32, phase);
	return vec3(bloom * fade + blade + veil, spill, shine) * output_gain;
}

// A faint travelling imprint follows the original bend of each strand.
// Dissolved gates only return a glint where a column actually held one.
vec3 memory_trace(vec2 p, float age, float px) {
	float count = float(lanes - 1) * 0.5;
	float gap = spacing * (1.0 - smoothstep(bend, hub, p.x));
	int lane = clamp(int(floor(p.y / max(1.0, gap) + count + 0.5)), 0, lanes - 1);
	float track = float(lane) - count;
	float y = p.y - gap * track;
	float lag = 0.025 + abs(track) * 0.046 + 0.009 * track;
	float t = age - lag;
	float decay = smoothstep(-0.021, 0.016, t) * (1.0 - smoothstep(0.02, 0.29, t));
	float passing = beam(t, 0.017);
	float streak = (0.13 * decay + 0.41 * passing) * (beam(y, 0.89 * px) + 0.28 * beam(y, 4.6));
	streak *= smoothstep(0.0, 15.0, gap * abs(track)) * smoothstep(0.0, 36.0, p.x);
	float mark = 0.0;
	float lens = 0.0;
	int column = clamp(int(floor((p.x - first) / pitch + 0.5)), 0, columns - 1);
	if ((occupied[lane] & (1 << column)) != 0) {
		float x = first + float(column) * pitch;
		float local = since(x) - lag;
		// The cut edge of each gate scatters a short crescent, then darkens.
		vec2 seed = fract(sin(float(column * 4 + lane + 1) * vec2(24.93, 9.27)) * vec2(2653.71, 697.15));
		float hit = smoothstep(-0.015, 0.025, local) * (1.0 - smoothstep(0.035, 0.22 + seed.x * 0.138, local));
		vec2 delta = vec2(p.x - x, y);
		float r = length(delta);
		float relief = dot(delta / max(r, 0.001), vec2(cos(seed.y * TAU), sin(seed.y * TAU)));
		float radius = 2.1 + (6.7 + 4.0 * seed.y) * smoothstep(0.0, 0.15 + 0.10 * seed.x, local);
		float rim = beam(r - radius, 0.93 * px) * (0.14 + 0.95 * relief * relief * relief * relief);
		lens = hit * (beam(r, 8.9) * 0.34 + 0.43 * rim);
		float point = beam(r, 1.72) + 0.43 * beam(delta.x, 0.89 * px) * beam(y, 8.0 + 5.3 * seed.x);
		point += 0.51 * beam(y, px) * beam(delta.x, 11.0);
		mark = hit * (point * (1.0 - smoothstep(0.023, 0.13, local)) + 0.22 * rim) * (0.69 + seed.x * 0.56);
	}
	float trim = 1.0 - smoothstep(0.29, 0.50, abs(y) / max(1.0, gap));
	if (lanes == 1) {
		trim = 1.0;
	}
	return vec3(streak + 0.71 * lens, 0.37 * streak + 0.25 * lens, 0.55 * streak + mark) * trim;
}

void fragment() {
	vec2 p = UV * span - origin;
	float px = clamp(fwidth(p.x) * 0.84, 0.47, 1.17);
	float age = since(p.x);
	vec3 light = vec3(0.0);
	if (abs(p.y) < 46.0 && p.x < run + 16.0) {
		float clip = 1.0 - smoothstep(26.0, 46.0, abs(p.y));
		float ends = smoothstep(-27.0, 0.0, p.x) * (1.0 - smoothstep(run - 4.0, run + 16.0, p.x));
		light = pulse(p, age, px) * ends * clip;
	}
	if (p.x > 0.0 && p.x < run && age > -0.10 && age < 0.53) {
		light += memory_trace(p, age, px) * (1.0 - smoothstep(0.38, 0.53, age));
	}
	float brightness = dot(light, vec3(1.0));
	vec3 tint = mix(result.rgb, spectral.rgb, 0.93 * light.y / max(brightness, 0.0001));
	vec3 white = light_mode ? mix(result.rgb, glint.rgb, 0.68) : mix(glint.rgb, vec3(1.0), 0.93);
	vec3 color = mix(tint, white, 1.0 - exp(-1.56 * light.z));
	float entry = smoothstep(0.0, 0.088, phase);
	float size = mix(0.59, 1.0, smoothstep(124.0, 520.0, run));
	float gain = (light_mode ? 0.56 : 1.16) * entry * size * (1.0 - smoothstep(1.17, 1.37, phase));
	COLOR = vec4(color, (1.0 - exp(-brightness * gain)) * COLOR.a);
}
