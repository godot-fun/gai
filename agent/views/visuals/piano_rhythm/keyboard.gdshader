shader_type canvas_item;
render_mode unshaded;

// One strip for the entire keyboard. Alpha in each voice carries its envelope.
// The first white key is A0. Black keys follow A, C, D, F and G.
uniform vec4 voices[52];
uniform vec2 keyboard;
uniform float skirt;
uniform vec3 accent;
uniform vec3 gold;
uniform bool daylight;
uniform float clock;
uniform float sweep;
uniform vec3 finale;
uniform float resolve;

float bell(float d) {
	return exp2(-d * d);
}

float round_tip(vec2 p, vec2 half_size, float radius) {
	vec2 d = abs(p) - half_size + radius;
	return min(max(d.x, d.y), 0.0) + length(max(d, vec2(0.0))) - radius;
}

bool has_black(int i) {
	int step = i % 7;
	return i >= 0 && i < 51 && step != 1 && step != 4;
}

void fragment() {
	float opacity = COLOR.a;
	float w = keyboard.x / 52.0;
	vec2 p = UV * vec2(keyboard.x, keyboard.y + skirt);
	float lane = p.x / w;
	int key = clamp(int(floor(lane)), 0, 51);
	float x = fract(lane) - 0.5;
	float unit = clamp(w / 24.0, 0.55, 2.70);
	float aa = max(0.52, fwidth(p.x) * 0.58);
	float t = p.y / keyboard.y;
	float hand = floor(lane) + 0.5;
	vec4 voice = voices[key];
	vec4 left = voices[max(0, key - 1)];
	vec4 right = voices[min(51, key + 1)];
	float side = mix(left.a, right.a, step(0.0, x));
	vec3 bounce = mix(left.rgb, right.rgb, step(0.0, x)) * side;
	float wake = bell((abs(hand - 26.0) - sweep) / 2.3);
	float pressure = voice.a;
	float light = min(1.0, pressure + 0.6 * wake);
	float along = UV.x * 3.8 + 0.26 * sin(clock * 0.37);
	vec3 silver = mix(vec3(0.55, 0.74, 1.0), accent, 0.46);
	vec3 tint = mix(silver, gold, 0.19 + 0.19 * cos(along));
	vec3 key_light = mix(voice.rgb, finale, wake);
	float bottom = keyboard.y - 3.6 * unit * smoothstep(0.52, 1.0, pressure);
	float y = p.y - bottom;
	if (y > aa) {
		// Gloss scatters sideways and opens into a comb of narrow rays. Matching
		// the two nearest keys across each seam avoids square blocks of light.
		float fall = y / skirt;
		float scatter = bell(fall * 9.0);
		float focus = bell(fall * 57.0);
		float spread = 0.34 + 0.43 * fall;
		float own = light * bell(x / spread);
		float l = left.a * bell((x + 1.0) / spread);
		float r = right.a * bell((x - 1.0) / spread);
		float beam = own + l + r;
		vec3 pigment = (key_light * own + left.rgb * l + right.rgb * r) / max(beam, 0.001);
		float shaft = x / (1.0 + 0.91 * fall);
		float ripple = sin(0.51 * clock + 0.45 * hand + fall * 3.5);
		float line = bell((shaft - 0.061 * ripple) * 21.0) + 0.36 * bell((abs(shaft) - 0.20) * 36.0);
		float comb = 0.5 + 0.5 * sin(73.0 * shaft + 2.0 * ripple);
		float falloff = (1.0 - smoothstep(0.0, 0.99, fall)) * bell(2.15 * fall);
		float ray = beam * falloff * (0.36 + 0.061 * comb + 0.61 * line);
		float ambient = (daylight ? 0.08 : 0.14) * scatter + 0.14 * focus;
		vec3 spill = mix(tint, pigment, ray / max(0.001, ray + ambient));
		spill += (line * falloff * 0.34 + focus * 0.64) * beam;
		COLOR = vec4(spill, min(0.93, ray + ambient) * opacity);
	} else {
		float bevel = min(2.7 * unit, w * 0.16);
		float edge = round_tip(vec2(x * w, p.y - bottom * 0.5), vec2(w * 0.5 - 0.48 * unit, bottom * 0.5), bevel);
		float cover = 1.0 - smoothstep(-aa, aa, edge);
		float shine = bell((edge + unit * 0.95) / (0.55 * unit + aa));
		float groove = bell((edge + unit * 2.1) / (1.1 * unit + aa));
		float slope = 0.5 + 0.5 * cos(3.0 * x);
		float foot = 1.0 + y / (6.2 * unit);
		// Deep cut at the front, a hairline reflection above it and a separate lit facet below.
		float cut = smoothstep(-0.23, -0.03, foot);
		float rim = bell((foot + 0.12) * 9.5);
		float front = bell((foot - 0.66) * 3.4);
		float softbox = bell((t - 0.84 + 0.095 * sin(along * 1.65) + 0.012 * x) * 8.2);
		float sky = bell((t + 0.065 * cos(along * 2.0) - 0.28) * 4.5);
		float keys = 0.10 + 0.21 * smoothstep(0.02, 0.98, t) + 0.11 * softbox + 0.065 * sky;
		vec3 body = mix(vec3(0.31, 0.52, 0.81), tint, 0.26) * keys + vec3(0.043, 0.061, 0.111);
		body += (0.1 * slope + 0.06 * sky + 0.12 * softbox) * mix(tint, vec3(1.0), 0.53);
		// A moving softbox crosses the polished facets at a shallow angle.
		float window = 0.58 + 0.32 * sin(along * 1.55 + 0.9) + 0.07 * cos(along * 3.5 + clock * 0.28);
		float silk = bell((t - window + x * 0.029) * 13.0);
		float facet = bell((t - window + x * 0.029 + 0.08) * 52.0);
		vec3 glint = mix(vec3(0.74, 0.87, 1.0), gold, 0.45 + 0.39 * cos(along));
		body += glint * (0.18 * silk + 0.07 * facet + 0.32 * silk * shine);
		if (daylight) {
			// Ivory under a cool skylight, with a warm reflection on the lower lip.
			vec3 ivory = mix(vec3(0.55, 0.66, 0.78), vec3(1.0, 0.96, 0.88), 0.31 + 0.50 * t);
			body = ivory + 0.10 * slope + 0.064 * softbox - 0.036 * sky;
			body += vec3(0.82, 0.93, 1.0) * (0.084 * silk + 0.054 * facet);
			body += vec3(0.08, 0.11, 0.14) * front;
		}
		body *= 1.0 - cut * (0.38 - 0.26 * front) - 0.24 * groove;
		body += (daylight ? vec3(0.19) : tint * 0.38) * (shine * (0.72 - x) + 0.67 * rim);
		body += bounce * pow(2.0 * abs(x), 3.0) * (0.42 * t);
		// Diffuse the strike up through the glass, then reflect its core in the front bevel.
		float filament = bell(x * 4.1);
		float glow = (0.32 + 0.55 * t + 0.32 * filament) * light;
		body = mix(body, key_light, min(glow, 1.0) * (daylight ? 0.96 : 0.78));
		body += light * (0.25 * filament * t + 0.40 * shine + 0.9 * rim + 0.50 * front) * mix(key_light, vec3(1.0), 0.68);
		float glass = (daylight ? 0.58 : 0.43) + t * 0.19 + shine * 0.16 + cut * 0.16 + rim * 0.25;
		glass = mix(glass, 0.93, light);
		vec3 gap = daylight ? vec3(0.12, 0.16, 0.24) : vec3(0.015, 0.024, 0.044);
		vec3 col = mix(gap, body, cover);
		float alpha = mix(daylight ? 0.38 : 0.78, glass, cover);

		// The nearest seam owns the ebony cap, its undercut and its soft contact shadow.
		int seam = int(floor(lane + 0.5)) - 1;
		if (has_black(seam)) {
			int degree = seam % 7;
			float bias = (degree == 2 || degree == 5) ? -0.055 : ((degree == 0 || degree == 3) ? 0.055 : 0.0);
			float dx = (lane - float(seam + 1) - bias) * w;
			float width = 0.30 * w;
			float height = keyboard.y * 0.605;
			float radius = min(2.1 * unit, width * 0.42);
			vec2 q = vec2(dx, p.y - 0.5 * height);
			float cap = round_tip(q, vec2(width, 0.5 * height), radius);
			float shade = round_tip(q - vec2(1.0, 3.8) * unit, vec2(width, 0.5 * height), radius);
			float contact = bell(max(0.0, shade) / (w * 0.145));
			float reflected = max(pressure, side);
			float edge_glint = bell((cap + 0.85 * unit) / (0.56 * unit + aa));
			col *= 1.0 - contact * 0.65;
			alpha += 0.13 * contact;
			float b = (p.y - height) / unit;
			float top_plane = 1.0 - smoothstep(-9.0, -7.5, b);
			vec3 ebony = vec3(0.015, 0.023, 0.049) + vec3(0.037, 0.063, 0.087) * top_plane * (0.33 + sky);
			ebony += glint * top_plane * (0.06 * silk + 0.086 * edge_glint);
			ebony += tint * (0.26 * bell((b + 9.3) * 0.63) + 0.085 * bell((b + 1.55) * 0.88));
			ebony += (tint * 0.19 + (voice.rgb * pressure + bounce) * 0.45) * edge_glint * (0.69 - 0.34 * dx / width);
			ebony += (voice.rgb * pressure + bounce) * (0.14 * t + 0.30 * bell((b + 9.0) * 0.45));
			if (daylight) {
				ebony += vec3(0.34, 0.42, 0.56) * top_plane * (0.14 + 0.095 * sky + 0.19 * edge_glint);
			}
			float mask = 1.0 - smoothstep(-aa, aa, cap);
			col = mix(col, ebony, mask);
			alpha = mix(alpha, 0.84 + 0.12 * reflected, mask);
		}

		COLOR = vec4(col, min(1.0, alpha) * opacity);
	}

	// When the two hands meet, the last glint lingers at the lip of the glass.
	if (resolve > 0.67) {
		float pulse = smoothstep(0.67, 0.86, resolve) * (1.0 - smoothstep(0.86, 1.0, resolve));
		vec2 q = (p - vec2(0.5 * keyboard.x, keyboard.y)) / unit;
		float halo = bell(length(q) / 46.0);
		float core = bell(length(q) / 11.0);
		float lens = bell(q.y / 1.52) * bell(q.x / 208.0);
		float star = bell(q.x / 1.78) * bell(q.y / 42.0);
		float glow = min(1.0, pulse * (0.56 * halo + 0.9 * lens + 0.81 * star + 0.88 * core));
		vec3 light_color = mix(finale, vec3(1.0, 0.99, 0.9), min(1.0, core + star + 0.42 * lens));
		COLOR.rgb = mix(COLOR.rgb, light_color, glow);
		COLOR.a += (1.0 - COLOR.a) * glow * opacity;
	}
}
