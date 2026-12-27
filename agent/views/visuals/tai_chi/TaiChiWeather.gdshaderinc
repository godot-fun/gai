// Weather is drawn into the negative space around the wheel. Every scene
// shares the same horizon, but has a different subject, light and motion.
vec4 landscape(vec4 base, vec2 uv, vec2 p, float wings, bool arriving, int mode, float phase_offset) {
	// Tall windows have room above and below the dial. Use the upper sky for
	// peaks, and anchor the fields and lotus to the lower bank.
	float aspect = viewport_size.x / viewport_size.y;
	float narrow = 1.0 - smoothstep(0.55, 1.08, aspect);
	float height = mix(1.0, 0.45 - 0.12 * aspect, narrow);
	if (mode == 4) {
		height = mix(1.0, 0.58, narrow);
	}
	float anchor = (mode == 5 || mode == 7) ? 1.0 : 0.0;
	uv.y = (uv.y - anchor) / height + anchor;
	if (uv.y < 0.0 || uv.y > 1.0) {
		return base;
	}
	float width = max(aspect / height, 1.02);
	float travel = phase_offset - 0.5;
	float left = uv.x * width;
	float right = (1.0 - uv.x) * width;
	// Keep a margin beyond the frame for the largest reflected wave. Fade
	// the inward edge of each scroll, even when it spans a narrow viewport.
	bool on_right = mode == 1 || mode == 2 || mode == 4 || mode == 6;
	vec2 st;
	vec3 shadow;
	vec3 light;
	vec3 detail = vec3(1.0, 0.66, 0.26);
	float waterline = 0.83;
	if (mode == 0) {
		st = vec2(left / 0.65 + 0.13, (uv.y - 0.18 + travel * 0.067) / 0.69);
		shadow = vec3(0.17, 0.31, 0.36);
		light = vec3(0.42, 0.90, 0.81);
	} else if (mode == 1) {
		st = vec2(0.98 - right / 0.74, (uv.y - 0.09 - travel * 0.02) / 0.79);
		shadow = vec3(0.08, 0.28, 0.53);
		light = vec3(0.45, 0.85, 0.96);
	} else if (mode == 2) {
		st = vec2(0.98 - right / 1.13, (uv.y - 0.13 + travel * 0.035) / 0.74);
		shadow = vec3(0.46, 0.09, 0.13);
		light = vec3(0.98, 0.47, 0.23);
		detail = vec3(1.0, 0.77, 0.36);
	} else if (mode == 3) {
		st = vec2(uv.x * 0.93 + 0.035 + travel * 0.026, (uv.y - 0.12) / 0.70);
		shadow = vec3(0.34, 0.44, 0.64);
		light = vec3(0.94, 0.96, 1.0);
	} else if (mode == 4) {
		st = vec2(1.0 - right / 0.675 - 0.016, uv.y * 0.96 + 0.022 + 0.02 * travel);
		shadow = vec3(0.08, 0.34, 0.22);
		light = vec3(0.61, 0.94, 0.62);
		waterline = 1.04;
	} else if (mode == 5) {
		st = vec2((left + 0.13 + 0.04 * travel) / 1.06, (uv.y - 0.23) / 0.64);
		shadow = vec3(0.33, 0.19, 0.06);
		light = vec3(0.99, 0.84, 0.43);
	} else if (mode == 6) {
		st = vec2(0.965 - right / 1.40 - travel * 0.025, (uv.y - 0.14) / 0.69);
		shadow = vec3(0.21, 0.15, 0.41);
		light = vec3(0.62, 0.67, 1.0);
		detail = vec3(1.0, 0.35, 0.16);
	} else {
		st = vec2((left + 0.035 - 0.034 * travel) / 0.87, (uv.y - 0.44) / 0.50);
		shadow = vec3(0.05, 0.35, 0.34);
		light = vec3(0.47, 0.86, 0.65);
		detail = vec3(1.0, 0.48, 0.53);
		waterline = 0.90;
	}
	float pool = max(0.0, uv.y - waterline);
	float mirror = smoothstep(0.0, 0.005, pool);
	if (pool > 0.0) {
		float wave = cloud_noise(vec2(p.x * 16.0, sqrt(pool) * 240.0 - elapsed * 1.9)) - 0.5;
		st.y -= pool * 3.15 + wave * 0.14 * smoothstep(0.0, 0.03, pool);
		st.x += 0.035 * wave;
	}
	if (st.x < 0.0 || st.y < 0.0 || st.x >= 1.0 || st.y >= 1.0) {
		return base;
	}
	float lod = 0.35 + mirror * 1.65;
	vec3 page = arriving ? textureLod(incoming, st, lod).rgb : textureLod(painting, st, lod).rgb;
	float edge = mode == 3 ? 1.0 : smoothstep(0.0, 0.12, on_right ? st.x : 1.0 - st.x);
	edge *= smoothstep(0.0, 0.025, st.y) * (1.0 - smoothstep(0.92, 1.0, st.y));
	float amount = clamp((1.0 - min(page.r, min(page.g, page.b)) - 0.017) * 1.57, 0.0, 1.0);
	float warm = clamp((page.r - min(page.g, page.b)) * 2.45, 0.0, 1.0);
	float relief = smoothstep(0.07, 0.93, page.g) * 0.81 + 0.16 * (1.0 - uv.y);
	vec3 pigment = mix(shadow, light, relief);
	pigment = mix(mix(vec3(0.052, 0.15, 0.16), shadow, 0.58), pigment, dark_theme);
	detail = mix(detail * vec3(0.83, 0.38, 0.32), detail, dark_theme);
	pigment = mix(pigment, detail, warm);
	float edge_y = mix(smoothstep(0.0, 0.1, uv.y), 1.0 - smoothstep(0.88, 1.0, uv.y), 1.0 - anchor);
	float density = max(amount, warm) * opacity * wings * edge * (1.0 - 0.72 * mirror) * mix(1.0, edge_y, narrow);
	return wash(base, pigment, density * mix(0.72, 0.94, dark_theme));
}


