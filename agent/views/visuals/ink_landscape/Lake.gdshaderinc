// A finished reply disturbs the lake once. Radius grows outwards while
// neighbouring crests separate and dissipate.
uniform vec3 drop = vec3(0.0, 0.0, 1.0);

float rings(vec2 p, float aspect, float swell) {
	if (drop.z >= 1.0) {
		return 0.0;
	}
	vec2 v = (p - drop.xy) * vec2(aspect, 5.4);
	float radius = (0.016 + drop.z * 0.167) * min(1.0, aspect);
	float dist = length(v);
	float d = dist - radius + 0.0041 * (swell - 0.5);
	float spacing = radius * 0.23;
	if (d > 0.008 || d < -spacing - 0.008) {
		return 0.0;
	}
	// Foreshortening affects the width of a stroke as much as its shape.
	// Break it up where the crest meets the other waves.
	float broadside = abs(v.y) / max(0.0001, dist);
	float width = mix(0.0012, 0.0071, broadside);
	float stroke = 1.0 - smoothstep(0.0, width, abs(d));
	stroke += 0.53 * (1.0 - smoothstep(0.0, width * 0.86, abs(d + spacing)));
	float gaps = noise(v * vec2(78.0, 35.0) - drop.z * 0.9);
	stroke *= (0.39 + 0.61 * broadside) * smoothstep(0.06, 0.53, gaps);
	return stroke * smoothstep(0.0, 0.09, drop.z) * (1.0 - smoothstep(0.14, 1.0, drop.z));
}

// The water reflects a separate ray from each bank. As the viewing angle
// changes, longer ripples take increasingly displaced samples of the shore.
float bank(sampler2D plate, vec2 q, float foot, float depth, vec2 size, vec2 slope) {
	if (depth <= 0.0 || depth > 0.246 || q.x < 0.0 || q.x > 1.0) {
		return 0.0;
	}
	float distance_to_eye = smoothstep(0.0, 0.23, depth);
	// The bridge and its reflection nearly complete a circle close to shore.
	float ratio = season == SPRING ? 1.0 + 0.59 * distance_to_eye : 1.64;
	vec2 ray = vec2(q.x, foot - depth * ratio / size.y);
	ray += slope * vec2(0.035, season == SPRING ? 0.066 : 0.14) * (distance_to_eye + 0.033) / size;
	float ink = load_ink(plate, ray, (season == SPRING ? 1.42 : 2.2) + 1.55 * distance_to_eye);
	return ink * (1.0 - smoothstep(0.0, 0.246, depth)) * smoothstep(0.0, 0.008, depth);
}

