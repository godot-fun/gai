shader_type canvas_item;
render_mode unshaded;

// One strip for the entire keyboard. Alpha in each voice carries its envelope.
// The first white key is A0. Black keys follow A, C, D, F and G.
uniform vec4 voices[52];
uniform vec4 black_voices[52];
uniform float rake;
uniform float bias[7];
uniform float cap_height;
uniform float cap_width;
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
	return i >= 0 && i < 51 && bias[max(0, i) % 7] < 1.0;
}

void fragment() {
	float opacity = COLOR.a;
	float w = keyboard.x / 52.0;
	vec2 p = UV * vec2(keyboard.x, keyboard.y + skirt);
	float t = p.y / keyboard.y;
	// The slight rake disappears at the strike line. Lane centres at
	// the lip remain exact at every resolution.
	float lane = 26.0 + (p.x / w - 26.0) * (1.0 + rake * max(0.0, 1.0 - t));
	int key = clamp(int(floor(lane)), 0, 51);
	float x = fract(lane) - 0.5;
	float unit = clamp(w / 24.0, 0.55, 2.70);
	float aa = max(0.52, fwidth(p.x) * 0.58);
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
	vec3 silver = mix(vec3(0.42, 0.63, 1.0), accent, 0.23);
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
		float bevel = min(1.90 * unit, w * 0.105);
		float edge = round_tip(vec2(x * w, p.y - bottom * 0.5), vec2(w * 0.5 - 0.39 * unit, bottom * 0.5), bevel);
		float cover = 1.0 - smoothstep(-aa, aa, edge);
		float shine = bell((edge + unit * 0.72) / (0.28 * unit + aa));
		float groove = bell((edge + unit * 1.66) / (0.55 * unit + aa));
		float slope = 0.5 + 0.5 * cos(3.0 * x);
		float foot = 1.0 + y / (6.7 * unit);
		// Deep cut at the front, a hairline reflection above it and a separate lit facet below.
		float cut = smoothstep(-0.23, -0.03, foot);
		float rim = bell((foot + 0.12) * 9.5);
		float front = bell((foot - 0.66) * 3.4);
		float softbox = bell((t - 0.84 + 0.095 * sin(along * 1.65) + 0.012 * x) * 8.2);
		float sky = bell((t + 0.065 * cos(along * 2.0) - 0.28) * 4.5);
		// A column of clear crystal over a dark blue soundboard. A warm
		// reflected horizon separates the clear upper half from the foot.
		float high = 0.5 + 0.5 * cos(3.3 * along - 1.2 + 0.3 * sin(clock * 0.51));
		float angle = 0.66 + 0.038 * sin(along * 2.23) - 0.017 * x;
		float lit = smoothstep(0.46, 0.916, t);
		vec3 mineral = mix(vec3(0.26, 0.46, 0.78), vec3(0.59, 0.74, 0.93), high);
		vec3 body = vec3(0.026, 0.046, 0.114) + mineral * (0.096 + 0.14 * t + 0.63 * lit);
		body += vec3(0.68, 0.84, 1.0) * (0.036 * sky + 0.08 * slope + 0.12 * softbox);
		body += tint * (0.23 * bell((t - angle) * 24.0) + 0.091 * bell((t - angle + 0.04) * 82.0));
		body *= 0.72 + 0.28 * smoothstep(0.06, 0.53, t);
		// A moving softbox crosses the polished facets at a shallow angle.
		float window = 0.58 + 0.32 * sin(along * 1.55 + 0.9) + 0.07 * cos(along * 3.5 + clock * 0.28);
		float silk = bell((t - window + x * 0.035) * 18.0);
		float facet = bell((t - window + x * 0.035 + 0.046) * 68.0);
		vec3 glint = mix(vec3(0.74, 0.87, 1.0), gold, 0.45 + 0.39 * cos(along));
		body += glint * (0.21 * silk + 0.12 * facet + 0.56 * silk * shine);
		if (daylight) {
			// Ivory under a cool skylight, with a warm reflection on the lower lip.
			vec3 ivory = mix(vec3(0.47, 0.55, 0.71), vec3(1.0, 0.96, 0.86), 0.14 + 0.77 * t);
			body = ivory + 0.036 * slope + 0.047 * softbox - 0.044 * sky;
			body += vec3(0.82, 0.93, 1.0) * (0.084 * silk + 0.054 * facet);
			body += vec3(0.08, 0.11, 0.14) * front;
		}
		body *= 1.0 - cut * (0.67 - 0.24 * front) - 0.36 * groove;
		vec3 brass = daylight ? vec3(0.65, 0.38, 0.11) : vec3(1.0, 0.79, 0.44);
		// Bronze pin stripe inset in the two facets of the front lip.
		float inlay = bell((foot - 0.24) * 13.6) + 0.49 * bell((foot - 0.77) * 15.2);
		body = mix(body, brass, inlay * (0.43 + 0.40 * high));
		if (key % 7 == 2 && w >= 15.0) {
			vec2 mark = vec2(x, (t - 0.703) * keyboard.y / w);
			float star = abs(mark.x) + 0.65 * abs(mark.y);
			float diamond = bell((star - 0.084) * w / (0.38 * unit + aa));
			body = mix(body, brass, min(1.0, diamond + 0.67 * bell(star * 16.0)));
		}
		body += (daylight ? vec3(0.19) : tint * 0.38) * (shine * (0.72 - x) + 0.67 * rim);
		body += bounce * pow(2.0 * abs(x), 3.0) * (0.42 * t);
		// Diffuse the strike up through the glass, then reflect its core in the front bevel.
		float filament = bell(x * 4.1);
		float glow = (0.32 + 0.55 * t + 0.32 * filament) * light;
		body = mix(body, key_light, min(glow, 1.0) * (daylight ? 0.96 : 0.78));
		body += light * (0.25 * filament * t + 0.40 * shine + 0.9 * rim + 0.50 * front) * mix(key_light, vec3(1.0), 0.68);
		float ripple = bell((t - 1.62 * pressure + 0.53) * 18.0);
		body += mix(key_light, vec3(1.0), 0.53) * (ripple * pressure * 0.68 + inlay * light * 0.59);
		float glass = (daylight ? 0.77 : 0.61) + t * 0.14 + shine * 0.16 + cut * 0.21 + rim * 0.25;
		glass = mix(glass, 0.93, light);
		vec3 gap = daylight ? vec3(0.12, 0.16, 0.24) : vec3(0.015, 0.024, 0.044);
		vec3 col = mix(gap, body, cover);
		float alpha = mix(daylight ? 0.38 : 0.78, glass, cover);

		// The nearest seam owns the ebony cap, its undercut and its soft contact shadow.
		int seam = int(floor(lane + 0.5)) - 1;
		if (has_black(seam)) {
			vec4 upper = black_voices[seam];
			float dx = (lane - float(seam + 1) - bias[seam % 7]) * w;
			float width = cap_width * w;
			float height = keyboard.y * cap_height - 2.1 * unit * upper.a;
			float radius = min(1.7 * unit, width * 0.39);
			vec2 q = vec2(dx, p.y - 0.5 * height);
			float cap = round_tip(q, vec2(width, 0.5 * height), radius);
			float shade = round_tip(q - vec2(1.0, 3.8) * unit, vec2(width, 0.5 * height), radius);
			float contact = bell(max(0.0, shade) / (w * 0.145));
			float reflected = max(pressure, side);
			float edge_glint = bell((cap + 0.74 * unit) / (0.29 * unit + aa));
			col *= 1.0 - contact * 0.65;
			alpha += 0.13 * contact;
			float b = (p.y - height) / unit;
			float top_plane = 1.0 - smoothstep(-10.0, -8.7, b);
			float inset = bell((abs(dx) - width * 0.74) / (unit * 0.57 + aa));
			float cut_edge = bell((b + 10.0) * 0.80);
			float reflection = bell((dx / width + 0.61) * 8.1) * top_plane;
			vec3 ebony = vec3(0.015, 0.023, 0.049) + vec3(0.037, 0.063, 0.087) * top_plane * (0.33 + sky);
			ebony += glint * top_plane * (0.12 * silk + 0.072 * edge_glint + 0.15 * reflection * (0.56 + sky));
			ebony += (brass * 0.37 + tint * 0.41) * (cut_edge * (0.98 - dx / width * 0.34) + inset * 0.16 * top_plane);
			ebony += vec3(0.10, 0.16, 0.28) * bell((b + 6.7) * 0.44) * (0.66 + high);
			ebony += tint * (0.11 * bell((b + 10.3) * 0.48) + 0.082 * bell((b + 1.55) * 0.88));
			ebony += (tint * 0.19 + (voice.rgb * pressure + bounce) * 0.45) * edge_glint * (0.69 - 0.34 * dx / width);
			ebony += (voice.rgb * pressure + bounce) * (0.14 * t + 0.30 * bell((b + 9.0) * 0.45));
			if (daylight) {
				ebony += vec3(0.34, 0.42, 0.56) * top_plane * (0.14 + 0.095 * sky + 0.19 * edge_glint);
			}
			float glow_cap = 0.23 + 0.50 * t + 0.28 * bell(dx * 2.0 / width);
			ebony = mix(ebony, upper.rgb, upper.a * glow_cap);
			ebony += (0.43 * edge_glint + 0.83 * cut_edge) * upper.a;
			col += 0.42 * upper.rgb * upper.a * bell(dx / w) * bell((p.y - height) / w);
			float mask = 1.0 - smoothstep(-aa, aa, cap);
			col = mix(col, ebony, mask);
			alpha = mix(alpha, 0.961 + 0.035 * reflected, mask);
		}

		float ends = smoothstep(-0.026, 0.016, min(lane, 52.0 - lane));
		COLOR = vec4(mix(gap, col, ends), min(1.0, alpha) * opacity);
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
