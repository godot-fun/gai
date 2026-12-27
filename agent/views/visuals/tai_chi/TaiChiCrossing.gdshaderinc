// Seven moving ink fronts, one per adjacent pair. Coordinates describe the
// time at which a particular point is overtaken by the incoming painting.
float front_time(vec2 uv, float u) {
	vec2 q = uv - 0.5;
	if (effect_mode == 0) {
		// Heavenly clouds curl away in the wind.
		return 1.0 - uv.x + 0.17 * sin(q.y * 8.2 - 2.7 * u) + q.y * 0.26;
	}
	if (effect_mode == 4) {
		// The first drops strike obliquely, following the bamboo.
		return uv.y - 0.34 * q.x + 0.09 * sin(q.x * 8.0 - u * 5.2);
	}
	if (effect_mode == 1) {
		// A serrated ice line climbs up out of the water.
		vec2 facets = abs(fract(vec2(q.x * 4.0 + 0.5, q.x * 9.0)) - 0.5);
		return 1.0 - uv.y + dot(facets - 0.25, vec2(0.39, 0.21)) - abs(q.x) * 0.18;
	}
	if (effect_mode == 3) {
		// Terraces draw the sun upwards in long, low steps.
		return 1.0 - uv.y + 0.19 * q.x + 0.046 * cos(uv.x * 11.0 + u);
	}
	if (effect_mode == 5) {
		// The storm breaks the field along a single, branching fault.
		return 1.0 - uv.x - 0.41 * q.y + 0.24 * (cloud_noise(vec2(uv.y * 8.2, 3.8)) - 0.5);
	}
	if (effect_mode == 6) {
		// Two tongues of fire leap up either side of the dial.
		return 1.0 - uv.y + 0.16 * cos(uv.x * 16.0 + 1.8 * u) - 0.14 * q.x;
	}
	// A stone enters the lotus pond and sends a widening ripple across it.
	return length((uv - vec2(0.125, 0.86)) * vec2(0.89, 0.72)) - 0.079;
}


