// Pool the light in the valleys, leaving the upper paper and the open
// channel between the two banks untouched. This also silhouettes the pine.
float valley_light(vec2 p, float cloud) {
	float height = 0.52 + 0.062 * sin(3.1 * p.x) + 0.18 * (0.5 - cloud);
	float width = 0.235 + 0.136 * smoothstep(0.1, 0.44, abs(p.x - 0.47));
	float band = 1.0 - smoothstep(0.0, width, abs(p.y - height));
	float bank = smoothstep(0.05, 0.49, abs(p.x - 0.48));
	float light = band * (0.47 + 0.45 * bank) * (0.43 + cloud * 0.73);
	if (season == DESERT || season == JADE || season == LOTUS) {
		light *= 0.41;
	} else if (season == SHU || season == TEMPLE) {
		light *= 0.71 + 0.61 * p.y;
	}
	return light * (1.0 - smoothstep(0.67, 0.83, p.y));
}

// The sky clears over the old bank before another sun emerges from the mist.
float skylight() {
	if (passage_kind == SUNSET_PASS) {
		return 1.0;
	}
	if (passage_kind == MIRROR_PASS) {
		return outgoing ? 1.0 - smoothstep(0.51, 0.75, passage) : smoothstep(0.711, 0.92, passage);
	}
	return outgoing ? 1.0 - smoothstep(0.26, 0.472, passage) : smoothstep(0.494, 0.718, passage);
}

float orb_strength() {
	if (season == STUDY || season == BAMBOO || season == SHU || (season == WINTER && !night)) {
		return 0.0;
	}
	if (season == HARBOR || season == HOME) {
		return night ? 0.91 : 0.28;
	}
	if (season == ORCHID || season == ISLE) {
		return night ? 1.0 : 0.53;
	}
	if (season == SPRING) {
		return night ? 0.73 - 0.34 * weather.z : 0.0;
	}
	if (season == LOTUS) {
		return night ? 0.97 : 0.88;
	}
	if (season == PLUM || season == TEMPLE) {
		return night ? 0.90 : 0.34;
	}
	if (season == SUMMER || season == JADE) {
		return night ? 1.0 : 0.44 + 0.29 * weather.y;
	}
	return 1.0;
}

// Elongation controls the illuminated fraction and the waxing side.
float terminator() {
	return cos(phase * 6.2831853);
}

float starlight(vec2 xy, float cloud) {
	if (!night || (season != DESERT && season != ISLE && season != HARBOR && vision != STARS) || xy.y > 0.65) {
		return 0.0;
	}
	vec2 grid = xy * 19.0;
	vec2 cell = floor(grid);
	float size = grain(cell + 348.61);
	if (size < 0.76) {
		return 0.0;
	}
	vec2 local = fract(grid) - (0.12 + 0.76 * vec2(grain(cell + 3.0), grain(cell + 513.0)));
	float radius = (0.009 + 0.020 * (size - 0.76) * 4.1) * clamp(970.0 / extent.y, 0.61, 1.8);
	float core = 1.0 - smoothstep(0.0, radius, length(local));
	core += 0.18 * (1.0 - smoothstep(0.0, 2.13 * radius, length(local)));
	float pulse = 0.43 + 0.19 * sin(wind * (0.86 + fract(size * 31.0)) + size * 343.0);
	return core * pulse * (1.0 - smoothstep(0.08, 0.65, xy.y)) * (1.0 - 0.62 * cloud);
}

