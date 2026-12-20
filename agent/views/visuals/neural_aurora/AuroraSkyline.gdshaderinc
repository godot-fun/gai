// Towers have two visible faces, stepped setbacks, service lights and a
// crown. Windows are evaluated in each building's own foreshortened grid.
vec4 skyscraper(vec2 p, float kind, float seed, float depth, vec2 aa) {
	float h = p.y;
	float x = p.x;
	vec3 neon = mix(air.rgb, jewel.rgb, smoothstep(0.26, 0.67, seed));
	vec3 heat = mix(neon, daystar.rgb, 0.83);
	if (variant_id == 3 || variant_id == 4) {
		neon = mix(vec3(0.01, 0.71, 1.0), vec3(1.0, 0.018, 0.25), seed);
	}
	float side = 0.25 + 0.55 * seed;
	float facet = abs(x - side);
	float y = h + facet * 0.022;
	float width = 0.836;
	float height = 0.86;
	if (kind < 1.0) {
		width *= 1.0 - 0.18 * floor(max(0.0, h - 0.52) * 11.0);
		height = 0.94;
	} else if (kind < 2.0) {
		height -= 0.16 * x;
	} else if (kind < 3.0) {
		width *= 1.0 - 0.18 * smoothstep(0.09, 0.47, h);
		height = 0.76;
	} else if (kind < 4.0) {
		height += 0.056 * sqrt(max(0.0, 1.0 - square(x / 0.83)));
	} else {
		width = 0.26 + 0.48 * square(1.0 - h) + 0.13 * cos(h * 14.3);
		width += 0.177 * smoothstep(0.611, 0.647, y) * (1.0 - smoothstep(0.734, 0.765, y));
	}
	float dist_x = abs(x) - width;
	float dx = aa.x + min(0.1, abs(dFdy(width)));
	float wall = cover(dist_x, dx) * cover(y - height, aa.y);
	float corner = x < side ? 1.0 : 0.42;
	float front = square(0.5 + 0.46 * sin(3.17 * x + seed * 7.1));
	vec3 stone = (0.014 + 0.051 * front) * mix(nightside.rgb, air.rgb, 0.34) * corner;
	vec2 count = vec2(floor(3.0 + 8.0 * seed), floor(17.0 + 19.0 * depth));
	if (kind >= 4.0) {
		count *= vec2(2.1, 1.64);
	}
	vec2 windows = vec2(x < side ? x : side + 2.11 * (x - side), y) * count;
	vec2 cell = floor(windows);
	float building = hash21(cell + seed * 45.8);
	float section = hash21(vec2(floor(y * 14.0), seed));
	float lit = smoothstep(0.36 - 0.19 * front, 0.76, building);
	float blink = 0.62 + 0.38 * smoothstep(-0.5, 0.38, cos(voyage.x * 1.43 + building * 37.1));
	vec2 pane = clamp((vec2(0.32, 0.23) - abs(fract(windows) - 0.5)) / max(vec2(0.013), aa * count) + 0.5, vec2(0.0), vec2(1.0));
	float blocks = smoothstep(0.8, 1.62, max(aa.x * count.x, aa.y * count.y));
	float window = mix(pane.x * pane.y, 0.24, blocks) * lit;
	float floors = stroke(repeat_center(y, 11.0), 0.046, aa.y * 11.0);
	float rail = 0.12 * floors * smoothstep(0.38, 0.8, section);
	vec3 windows_light = mix(neon, heat, building * section) * (0.74 * window * blink + rail);
	vec3 city = (stone + windows_light * corner) * wall;
	city += neon * (0.018 + 0.049 * (1.0 - depth) + 0.071 * exp(-4.57 * h)) * wall;
	float edge = filament(dist_x, 0.011, aa.x) * cover(y - height, aa.y);
	float rim = filament(y - height, 0.004, aa.y) * cover(dist_x, aa.x);
	float seam = filament(x - side, 0.018, aa.x) * wall;
	city += neon * (0.45 * edge + 0.73 * rim + 0.18 * seam);
	if (kind >= 4.0 || (kind >= 2.0 && kind < 3.0)) {
		float r = kind < 4.0 ? 0.852 : 0.713;
		vec2 crown = vec2(x, (h - r) * 16.0);
		float ring = length(crown);
		float rim_glow = filament(ring - 0.846, 0.026, aa.y * 14.0);
		rim_glow += 0.57 * filament(ring - 0.743, 0.022, aa.y * 14.0);
		city += mix(neon, vec3(0.77, 0.9, 1.0), 0.31) * rim_glow;
		float chase = length(crown - axis(voyage.x * 1.72 + seed) * 0.84);
		city += heat * glow_line(chase, 0.12);
	}
	if (kind < 1.0 || kind >= 2.0) {
		float antenna = filament(x, 0.027, aa.x) * cover(abs(y - 0.851) - 0.118, aa.y);
		float flash = 0.5 + 0.41 * sin(4.7 * voyage.x + seed * 36.4);
		city += neon * antenna * 0.46;
		city += vec3(1.0, 0.048, 0.01) * flash * glow_line(length(vec2(x * 0.14, y - 0.962)), 0.013);
	}
	if ((kind < 2.0 || kind >= 3.0) && seed > 0.16 && depth > 0.61) {
		vec2 screen = vec2(x + 0.29, (y - 0.306 - 0.236 * fract(seed * 42.17)) * (3.1 + 1.6 * seed));
		float panel = box_distance(screen, vec2(0.336, 0.416));
		float sign_mask = cover(panel, aa.x);
		float screen_uv = sin(34.0 * screen.y + seed * 42.0 + voyage.x * 4.3);
		float symbol = 0.46 * filament(abs(screen.x) + abs(screen.y) - 0.284, 0.034, aa.x);
		symbol += 0.49 * filament(length(screen) - 0.135, 0.033, aa.x);
		float glyph = fract(seed * 7.15);
		if (glyph < 0.34) {
			float chart = floor(screen.x * 12.7);
			float wave = 0.15 + 0.26 * square(sin(0.763 * chart + 2.6 * voyage.x + seed * 26.4));
			symbol = 0.47 * stroke(repeat_center(screen.x, 12.7), 0.29, aa.x * 12.7) * cover(abs(screen.y) - wave, aa.y);
		} else if (glyph < 0.69) {
			vec2 atom = turn(0.63 * voyage.x) * screen;
			float theta = atan(atom.y, atom.x + 0.00001);
			symbol = 0.57 * filament(length(atom) - 0.19 - 0.039 * sin(theta * 5.0), 0.031, aa.x);
			symbol += 0.41 * filament(length(atom), 0.052, aa.x);
		}
		vec3 sign_color = jewel.rgb * 0.081 + neon * (0.051 + 0.18 * square(screen_uv));
		sign_color += daystar.rgb * (symbol + 0.158 * filament(panel, 0.013, aa.x));
		city = mix(city, sign_color, sign_mask * wall * smoothstep(0.58, 0.81, depth) * (0.62 + 0.36 * sin(voyage.x * 1.38 + seed * 22.0)));
	}
	city += mix(air.rgb, jewel.rgb, 0.37) * (0.024 + 0.086 * (1.0 - h)) * (1.0 - depth) * wall;
	return vec4(city * mix(0.51, 1.34, depth), wall);
}