vec4 lake(vec4 ground, vec2 p, float aspect, vec2 bank_uv, vec2 tree, float t, float fibre) {
	float depth = (p.y - far_bank) / (1.0 - far_bank);
	float x = p.x * aspect;
	float y = sqrt(depth + 0.16) * 98.0;
	float flow = current * (season == WINTER ? 0.28 : 0.62);
	float swell = noise(vec2(x * 9.0, y * 0.39 + flow));
	vec2 wave = vec2(x * 16.0 + swell * 1.9, y - flow + swell * 1.7);
	float crest = noise(wave);
	float chop = noise(wave * vec2(1.4, 2.6) + vec2(flow * 0.27, -flow * 0.3));
	float gust = breeze(p);
	vec2 slope = vec2(swell - 0.50, crest + 0.35 * chop - 0.675) * (0.76 + 0.61 * gust);
	slope = eddies(p, aspect, slope);
	float facets = smoothstep(0.18, 0.74, chop + 0.40 * slope.y);
	float reflection = 0.0;
	if (season != LOTUS && (season != WINTER || night)) {
		reflection = bank(shore, bank_uv, shore_foot, p.y - shore_line, shore_rect.zw, slope) * smoothstep(1.21, 1.96, t);
	}
	if (season <= WINTER || season == LOTUS) {
		reflection += bank(bough, tree, bough_foot, p.y - near_line, bough_rect.zw, slope) * smoothstep(1.35, 2.16, t);
	}
	vec3 tint = night ? vec3(0.61, 0.72, 0.77) : vec3(0.094, 0.156, 0.176);
	float reflection_body = (season == SPRING ? 0.27 : 0.07) + 0.36 * facets;
	ground = glaze(ground, tint, reflection * reflection_body * (night ? 0.71 : 1.0));

	// A broken path of light and sparse tapering horizontal brush marks.
	float water = smoothstep(0.0, 0.09, depth) * (1.0 - smoothstep(0.63, 1.05, depth)) * smoothstep(0.81, 1.82, t);
	float shoreline = mix(far_bank, shore_line, smoothstep(0.14, 0.42, bank_uv.x));
	if (night) {
		vec2 haze = (p - vec2(0.488, 0.795)) * vec2(aspect, 2.85);
		float light = 1.0 - smoothstep(0.0, 0.554, length(haze));
		light *= smoothstep(shoreline - 0.073, shoreline + 0.056, p.y);
		ground = glaze(ground, tint, (0.23 + 0.03 * crest + 0.065 * swell) * light * water);
	}
	water *= smoothstep(shoreline, shoreline + 0.016, p.y);
	float dist = abs((p.x - sun.x) * aspect + 0.026 * slope.x + 0.052 * depth * slope.y);
	float path = 1.0 - smoothstep(0.0, 0.038 + depth * 0.114, dist);
	float moon_brightness = night ? 0.043 + 0.957 * sqrt(max(0.0, 0.5 - 0.5 * terminator())) : 1.0;
	float reach = moon_brightness * eclipse();
	if (season == MOON_RIVER) {
		float rise = smoothstep(2.65, 25.5, page_time);
		reach *= 1.0 - smoothstep(0.013 + 0.331 * rise, 0.092 + rise * 0.34, p.y - far_bank);
		reach *= smoothstep(-0.044, 0.176, far_bank - sun.y);
	}
	if (vision == STARS && night) {
		vec2 ray = vec2(p.x + 0.017 * slope.x, 0.603 - 1.92 * (p.y - far_bank) + 0.051 * slope.y);
		float glitter = (0.144 + 0.803 * smoothstep(0.40, 0.69, crest)) * smoothstep(0.018, 0.064, p.y - far_bank);
		ground = milky_way(ground, ray, water * glitter, true);
	}
	if (season == LOTUS) {
		ground = riverbed(ground, p, aspect, depth, slope, water, fibre);
	}
	if (season == LOTUS || season == MOON_RIVER) {
		ground = broken_moon(ground, p, aspect, slope, reach, chop, water);
	}
	float glint = smoothstep(0.55, 0.81, chop) * smoothstep(0.43, 0.68, crest);
	if (night && (season == LOTUS || season == MOON_RIVER || season == AUTUMN)) {
		// Successively wider strips of broken light on the faces turned
		// towards the observer. The studio pass places the boat in front.
		float ribbon = (p.x - sun.x) * aspect + 0.083 * slope.x + depth * 0.062 * slope.y;
		float width = sun_radius * (0.41 + 1.26 * depth);
		float beam = 1.0 - smoothstep(0.19 * width, width, abs(ribbon));
		float shard = noise(wave * vec2(1.08, 2.96) + current * 0.16);
		float gleam = smoothstep(0.46, 0.84, shard + 0.42 * slope.y);
		float silver = beam * (0.059 + gleam * (0.31 + 0.43 * gust)) * (0.57 + 0.43 * chop);
		ground = glaze(ground, MOON, silver * water * skylight() * reach);
	}
	float sun_strength = orb_strength() * (season == WINTER ? 0.50 : 1.0);
	sun_strength *= reach;
	vec3 path_light = night ? MOON : CINNABAR;
	if (season == LOTUS || season == MOON_RIVER) {
		path_light = night ? vec3(0.87, 0.97, 0.94) : vec3(0.28, 0.543, 0.545);
	}
	ground = glaze(ground, path_light, (glint + 0.036) * water * path * skylight() * sun_strength * (night ? 0.76 : 0.44));
	if (night && (season == WINTER || season == SPRING)) {
		float beam = season == WINTER ? 0.718 : 0.682;
		float gap = abs(bank_uv.x - beam + slope.x * 0.046 + slope.y * depth * 0.081);
		float lantern = 1.0 - smoothstep(0.0, 0.051, gap);
		ground = glaze(ground, vec3(1.0, 0.728, 0.38), (glint + 0.04) * lantern * water * 0.52);
	}
	float patches = noise(vec2(x * 4.1, y * 0.105 - flow * 0.07));
	float ripple = smoothstep(0.57, 0.72, crest) * smoothstep(0.54, 0.74, chop);
	float fizz = smoothstep(0.47, 0.79, patches) * ripple * (0.63 + 0.37 * fibre);
	float circles = rings(season == AUTUMN ? vec2(1.0 - p.x, p.y) : p, aspect, swell) * (0.52 + 0.48 * chop);
	float quiet = season == WINTER ? 0.21 * (1.0 - airflow.y) : 0.80 + 0.38 * gust;
	return glaze(ground, tint, water * (quiet * (0.026 * patches + 0.37 * fizz) + 0.57 * circles));
}