vec4 sky(vec2 p, float aspect, float fibre, float cloud, float age) {
	vec2 q = (p - sun) * vec2(aspect, 1.0);
	float radius = sun_radius;
	float d = length(q) / radius;
	float veil = smoothstep(0.51, 0.77, cloud) * smoothstep(-0.3, 0.8, q.y / radius);
	float haze = smoothstep(0.57, 0.87, cloud) * (1.0 - smoothstep(0.03, 0.21, abs(p.y - 0.26)));
	float light = smoothstep(-0.21, 0.43, age) * skylight();
	if (season == MOON_RIVER) {
		light *= 1.0 - smoothstep(far_bank - 0.042, far_bank, p.y);
	}
	float sky_age = light;
	light *= eclipse();
	vec4 ground = glaze(vec4(0.0), night ? vec3(0.66, 0.76, 0.80) : vec3(0.33, 0.39, 0.43), haze * 0.10 * light);
	if (night && d > 1.13 && (season == DESERT || season == ISLE || season == HARBOR || vision == STARS)) {
		ground = glaze(ground, MOON, sky_age * starlight(p * vec2(aspect, 1.0), cloud));
	}
	if (night && vision == STARS) {
		float passing = smoothstep(11.0, 15.9, page_time) * (1.0 - smoothstep(16.1, 20.53, page_time));
		float dark = 1.0 - smoothstep(0.021, 0.409, abs(p.y - sun.y + 0.27 * (cloud - 0.49)));
		ground = glaze(ground, vec3(0.049, 0.087, 0.121), sky_age * dark * cloud * passing);
		ground = milky_way(ground, p, sky_age * (1.0 - 0.49 * veil), false);
	}
	float mist_y = (p.y - 0.51 + 0.122 * (cloud - 0.5)) * 4.1;
	float mist = exp(-mist_y * mist_y);
	if (!night) {
		vec3 sky_tint = mix(vec3(0.548, 0.626, 0.64), vec3(0.868, 0.478, 0.264), weather.y);
		float temper = 0.052 * (0.42 + weather.x + weather.y) + 0.053 * weather.z;
		if (season == AUTUMN || season == DESERT || season == REEDS) {
			sky_tint = vec3(0.91, 0.482, 0.231);
			temper += 0.103;
		}
		if (season != WINTER) {
			ground = glaze(ground, sky_tint, temper * mist * smoothstep(0.3, 1.5, spread));
		}
	}
	if (d < 2.6 && orb_strength() > 0.0) {
		float tone = wash_noise(q * 78.0);
		float rim = d + (1.0 - smoothstep(-0.25, 0.46, age)) * (0.69 + 0.19 * tone);
		rim += (tone - 0.5) * 0.030 + (fibre - 0.5) * 0.02;
		float feather = 1.7 / (radius * extent.y);
		float disc = 1.0 - smoothstep(1.0 - feather, 1.0 + feather, rim);
		float corona = (1.0 - smoothstep(0.89, 2.6, rim)) * (night ? 0.088 : 0.037);
		if (night && terminator() > -0.99) {
			vec2 direction = normalize(vec2(phase <= 0.5 ? 1.0 : -1.0, season == DESERT ? 0.97 : 0.365));
			float side = dot(q / radius, vec2(-direction.y, direction.x));
			float curve = terminator() * sqrt(max(0.0, 1.0 - side * side));
			float facing = dot(q / radius, direction) - curve + 0.021 * (tone - 0.5);
			float lit = smoothstep(-feather - 0.009, feather + 0.009, facing);
			disc *= 0.023 + 0.977 * lit;
			corona *= 0.55 + 0.27 * lit;
		}
		float density = 0.85 + 0.14 * tone + 0.08 * (fibre - 0.5) - 0.55 * veil;
		vec3 colour = night ? MOON : mix(CINNABAR, vec3(0.91, 0.366, 0.194), tone);
		if (season == SPRING) {
			colour = night ? vec3(0.95, 0.956, 0.85) : vec3(0.876, 0.414, 0.31);
			density *= 0.72 - 0.23 * veil;
		} else if ((season == AUTUMN || season == DESERT || season == REEDS) && !night) {
			colour = mix(CINNABAR, vec3(1.0, 0.615, 0.208), clamp(0.42 - 0.49 * q.y / radius, 0.0, 1.0));
		} else if (season == WINTER || season == PLUM) {
			colour = night ? vec3(0.857, 0.937, 1.0) : vec3(0.74, 0.285, 0.244);
			density *= 0.78;
		}
		if (season == LOTUS || season == MOON_RIVER) {
			colour = night ? vec3(0.992, 0.966, 0.839) : vec3(1.0, 0.976, 0.878);
			float shadow = smoothstep(0.48, 0.92, tone) * smoothstep(0.03, 0.81, d);
			density = 0.912 - 0.182 * shadow - 0.36 * veil;
			if (!night) {
				ground = glaze(ground, vec3(0.337, 0.456, 0.45), (1.0 - smoothstep(0.85, 2.41, rim)) * 0.24 * light);
			}
		}
		ground = glaze(ground, colour, (disc * density + corona) * light * orb_strength());
	}
	return ground;
}