// Moving light trails share a vanishing point, with a separate chase
// speed on each lane. The occasional close vehicle eclipses the skyline.
vec4 viaduct(vec2 p, float seed, vec2 aa) {
	float x = p.x;
	float curve = 0.27 + 0.17 * sin(x * 4.11 - 0.22) + 0.11 * x;
	float y = p.y - curve;
	float mask = cover(abs(y) - 0.07, aa.y);
	float frame = stroke(repeat_center(x, 5.1), 0.047, aa.x * 5.1) * cover(y, aa.y);
	mask = max(mask, frame);
	vec3 core = nightside.rgb * 0.051 * mask;
	core += air.rgb * filament(y + 0.042, 0.013, aa.y) * 0.73;
	core += jewel.rgb * filament(y - 0.034, 0.017, aa.y) * 0.76;
	for (int i = 0; i < 3; i++) {
		float j = float(i);
		float offset = x * (3.72 - 0.584 * j) + (i == 1 ? 0.94 : -1.41) * voyage.x + seed * 79.0 + j * 2.4;
		float d = y - 0.092 - j * 0.037;
		float trail = filament(d, 0.012, aa.y) * exp(-11.4 * fract(offset));
		float head = filament(d, 0.018, aa.y) * filament(repeat_center(offset, 1.0), 0.018, aa.x);
		core += mix(daystar.rgb, vec3(1.0, 0.029, 0.071), 0.41 * j) * (0.74 * trail + head);
	}
	return vec4(core, mask);
}
