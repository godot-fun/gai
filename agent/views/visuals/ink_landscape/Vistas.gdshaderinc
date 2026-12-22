// Light belongs to the painted buildings, even when the scroll is resized.
vec4 high_lamps(vec4 ground, vec2 uv, float age) {
	if (age <= 0.0 || !night) {
		return ground;
	}
	float flame = 0.0;
	float flicker = 0.96 + 0.04 * sin(current * 2.17 + uv.x * 21.0);
	if (season == BAMBOO) {
		vec2 lamp = (uv - vec2(0.3724, 0.532)) * vec2(1.5, 0.79);
		float d = length(lamp);
		flame = 0.92 * (1.0 - smoothstep(0.006, 0.014, d));
		flame += 0.46 * (1.0 - smoothstep(0.0, 0.064, d));
	} else if (season == TEMPLE && uv.x > 0.46 && uv.x < 0.96 && uv.y > 0.37 && uv.y < 0.686) {
		vec2 wall = uv * 1254.0;
		flame = 0.68 * lattice(uv, wall - vec2(834.0, 760.0), vec2(18.0, 18.0));
		flame += 0.69 * lattice(uv, wall - vec2(967.0, 580.0), vec2(13.0, 13.0));
		flame += 0.73 * lattice(uv, wall - vec2(1019.0, 580.0), vec2(13.0, 13.0));
		flame += 0.41 * lattice(uv, wall - vec2(721.0, 624.0), vec2(15.0, 9.0));
		flame += 0.39 * lattice(uv, wall - vec2(1104.0, 630.0), vec2(16.0, 9.0));
	} else if (season == DESERT) {
		vec2 port = (uv - vec2(0.766, 0.436)) * vec2(3.0, 0.81);
		port.x = abs(port.x) - 0.012;
		flame = 0.78 * (1.0 - smoothstep(0.003, 0.008, length(port)));
		flame += 0.26 * (1.0 - smoothstep(0.002, 0.032, length(port)));
	} else if (season == SHU) {
		flame = 0.68 * lattice(uv, uv * 1254.0 - vec2(292.0, 596.0), vec2(9.0, 12.0));
	}
	return glaze(ground, vec3(1.0, 0.701, 0.325), flame * flicker * smoothstep(0.0, 0.78, age));
}

// Where there is no river, a completed answer stirs something close to
// the painted architecture. Each pulse starts and ends at zero intensity.
vec4 answer_light(vec4 ground, vec2 uv, float age, float cloud) {
	if (drop.z >= 1.0 || age < 0.0) {
		return ground;
	}
	float pulse = smoothstep(0.0, 0.154, drop.z) * (1.0 - smoothstep(0.16, 0.97, drop.z));
	float response = pulse * smoothstep(0.0, 0.57, age);
	if (season == DESERT) {
		float drift = uv.y - 0.837 - 0.015 * sin(13.71 * uv.x) + 0.043 * (cloud - 0.5);
		float sand = 1.0 - smoothstep(0.008, 0.081, abs(drift));
		float sweep = 1.0 - smoothstep(0.0, 0.37, abs(uv.x - (0.97 - drop.z * 0.83)));
		float grainy = noise(uv * vec2(14.0, 108.0) + vec2(3.91 * drop.z, 0.0));
		return glaze(ground, vec3(0.862, 0.593, 0.328), grainy * response * sand * sweep * 0.28);
	}
	vec2 center = vec2(0.3724, 0.532);
	vec2 ratio = vec2(1.49, 1.0);
	if (season == TEMPLE) {
		center = vec2(0.661, 0.417);
		ratio = vec2(1.0);
	} else if (season == SHU) {
		center = vec2(0.233, 0.475);
		ratio = vec2(1.0);
	} else if (season != BAMBOO) {
		return ground;
	}
	vec2 local = (uv - center) * ratio;
	float r = length(local);
	float lamp = 1.0 - smoothstep(0.0, 0.022 + 0.048 * drop.z, r);
	float wake = 1.0 - smoothstep(0.0, 0.049, abs(r - 0.218 * drop.z));
	float marks = 0.457 * lamp + 0.16 * wake * smoothstep(0.43, 0.86, cloud);
	vec3 colour = night ? vec3(1.0, 0.651, 0.28) : vec3(0.948, 0.502, 0.226);
	return glaze(ground, colour, response * marks);
}