// Precipitation is anchored to moving cells. Flakes have parallax, rain has
// variable shutter length, and each cell has a soft margin on all four sides.
float precipitation(vec2 p, float rate, float scale, float slant, float stretch, float grain) {
	p.x += p.y * slant;
	vec2 grid = p * vec2(29.0, 29.0 / stretch) * scale;
	grid.y -= elapsed * rate;
	vec2 id = floor(grid);
	float z = paper_hash(id + grain);
	vec2 st = fract(grid) - vec2(0.22 + 0.56 * paper_hash(id + 5.0), 0.5);
	if (stretch < 2.0) {
		st.x += sin(id.y * 6.1 + elapsed * (1.2 + z)) * 0.093;
	}
	float d = length(st * vec2(1.0, mix(1.0, 0.47, smoothstep(1.0, 3.0, stretch))));
	return (1.0 - smoothstep(0.01, 0.022 + 0.081 * z, d)) * smoothstep(0.48, 1.0, z);
}


float rippling_pool(vec2 p, float t, float grain) {
	float radius = length(p);
	float swells = cloud_noise(p * vec2(7.0, 12.0) + vec2(t * 0.22, grain));
	float phase = radius * 57.0 - t * 3.15 + (swells - 0.5) * 6.4 * radius;
	float crest = 0.5 + 0.5 * cos(phase);
	float light = 0.5 + 0.5 * sin(phase * 2.0 + swells * 10.0);
	return (pow(crest, 16.0) * 0.75 + crest * crest * light * 0.36) * exp(-radius * 0.7);
}


