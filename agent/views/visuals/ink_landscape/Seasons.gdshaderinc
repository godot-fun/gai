// "term" runs from the beginning of spring to major cold. Climate blends
// continuously across a boundary, while individual signs belong to a date.
vec4 seasonal_air(vec4 ground, vec2 p, float fog, float cloud) {
	float ready = smoothstep(0.61, 2.48, spread);
	float bank = 1.0 - smoothstep(0.031, 0.269, abs(p.y - far_bank + 0.137 + 0.11 * (cloud - 0.5)));
	float wet_air = climate.z * (0.21 + 0.79 * fog) * bank;
	float mist = season == SPRING && term == 4 ? 0.64 : 0.162;
	vec3 vapour = night ? vec3(0.534, 0.668, 0.694) : vec3(0.91, 0.935, 0.896);
	ground = glaze(ground, vapour, ready * wet_air * mist);
	if (season == SPRING && term == 2) {
		float bolt = smoothstep(6.92, 7.11, page_time) * (1.0 - smoothstep(7.11, 7.84, page_time));
		float slit = 1.0 - smoothstep(0.01, 0.313, abs(p.x - 0.307 + 0.081 * p.y));
		float shade = smoothstep(0.15, 0.64, cloud) * slit;
		ground = glaze(ground, night ? vec3(0.2, 0.318, 0.387) : vec3(0.427, 0.529, 0.584), 0.44 * shade * weather.z * ready);
		ground = glaze(ground, vec3(0.886, 0.943, 1.0), shade * bolt * 0.591);
	} else if (season == SUMMER && term == 9) {
		float heat = (1.0 - smoothstep(0.16, 0.61, length((p - sun) * vec2(1.37, 1.0)))) * (1.0 - fog);
		ground = glaze(ground, night ? vec3(0.381, 0.481, 0.554) : vec3(0.997, 0.743, 0.298), ready * heat * 0.112);
	} else if (season == WINTER && term == 21) {
		float ray = 1.0 - smoothstep(0.001, 0.221, abs(p.y - far_bank + 0.127 * (p.x - 0.617)));
		ground = glaze(ground, night ? vec3(0.538, 0.591, 0.689) : vec3(0.913, 0.629, 0.407), ray * (0.031 + 0.049 * cloud) * (1.0 - airflow.y) * ready);
	}
	return ground;
}

vec4 sunbreak(vec4 ground, vec2 p, float aspect, float cloud, float fibre) {
	if (airflow.w < 0.001 || (season != SPRING && season != STUDY && season != BAMBOO)) {
		return ground;
	}
	float x = (p.x - 0.44) * aspect + p.y * 0.556;
	float shaft = noise(vec2(x * 6.71 - 0.103 * wind, 11.268));
	float thin = noise(vec2(27.3 * x + wind * 0.026, 1.37));
	float slit = 1.0 - smoothstep(0.084, 0.46, abs(x - 0.36));
	float rise = smoothstep(0.073, 0.56, p.y) * (1.0 - smoothstep(0.38, 0.971, p.y));
	float sunbeam = rise * slit * (0.104 + 0.74 * shaft + 0.213 * thin);
	float pool = smoothstep(far_bank, far_bank + 0.127, p.y) * (1.0 - smoothstep(0.886, 1.0, p.y));
	float wave = noise(vec2(21.71 * p.x + cloud, p.y * 347.74 - 0.73 * current));
	float stripe = smoothstep(0.49, 0.887, wave - 0.15 * fibre) * pool;
	vec3 colour = night ? vec3(0.673, 0.796, 0.878) : vec3(1.0, 0.86, 0.546);
	float contrast = airflow.w * (1.0 - 0.67 * smoothstep(30.0, 36.0, page_time));
	return glaze(ground, colour, contrast * (0.27 * sunbeam + 0.529 * stripe * slit));
}

vec4 frost_edge(vec4 paint, vec2 p, vec2 tree, float fibre, float age) {
	if (season == AUTUMN && term == 17 && tree.y > 0.0 && tree.x > 0.0 && tree.x < 1.0 && tree.y < 0.55) {
		float rim = load_ink(bough, tree + vec2(0.0, 0.0059), 0.576) - load_ink(bough, tree, 1.06);
		float rime = smoothstep(0.042, 0.294, rim) * (0.51 + 0.49 * fibre);
		paint = glaze(paint, vec3(0.84, 0.91, 1.0), rime * 0.91 * smoothstep(0.0, 0.72, age));
	}
	if (season == WINTER && term == 22 && p.y > 0.81) {
		float surge = 0.924 + 0.058 * sin(p.x * 7.8 + 1.3) - 0.024 * sin(p.x * 27.61);
		float seam_y = p.y - surge + 0.029 * (noise(p * vec2(103.0, 6.4)) - 0.5);
		float rim = 1.0 - smoothstep(0.0006, 0.0041, abs(seam_y));
		float chip = smoothstep(-0.008, 0.0, seam_y) * (0.164 + 0.21 * fibre);
		vec3 ice = night ? vec3(0.76, 0.881, 0.987) : vec3(0.401, 0.649, 0.724);
		paint = glaze(paint, ice, (rim + chip) * 0.53 * smoothstep(0.0, 0.89, age) * (1.0 - airflow.y));
	}
	return paint;
}