// Beacon above the wall. Fresh smoke rises vertically. Higher curls arrive
// later, with a trace of the gust that crossed the tower a few seconds ago.
vec4 beacon(vec4 ground, vec2 uv, float age, float fibre) {
	float rise = (0.402 - uv.y) / 0.402;
	if (rise < 0.0) {
		if (uv.y > 0.624) {
			vec2 run = uv * vec2(12.0, 91.0);
			run.x += wind * 0.44 + 0.085 * run.y;
			float dust = smoothstep(0.53, 0.84, noise(run + 1.72 * noise(run * 0.37)));
			float loose = smoothstep(0.624, 0.924, uv.y) * (0.32 + breeze(uv)) * (0.39 + fibre);
			return glaze(ground, vec3(0.84, 0.566, 0.32), loose * dust * 0.21 * smoothstep(0.0, 0.51, age));
		}
		return ground;
	}
	if (uv.x < 0.67 || uv.x > 0.84 || rise > 1.0) {
		return ground;
	}
	float age_at_tip = wind - 4.26 * rise;
	float side = 0.768 - 0.036 * rise * rise * (1.0 + 0.71 * sin(0.73 * age_at_tip));
	side += 0.006 * rise * sin(1.37 * age_at_tip + rise * 14.2);
	float radius = 0.0019 + 0.016 * rise * rise;
	float eddy = wash_noise(vec2(uv.x * 117.0, age_at_tip * 1.37 - 4.3 * rise));
	float smoke = 1.0 - smoothstep(0.02, 1.83, abs((uv.x - side) / radius + 1.71 * (eddy - 0.5)));
	smoke *= smoothstep(0.02, 0.065, rise) * (1.0 - smoothstep(0.09, 0.904, rise));
	smoke *= (0.38 + eddy + 0.18 * fibre) * smoothstep(0.0, 1.0, age - 0.69 * rise);
	return glaze(ground, night ? vec3(0.844, 0.816, 0.748) : vec3(0.18, 0.134, 0.115), smoke * 0.58);
}

vec4 vista(vec4 ground, vec2 uv, float age, float cloud, float fibre) {
	if (age <= 0.0 || season <= WINTER || season == PLUM || season == MOON_RIVER || season == LOTUS) {
		return ground;
	}
	ground = high_lamps(ground, uv, age);
	ground = answer_light(ground, uv, age, cloud);
	if (season == DESERT) {
		return beacon(ground, uv, age, fibre);
	}
	if (season == TEMPLE || season == SHU || season == JADE) {
		// Ribbons blow through the deep cuts between two rock faces.
		float ledge = uv.y - (season == JADE ? 0.38 : 0.61) + 0.313 * (uv.x - 0.39);
		float pass = 1.0 - smoothstep(0.07, 0.42, abs(ledge));
		float mist = smoothstep(0.49, 0.87, cloud) * pass * (1.0 - smoothstep(0.24, 0.89, uv.x));
		mist *= smoothstep(-0.28, 0.21, uv.x) * smoothstep(0.0, 0.61, age);
		ground = glaze(ground, night ? vec3(0.439, 0.51, 0.575) : paper_colour.rgb, 0.55 * mist);
	}
	if (season == SHU || season == JADE) {
		bool shu = season == SHU;
		float y = uv.y - (shu ? 0.648 : 0.481);
		float x = uv.x - (shu ? 0.369 - y * 0.213 : 0.267 + 0.041 * y);
		if (abs(x) < 0.023 && y > 0.0 && y < 0.28) {
			float stream = noise(vec2(x * 529.0, sqrt(y) * 27.0 - current * 6.14));
			float channel = 1.0 - smoothstep(0.001, shu ? 0.011 : 0.009, abs(x));
			float spray = smoothstep(0.0, 0.053, y) * (1.0 - smoothstep(0.141, 0.28, y));
			ground = glaze(ground, vec3(0.95, 1.0, 1.0), channel * spray * stream * 0.62 * smoothstep(0.0, 0.4, age));
		}
	}
	return ground;
}