vec4 changing_landscape(vec4 base, vec2 uv) {
	float side = min(viewport_size.x, viewport_size.y);
	vec2 p = (uv - 0.5) * viewport_size / side;
	float r = length(p);
	float u = crossing;
	float breath = sin(u * PI);
	float peak = breath * breath;
	float wings = smoothstep(0.36, 0.54, r);
	float fold = 0.0;
	float hairs = 0.0;
	float ridge = 0.0;
	float parallax = 0.0;
	float front = 0.0;
	float blend = 0.0;
	float force = 0.0;
	vec2 wind = vec2(0.0);
	if (u > 0.0) {
		vec2 stream = p * vec2(5.0, 8.0) + vec2(-u, u * 1.73);
		if (effect_mode == 6 || effect_mode == 4) {
			stream *= vec2(2.8, 0.45);
			stream.y += (effect_mode == 6 ? 1.82 : -2.25) * u;
		} else if (effect_mode == 3) {
			stream *= vec2(0.75, 1.62);
		}
		fold = fbm(stream, seed) - 0.47;
		hairs = cloud_noise(stream * 7.3 + 2.0 * fold) - 0.5;
		ridge = front_time(uv, u);
		parallax = 0.16 * fold + 0.025 * hairs;
		front = ridge + parallax - mix(-0.44, 1.44, u);
		blend = smoothstep(-0.19, 0.19, -front) * smoothstep(0.0, 0.14, u);
		// Even a deep fold at a corner must clear before the samplers swap.
		blend = mix(blend, 1.0, smoothstep(0.86, 1.0, u));
		force = exp(-abs(front) * 6.0) * peak * wings;
		wind = (vec2(fold, hairs * 0.25) - vec2(0.12, 0.24)) * force * 0.072;
	}

	// Run the weather code once on either bank. Only fragments inside
	// the mixing zone require two samples of the landscape and the sky.
	vec4 scene = vec4(0.0);
	int first = blend >= 1.0 ? 1 : 0;
	int last = blend > 0.0 ? 1 : 0;
	for (int i = first; i <= last; i++) {
		bool arriving = i == 1;
		vec2 q = uv + wind * (blend - float(i));
		vec4 ink = element(base, q, arriving, arriving ? incoming_mode : effect_mode,
			item_phase - float(i), arriving ? incoming_color.rgb : accent_color.rgb, arriving ? incoming_seed : seed);
		scene += ink * (arriving ? blend : 1.0 - blend);
	}
	if (u <= 0.0) {
		return scene;
	}
	base = scene;

	// Silk strands and gold leaf break off the edge of the advancing wash.
	vec3 source = mix(accent_color.rgb, incoming_color.rgb, blend);
	vec3 gold = mix(vec3(0.65, 0.21, 0.052), vec3(1.0, 0.75, 0.32), dark_theme);
	vec3 pearl = mix(vec3(0.092, 0.21, 0.24), vec3(1.0, 0.98, 0.86), dark_theme);
	vec3 dye = mix(source, pearl, mix(0.33, 0.57, dark_theme));
	float seam = front - parallax * 0.67;
	float thread = abs(seam);
	// The edge itself changes material. Ice is faceted, the summer storm
	// splits into a fork and the lake disperses the firelight into ripples.
	float mist = exp(-abs(front) * 9.0);
	float comb = 0.5 + 0.5 * cos(seam * 145.0 + fold * 14.0 + hairs);
	float thin = exp(-thread * 165.0) + 0.59 * exp(-abs(seam + 0.021 + 0.025 * fold) * 225.0);
	float leaf = star_dust((p + vec2(0.31 * u, -0.32 * u) + 0.029 * fold) * side, 13.0, 0.57, scroll_time);
	float curl = 2.0;
	float yaw = 5.3;
	if (effect_mode == 4) {
		float drops = precipitation(p, 9.1, 1.37, 0.34, 6.1, seed);
		dye = mix(dye, incoming_color.rgb, 0.32);
		comb *= 0.61;
		thin *= 0.45;
		thin += drops * 2.8;
		leaf *= 0.37;
		yaw = 6.8;
	} else if (effect_mode == 1) {
		vec2 shard = abs(fract(vec2(p.x * 12.0, p.y * 14.0 - 2.0 * u)) - 0.5);
		float planes = smoothstep(0.0, 0.066, shard.x - 0.6 * shard.y);
		dye = mix(dye, pearl, 0.46);
		gold = mix(gold, dye, 0.86);
		comb = mix(0.37, comb, 0.48);
		thin += 0.51 * planes * (0.62 + fold);
		curl = 6.0;
		yaw = 1.38;
	} else if (effect_mode == 3) {
		float shelf = 0.5 + 0.5 * sin(95.0 * (ridge - u * 0.32) + 2.7 * fold);
		comb = 0.62 * shelf + 0.38 * comb;
		thin += 0.51 * pow(shelf, 6.0);
		dye = mix(gold, pearl, 0.37);
		yaw = 2.1;
	} else if (effect_mode == 5) {
		float split = 0.073 * (cloud_noise(vec2(0.7, uv.y * 34.0)) - 0.5) + 0.018 * hairs;
		float fork = abs(seam + split);
		thin = exp(-fork * 205.0) * 2.45 + exp(-fork * 36.0) * 0.85;
		thin += exp(-abs(seam - split * 2.0 - 0.055 * sin(uv.y * 14.0)) * 182.0);
		comb *= 0.21;
		gold = mix(pearl, incoming_color.rgb, 0.25);
		dye = incoming_color.rgb;
		curl = 3.0;
		yaw = 3.8;
	} else if (effect_mode == 6) {
		float tongues = smoothstep(-0.25, 0.27, fold + hairs * 0.4);
		dye = mix(incoming_color.rgb, gold, tongues);
		thin = 0.45 * thin + pow(tongues, 2.0) * 0.59;
		comb *= 0.73;
		leaf += precipitation(p, -4.2, 0.71, -0.15, 2.2, seed) * 1.5;
		curl = 4.0;
		yaw = 2.9;
	} else if (effect_mode == 2) {
		float crests = 0.5 + 0.5 * cos(ridge * 128.0 + 0.85 * fold - 62.0 * u);
		comb = 0.38 * comb + 0.62 * crests;
		thin = thin * 0.57 + pow(crests, 11.0) * 0.46;
		yaw = 3.51;
	}
	base = wash(base, source, force * (0.33 + 0.45 * fold));
	base = wash(base, dye, force * (pow(max(0.0, comb), 5.0) * 0.65 + 0.24 * mist));
	base = wash(base, mix(gold, pearl, clamp(hairs + 0.41, 0.0, 1.0)), force * (thin + 2.6 * leaf));

	// The two streamers unwind from a single knot. Their radius follows
	// the moving glint around the dial, continuing the stroke into the wings.
	float turn = atan(p.y, p.x + 0.00001) + seed * 0.83 - u * yaw;
	float phi = turn + r * (2.4 + 6.0 / curl) + 0.26 * fold;
	float coil = r - 0.32 - (0.11 + 0.12 / curl) * sin(curl * phi) - 0.13 * (u - 0.5);
	float band = exp(-abs(coil) * 28.0);
	float silk = pow(0.5 + 0.5 * cos(coil * 306.0 + 5.0 * sin(phi * 4.0 + u * 2.0)), 6.0);
	float flow = 0.5 + 0.5 * cos(phi);
	vec3 strand = mix(dye, gold, smoothstep(0.13, 0.87, flow));
	float art = smoothstep(0.11, 0.17, r) * (1.0 - 0.71 * exp(-abs(r - 0.35) * 13.0));
	float shine = exp(-abs(coil) * 275.0) + band * (0.46 + silk);
	base = wash(base, strand, peak * art * shine * (0.61 + fold * 0.55));
	float circle = exp(-abs(r - 0.194 - 0.025 * cos(phi * 2.0)) * 80.0);
	base = wash(base, mix(dye, gold, 0.26), peak * circle * 0.27);
	return base;
}
