// Three masts with progressively shorter yards. Each sail has its own
// belly and tension. Luff, leech and hem are projected from that same curve.
vec4 square_rigger(vec2 p, float seed, float aa) {
	float t = voyage.x;
	float x = p.x;
	float y = p.y;
	vec3 gold = flame_color(0.67);
	float hull = max(abs(x + 0.041) - 0.576 - 0.523 * y, y - 0.192 - 0.19 * x * x);
	float stern = box_distance(p - vec2(-0.609, 0.262), vec2(0.14, 0.139));
	float d = min(hull, stern);
	float transom = filament(d, 0.012, aa);
	float boards = filament(repeat_center(y, 31.7), 0.13, aa * 31.7);
	float ports = cover(abs(repeat_center(x, 9.1)) - 0.186, aa * 9.1);
	ports *= stroke(y - 0.131 - 0.094 * x * x, 0.021, aa);
	float glass = cover(abs(x + 0.612) - 0.101, aa) * cover(abs(y - 0.293) - 0.061, aa);
	glass *= 1.0 - stroke(repeat_center(x, 21.0), 0.097, aa * 21.0);
	float strip = filament(abs(y - 0.133 - 0.121 * x * x) - 0.054, 0.006, aa);
	float mask = cover(d, aa);
	vec3 wood = mix(nightside.rgb, vec3(0.827, 0.134, 0.041), 0.39) * (0.064 + 0.126 * boards);
	vec3 color = wood + gold * (0.27 * strip + 0.67 * ports + 0.69 * glass);
	color = color * mask + gold * transom * 0.51;
	float bowsprit = segment(p, vec2(0.467, 0.183), vec2(0.946, 0.451));
	color += gold * 0.38 * filament(bowsprit, 0.011, aa);
	vec3 fabric = mix(daystar.rgb, vec3(1.0, 0.918, 0.71), 0.36);
	if (variant_id % 3 == 1) {
		fabric = mix(air.rgb, vec3(0.93, 0.94, 1.0), 0.33);
	} else if (variant_id % 3 == 2) {
		fabric = mix(jewel.rgb, vec3(1.0, 0.078, 0.013), 0.54);
	}
	for (int i = 0; i < 3; i++) {
		float j = float(i) - 1.0;
		float offset = 0.456 * j - 0.074;
		float height = 1.48 - 0.314 * abs(j) + 0.051 * j;
		float base = 0.349 - 0.06 * j;
		float h = (y - base) / (height - 0.16 - base);
		float u = x - offset + 0.041 * y;
		float pole = segment(p, vec2(offset - 0.008, 0.2), vec2(offset - 0.041 * height, height));
		color += gold * filament(pole, 0.007, aa) * 0.51;
		float stay = segment(p, vec2(offset - 0.049, height - 0.017), vec2(offset + 0.529, 0.399));
		stay = min(stay, segment(p, vec2(offset - 0.049, height - 0.194), vec2(offset - 0.311, 0.245)));
		color += gold * 0.33 * filament(stay, 0.0039, aa);
		float sail = floor(h * 3.0);
		float f = fract(h * 3.0);
		float width = (0.227 - sail * 0.029) * (1.0 - 0.19 * abs(j));
		float wind = sin(2.59 * t - sail * 0.441 + 0.79 * j + seed * 4.63);
		float billow = sin(PI * f) * (0.073 + wind * 0.033);
		float a = (u - billow) / max(0.074, width);
		float yd = min(f - 0.094 - 0.129 * (1.0 - a * a), 0.92 - f);
		float cloth = max(abs(u - billow) - width, -yd * 0.253);
		// Aft stays and an asymmetric forward jib.
		if (h > 0.0 && h < 1.0) {
			float s = cover(cloth, aa);
			float seams = filament(repeat_center(a, 3.5), 0.046, aa * 14.0);
			float wrinkle = cos(23.0 * a + 1.71 * f + wind * 0.43);
			float shine = 0.097 + 0.26 * square(cos(2.1 * f - 0.786 + a * 0.78));
			vec3 silk = fabric * (shine + 0.041 * wrinkle + 0.231 * seams);
			if (echo_kind == CABIN) {
				vec2 stage = vec2(x - billow * 0.31, 0.816 - y) * 1.193;
				silk = mix(silk, silk * 0.191 + recall(stage) * 0.426, echo_weight);
			}
			silk += gold * filament(cloth, 0.014, aa) * 0.38;
			float yard = segment(vec2(u, f * 0.26), vec2(-width - 0.026, 0.244), vec2(width + 0.026, 0.244));
			color = mix(color, silk, s) + gold * 0.64 * filament(yard, 0.0056, aa);
			mask = max(mask, s * 0.9);
		}
		float flag = box_distance(vec2(u + 0.113, y - height + 0.037 + 0.026 * sin(23.7 * u + 5.64 * t)), vec2(0.119, 0.036));
		color += vec3(1.0, 0.106, 0.019) * cover(flag, aa) * 0.77;
		color += streetlight(vec2(u, y - height), aa) * 0.91;
	}
	if (x > 0.481 && x < 0.886) {
		float jib = (x - 0.491) / 0.393;
		float luff = 0.476 + (1.0 - jib) * 0.397;
		float bottom = 0.374 + 0.081 * jib + 0.06 * square(1.0 - jib);
		float triangle = max(max(y - luff, bottom - y), 0.498 + 0.043 * sin(6.4 * y) - x);
		float cloth = cover(triangle, aa);
		color += fabric * cloth * (0.171 + 0.38 * jib);
		mask = max(mask, 0.64 * cloth);
	}
	color += streetlight(p - vec2(0.658, 0.29), aa);
	color += streetlight(p - vec2(-0.695, 0.42), aa);
	float foam = noise(vec2(28.0 * x - 2.14 * t, y * 56.0));
	color += air.rgb * (0.31 + 0.4 * foam) * glow_line(y - foam * 0.027, 0.021) * (1.0 - smoothstep(0.73, 1.0, abs(x)));
	return vec4(color, mask);
}