vec4 element(vec4 base, vec2 uv, bool arriving, int mode, float phase_offset, vec3 tint, float grain) {
	float t = elapsed;
	vec2 p = (uv - vec2(0.5)) * viewport_size / min(viewport_size.x, viewport_size.y);
	float r = length(p);
	float wings = smoothstep(0.393, 0.55, r);
	float rim = smoothstep(0.175, 0.34, r) * (1.0 - smoothstep(0.5, 0.76, r));
	float sky = 1.0 - smoothstep(0.31, 0.79, uv.y);
	float energy = 0.0;
	float dust = 0.0;
	float washout = 0.0;
	vec3 gleam = mix(tint, vec3(1.0, 0.96, 0.84), 0.64);
	if (mode == 0) {
		// 乾: the upper cloud sea opens in shafts of dawn light.
		vec2 wind = vec2(t * 0.10, -0.105 * t);
		float bank = fbm(p * vec2(2.8, 9.0) + wind, grain);
		float cloud = fbm(p * vec2(4.0, 21.0) + bank * 0.78 - wind * 0.65, grain);
		float shafts = cloud_noise(vec2(uv.x * 23.0 + uv.y * 9.0 - 0.5 * t, t * 0.06));
		float crest = 1.0 - smoothstep(0.0, 0.03, abs(cloud - 0.56));
		float veil = 0.2 + 0.8 * exp(-abs(uv.y - 0.29 - 0.31 * p.x) * 4.1);
		washout = smoothstep(0.24, 0.85, cloud) * veil * 0.71 + 0.21 * shafts * sky;
		energy = (0.54 * crest * veil + 0.36 * pow(shafts, 3.0)) * sky;
	} else if (mode == 1) {
		// 坎: rain and concentric waves share the same center as the wheel.
		washout = 0.22 * sky + 0.16 * fbm(p * 5.0 + vec2(0.0, -t * 0.56), grain);
		energy = rippling_pool(p, t, grain) * (0.86 * rim + 0.21 * wings);
		dust = 0.55 * precipitation(p, 11.0, 1.86, 0.24, 3.55, grain) + 0.28 * precipitation(p, 8.3, 1.21, 0.23, 3.7, grain);
		gleam = vec3(0.48, 0.88, 1.0);
	} else if (mode == 2) {
		// 离: tongues of flame curl around the wheel, leaving an ember wake.
		vec2 flow = vec2(p.x * 4.7, p.y * 2.3 + t * 0.63);
		float plume = fbm(flow + grain, grain);
		float fire = fbm(flow * 2.1 + vec2(plume * 3.1, plume - t * 0.13), grain);
		float heat = smoothstep(0.78, 1.38, fire + plume * 0.42 + uv.y * 0.56);
		washout = 0.64 * heat;
		energy = pow(heat, 2.0) * 0.74 + 0.32 * smoothstep(0.51, 0.85, plume) * rim;
		dust = precipitation(p, -3.1, 0.93, -0.31, 1.1, grain) * 1.8;
		gleam = vec3(1.0, 0.70, 0.23);
	} else if (mode == 3) {
		// 艮: snow in two depth planes, with a low band of moving cloud.
		float clouds = cloud_noise(p * vec2(4.3, 14.0) - vec2(t * 0.17, 0.0));
		washout = 0.31 * exp(-abs(p.y + clouds * 0.12 - 0.14) * 6.7);
		energy = 0.13 * clouds;
		dust = precipitation(p, 1.7, 1.37, -0.3, 1.0, grain) + precipitation(p, 1.21, 0.64, -0.52, 1.0, grain) * 0.89;
		gleam = vec3(0.91, 0.99, 1.0);
	} else if (mode == 4) {
		float sway = 0.5 + 0.5 * sin(14.0 * p.y + 2.0 * p.x - t * 1.74);
		washout = 0.32 * fbm(p * vec2(2.2, 6.4) - vec2(t * 0.16, 0.0), grain);
		energy = 0.17 * sway * sway;
		gleam = vec3(0.67, 0.99, 0.69);
	} else if (mode == 5) {
		float contour = cloud_noise(vec2(p.x * 4.8 + t * 0.09, p.y * 3.0));
		float level = p.y * 41.0 + contour * 5.6;
		float terraces = pow(0.5 + 0.5 * cos(level), 14.0);
		energy = smoothstep(0.04, 0.42, p.y) * terraces * 0.57;
		washout = (0.27 + 0.17 * contour) * smoothstep(0.0, 0.68, uv.y);
		dust = precipitation(p, -1.1, 0.8, 0.74, 1.46, grain) * smoothstep(0.3, 0.9, uv.y);
		gleam = vec3(1.0, 0.86, 0.34);
	} else if (mode == 6) {
		float storm = fbm(p * vec2(4.8, 8.0) - vec2(t * 0.27, 0.15 * t), grain);
		washout = 0.52 * smoothstep(0.2, 0.76, storm) * sky;
		energy = 0.19 * smoothstep(0.44, 0.72, storm);
		dust = precipitation(p, 7.9, 1.24, 0.66, 3.8, grain) * 0.64;
		gleam = vec3(0.81, 0.73, 1.0);
	} else {
		float mist = cloud_noise(p * vec2(4.0, 16.0) - vec2(t * 0.12, 0.0));
		washout = 0.39 * exp(-abs(p.y + 0.1 * mist - 0.18) * 5.3);
		energy = 0.41 * rippling_pool(p * vec2(0.63, 2.1) - vec2(0.22, 0.68), t, grain) * smoothstep(0.1, 0.26, p.y);
		gleam = vec3(0.95, 1.0, 0.49);
	}
	float cover = opacity * (0.048 + 0.82 * wings + 0.29 * rim);
	vec3 shadow = mix(tint * 0.58, tint, dark_theme);
	base = wash(base, shadow, washout * cover * 0.74);
	base = landscape(base, uv, p, wings, arriving, mode, phase_offset);
	vec3 bright = mix(shadow, gleam, dark_theme);
	base = wash(base, bright, cover * clamp(energy * 0.56 + dust * 0.83, 0.0, 0.88));
	return base;
}
