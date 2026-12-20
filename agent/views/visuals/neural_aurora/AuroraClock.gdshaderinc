// The twelve numerals are engraved from three strokes. Coordinates follow
// the moving face, including the curvature and foreshortening of the rim.
float engraving(vec2 p, float digit, float aa) {
	if (abs(p.y) > 0.071 || abs(p.x) > 0.139) { return 0.0; }
	int value = int(digit + 0.5);
	bool ten = value >= 9;
	bool five = value >= 4 && value < 9;
	bool before = value == 4 || value == 9;
	int ones = before ? 1 : (ten ? value - 10 : (five ? value - 5 : value));
	float d = 1.0;
	float h = 0.043;
	float offset = (before ? 1.0 : -1.0) * float(ones) * 0.019;
	if (ten || five) {
		vec2 q = vec2(abs(p.x - offset), p.y);
		d = segment(q, vec2(0.034, -h), vec2(0.0, five ? h : 0.0));
		if (ten) {
			d = min(d, segment(q, vec2(0.034, h), vec2(0.0)));
		}
	}
	float start = ten || five ? (before ? -0.044 : 0.044) : 0.0;
	for (int i = 0; i < 3; i++) {
		if (i >= ones) { break; }
		float x = start + (float(i) - 0.5 * float(ones - 1)) * 0.037;
		d = min(d, segment(p, vec2(x, -h), vec2(x, h)));
	}
	return stroke(d, 0.007, aa);
}

vec4 gear(vec2 p, float teeth, float motion, float aa, vec3 brass) {
	float r = length(p);
	if (r > 1.09) { return vec4(0.0); }
	float a = bearing(p);
	float angle = a + motion;
	float flute = abs(repeat_center(angle / TAU, teeth));
	float tooth = smoothstep(0.191, 0.37, flute);
	float boundary = r - 1.0 + 0.116 * tooth;
	float hub = r - 0.26;
	float bar = abs(sin(angle * 4.0) * r);
	float slots = min(0.722 - r, min(hub, bar - 0.157));
	float d = max(boundary, slots);
	float mask = cover(d, aa);
	float shine = 0.29 + 0.64 * square(cos(1.571 * a - 1.041));
	float lathe = 0.63 + 0.37 * square(sin(r * 132.71));
	vec3 metal = mix(BRONZE * 0.149, brass * 0.37, shine) * lathe;
	metal += brass * (0.48 * filament(d, 0.0171, aa) + 0.481 * filament(r - 0.817, 0.014, aa));
	metal += IVORY * (0.64 * filament(hub, 0.021, aa) + 0.271 * filament(bar - 0.103, 0.016, aa));
	metal = mix(metal, INK_BLUE, cover(r - 0.177, aa));
	metal += air.rgb * 0.663 * filament(r - 0.123, 0.023, aa);
	metal += point_light(p, 0.141) * 0.571;
	return vec4(metal * mask, mask);
}

vec4 pointer_hand(vec2 p, float angle, float len, float width, float aa) {
	vec2 q = turn(-angle) * p;
	float x = q.x / len;
	float d = abs(q.y) - width * (0.43 + 0.47 * square(1.0 - x));
	d = max(d, max(-0.173 - x, x - 1.0) * len);
	float cap = length(vec2(q.x - 0.68 * len, q.y)) - width * 1.7;
	float mask = cover(min(d, cap), aa);
	vec3 light = mix(IVORY, BRONZE, smoothstep(-0.014, 0.011, q.y)) * 0.647;
	light += IVORY * 0.53 * filament(min(d, cap), 0.0031, aa);
	light = mix(light, jewel.rgb * 0.42, cover(cap + width * 0.54, aa));
	return vec4(light * mask, mask);
}

vec4 clockwork(vec2 world, float px) {
	float t = voyage.x;
	float scale = 0.404 + 0.021 * sin(1.39 * t) + 0.021 * track();
	vec2 p = instrument(world / scale, 0.196 * sin(t * 0.61), 0.39 * cos(0.79 * t + voyage.z * TAU));
	float aa = px / scale;
	float r = length(p);
	float a = bearing(p);
	float speed = 0.173 * t;
	float orbit = 0.21 * sin(t * 0.81) + 0.086 * t;
	float shine = 0.37 + 0.63 * pow(abs(cos(a - t * 0.36)), 4.0);
	vec3 alloy = mix(BRONZE, IVORY, 0.169 + 0.69 * shine);
	if (variant_id == 1 || variant_id == 4) {
		alloy = mix(air.rgb, vec3(0.87, 0.96, 1.0), shine);
	}
	float ring = cover(abs(r - 0.897) - 0.117, aa);
	vec4 layer = vec4(INK_BLUE * ring, ring * 0.961);
	float sky = cover(r - 0.817, aa);
	layer += vec4((INK_BLUE + air.rgb * 0.021) * sky, 0.71 * sky);
	float count = 4.0 + float(variant_id);
	float hub = variant_id < 4 ? 0.286 : 0.371;
	float satellite = variant_id < 4 ? 0.243 : 0.18;
	float step_angle = TAU / count;
	if (r < 0.816) {
		// Sun, planet and outer train. The tooth counts determine spin.
		vec2 q = sector(p, count, orbit);
		vec2 sub = q - vec2(hub + satellite * 0.919, 0.0);
		vec4 planet = gear(sub / satellite, 18.0, -2.0 * speed, aa / satellite, alloy);
		layer = over(planet, layer);
		layer = over(gear(p / hub, 36.0, speed + orbit, aa / hub, alloy), layer);
		vec2 small = sector(p, count, orbit + 0.5 * step_angle);
		small -= vec2(0.681, 0.0);
		layer = over(gear(small / 0.116, 12.0, 3.0 * speed, aa / 0.116, alloy), layer);
		float chain = filament(r - 0.443, 0.0036, aa) + 0.51 * filament(r - 0.648, 0.0041, aa);
		layer.rgb += air.rgb * 0.44 * chain;
	}
	float minutes = abs(repeat_center(a / TAU, 60.0));
	float fine = filament(minutes, 0.083, aa * 9.6) * cover(abs(r - 0.97) - 0.023, aa);
	float markings = filament(r - 1.011, 0.0061, aa) + 0.67 * filament(r - 0.941, 0.0046, aa);
	markings += 0.83 * filament(r - 0.813, 0.0046, aa) + 0.61 * filament(r - 0.783, 0.0061, aa);
	markings += filament(r - 1.037 + 0.014 * cos(72.0 * a + 1.74 * t), 0.0036, aa) * 0.41;
	layer.rgb += alloy * (0.554 * markings + 0.64 * fine);
	float digit = mod(floor((a + 0.5 * PI) * 12.0 / TAU + 0.5) + 11.0, 12.0) + 1.0;
	vec2 label = turn(-digit * TAU / 12.0) * p + vec2(0.0, 0.881);
	float numerals = engraving(label, digit, aa);
	layer.rgb += mix(alloy, IVORY, 0.52) * 0.92 * numerals;
	// Jewelled bearings on the outside, each orbiting at a different rate.
	vec2 pivot = sector(p, 12.0, 0.0) - vec2(1.029, 0.0);
	float jewel_radius = length(pivot);
	layer.rgb += alloy * filament(jewel_radius - 0.046, 0.006, aa) * 0.961;
	layer.rgb += mix(air.rgb, jewel.rgb, 0.5 + 0.5 * sin(5.0 * a + t)) * exp(-jewel_radius * 51.7) * 1.43;
	float epoch = 2.0 * voyage.z;
	layer = over(pointer_hand(p, -2.67 + epoch + speed * 0.31, 0.521, 0.037, aa), layer);
	layer = over(pointer_hand(p, -1.09 + epoch + speed * 2.41, 0.773, 0.024, aa), layer);
	float seconds = 0.5 * PI + 1.09 * t + 0.076 * sin(5.7 * t);
	layer = over(pointer_hand(p, seconds, 0.946, 0.009, aa), layer);
	layer.rgb += point_light(p - axis(seconds) * 0.946, 0.136);
	layer.rgb += IVORY * filament(r - 0.067, 0.012, aa) + point_light(p, 0.171);
	return layer;
}
