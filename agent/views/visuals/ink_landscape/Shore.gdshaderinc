// A broken run of water inside the existing brush-white cleft. The falling
// filaments accelerate into the mist. They do not displace the cliff itself.
vec4 cascade(vec4 ground, vec2 p, float age) {
	if (p.x < 0.43 || p.x > 0.60 || p.y < 0.316 || p.y > 0.596 || age < 0.0) {
		return ground;
	}
	float y = p.y;
	float x = 0.574 - 0.026 * smoothstep(0.319, 0.355, y) - 0.018 * smoothstep(0.35, 0.426, y);
	x -= 0.043 * smoothstep(0.430, 0.475, y) + 0.019 * smoothstep(0.477, 0.577, y);
	float h = smoothstep(0.316, 0.364, y) * (1.0 - smoothstep(0.51, 0.59, y));
	float streak = noise(vec2((p.x - x) * 380.0, sqrt(y - 0.31) * 16.0 - current * 6.5));
	float channel = 1.0 - smoothstep(0.0, 0.014 + (y - 0.31) * 0.1, abs(p.x - x));
	float foam = smoothstep(0.5, 0.87, streak) * h * channel * smoothstep(0.0, 0.6, age);
	vec2 pool = (p - vec2(0.489, 0.555)) * vec2(12.6, 22.7);
	float spray = 1.0 - smoothstep(0.07, 0.88, length(pool));
	if (spray > 0.0) {
		float billow = wash_noise(pool * 2.72 + vec2(wind * 0.31, current * 1.13));
		foam += spray * billow * smoothstep(0.12, 0.73, age) * (night ? 0.70 : 0.56);
	}
	return glaze(ground, vec3(0.968, 0.99, 1.0), foam * (night ? 0.63 : 0.49));
}

// A thread of cooking smoke rises from behind the snow-covered roof.
// Old smoke is carried farther downwind. New smoke stays tied to the ridge.
vec4 hearth_smoke(vec4 ground, vec2 uv, float age) {
	if (uv.x < 0.37 || uv.x > 0.82 || uv.y < 0.0 || uv.y > 0.439 || age < 0.0) {
		return ground;
	}
	float rise = (0.439 - uv.y) / 0.439;
	float smoke_phase = wind * 0.81 - rise * 8.9;
	float eddy = noise(vec2(smoke_phase * 0.46, rise * 1.7 + 18.2)) - 0.5;
	float center = 0.722 - (0.098 + 0.134 * breeze(vec2(0.87, 0.31))) * rise * rise + rise * (0.038 * sin(smoke_phase) + 0.098 * eddy);
	float width = 0.0017 + rise * (0.034 + 0.033 * rise);
	float side = (uv.x - center) / width;
	if (abs(side) > 2.4) {
		return ground;
	}
	float strand = wash_noise(vec2(uv.x * 38.0 + eddy, smoke_phase * 1.33));
	float curl = side + 1.31 * (strand - 0.48);
	float body = 1.0 - smoothstep(0.0, 1.61, abs(curl));
	body *= smoothstep(0.0, 0.12, rise) * (1.0 - smoothstep(0.09, 0.94, rise));
	body *= smoothstep(0.28, 1.21, age - rise * 1.03) * (0.27 + strand);
	vec3 smoke = night ? vec3(0.85, 0.89, 0.90) : vec3(0.22, 0.29, 0.31);
	return glaze(ground, smoke, body * (night ? 0.42 : 0.30));
}


// At night the colour of bare paper is dark. Reserve reflected moonlight
// under the white snow and limewash so roof planes remain legible.
// Sampled from the bare, snow-covered crest in SnowRidge.png. A white
// mountaintop and an empty sky otherwise have exactly the same coverage.
const float CREST[36] = {
	217.0, 220.0, 218.0, 216.0, 202.0, 186.0, 152.0, 138.0, 142.0,
	139.0, 122.0, 114.0, 89.0, 80.0, 73.0, 76.0, 86.0, 114.0,
	137.0, 176.0, 194.0, 194.0, 179.0, 190.0, 255.0, 282.0, 271.0,
	278.0, 291.0, 311.0, 305.0, 320.0, 320.0, 337.0, 353.0, 378.0
};

vec4 snowcap(vec4 ground, vec2 uv, float age) {
	if (uv.x > 0.42 || uv.y < 0.06 || uv.y > 0.86 || age < 0.0) {
		return ground;
	}
	float t = clamp((uv.x - 0.003) / 0.012, 0.0, 34.99);
	float summit = mix(CREST[int(t)], CREST[int(t) + 1], fract(t)) / 724.0;
	float grainy = wash_noise(uv * vec2(55.0, 19.0));
	float depth = uv.y - summit + (grainy - 0.5) * 0.022;
	float snow = smoothstep(-0.004, 0.012, depth) * (1.0 - smoothstep(0.17, 0.52, depth));
	snow *= (0.12 + 0.30 * grainy) * (1.0 - smoothstep(0.20, 0.42, uv.x));
	return glaze(ground, vec3(0.77, 0.858, 0.90), snow * smoothstep(0.0, 0.6, age));
}

float snow_bank(vec2 p) {
	float crest = 841.0 - 240.0 * smoothstep(425.0, 1480.0, p.x);
	float foot = 846.0 - 110.0 * smoothstep(1150.0, 1536.0, p.x);
	float ledge = smoothstep(crest - 5.0, crest + 14.0, p.y) * (1.0 - smoothstep(foot - 42.0, foot, p.y));
	float light = 0.52 * ledge * smoothstep(446.0, 615.0, p.x);
	if (p.x > 940.0 && p.x < 1372.0) {
		float slope = 415.0 + (1251.0 - p.x) * 0.215 + max(0.0, 1042.0 - p.x) * 0.98;
		slope += max(0.0, p.x - 1251.0) * 1.102;
		float roof = max(slope + 13.0, 557.0 - (p.x - 958.0) * 0.136 - max(p.x - 1184.0, 0.0) * 1.49);
		float beam = smoothstep(slope - 4.0, slope + 5.0, p.y) * (1.0 - smoothstep(roof - 14.0, roof + 5.0, p.y));
		float wall = smoothstep(979.0, 1004.0, p.x) * (1.0 - smoothstep(1345.0, 1361.0, p.x));
		wall *= smoothstep(roof - 18.0, roof, p.y) * (1.0 - smoothstep(626.0, 654.0, p.y));
		light = max(light, 0.67 * beam + 0.24 * wall);
	}
	return light;
}

float village(vec2 p) {
	float wall = 564.0 - 86.0 * smoothstep(880.0, 1145.0, p.x);
	if (p.x > 1244.0) {
		wall = p.x < 1283.0 ? 433.0 : (p.x < 1324.0 ? 409.0 : 378.0);
		wall += 36.0 * step(1391.0, p.x) + 42.0 * step(1432.0, p.x);
	}
	float houses = smoothstep(888.0, 905.0, p.x) * smoothstep(wall - 3.0, wall + 4.0, p.y);
	houses *= 1.0 - smoothstep(628.0, 727.0, p.y);
	float arch = length((p - vec2(580.0, 751.0)) * vec2(0.94, 1.0));
	float stone = smoothstep(104.0, 114.0, arch) * (1.0 - smoothstep(134.0, 149.0, arch));
	return 0.52 * houses + 0.31 * stone * smoothstep(585.0, 622.0, p.y);
}

vec4 moonlit_paper(vec4 ground, vec2 uv, float age) {
	if (age < 0.0 || uv.x < 0.256 || uv.x > 1.0 || uv.y < 0.35 || uv.y > shore_foot) {
		return ground;
	}
	vec2 p = uv * vec2(1536.0, 1024.0);
	p.y += (noise(p * 0.047) - 0.5) * 9.0;
	float light = season == WINTER || season == PLUM ? snow_bank(p) : village(p);
	return glaze(ground, vec3(0.77, 0.852, 0.871), light * smoothstep(0.0, 0.58, age));
}

// Window positions are measured on the original plates. Read the painted
// lattice at each opening to keep its dark bars visible against the light.
float lattice(vec2 uv, vec2 point, vec2 half_size) {
	float d = max(abs(point.x) - half_size.x, abs(point.y) - half_size.y);
	if (d > 45.0) {
		return 0.0;
	}
	float grid = smoothstep(0.045, 0.61, textureLod(shore, uv, 0.0).r);
	float halo = 1.0 - smoothstep(-2.0, 42.0, d);
	return (0.09 + 0.84 * grid) * (1.0 - smoothstep(-1.5, 1.5, d)) + 0.21 * halo * halo;
}

// A lamp is raised, then someone passes behind the paper screen once.
// The shadow never crosses the dark mullions or the outer wall.
float lamplit_room(vec2 uv, vec2 point, vec2 half_size, float lit_at, float pace) {
	float lamp = smoothstep(lit_at, lit_at + 1.14, page_time);
	if (lamp < 0.001 || abs(point.x) > half_size.x + 45.0 || abs(point.y) > half_size.y + 45.0) {
		return 0.0;
	}
	vec2 q = point / half_size;
	q.x -= (page_time - pace) * 1.12;
	float head = length((q + vec2(0.0, 0.34)) * vec2(1.16, 1.0));
	float shoulder = length((q - vec2(0.0, 0.71)) * vec2(1.66, 0.71));
	float shape = 1.0 - smoothstep(0.18, 0.42, min(head, shoulder * 0.45));
	float shadow = shape * (1.0 - smoothstep(0.76, 1.0, max(abs(point.x / half_size.x), abs(q.y))));
	return lattice(uv, point, half_size) * lamp * (1.0 - 0.69 * shadow);
}

vec4 lamplight(vec4 ground, vec2 uv, float age) {
	if (age < 0.0 || uv.x < 0.53 || uv.x > 1.0 || uv.y < 0.08 || uv.y > 0.77) {
		return ground;
	}
	vec2 p = uv * vec2(1536.0, 1024.0);
	float flame = 0.0;
	if (season == SPRING) {
		flame = 0.74 * lamplit_room(uv, p - vec2(950.0, 622.0), vec2(23.0, 21.0), 2.43, 13.91);
		flame += 0.61 * lamplit_room(uv, p - vec2(1184.0, 588.0), vec2(31.0, 28.0), 5.16, 20.12);
		flame += 0.47 * lamplit_room(uv, p - vec2(1399.0, 552.0), vec2(20.0, 20.0), 7.52, 26.64);
		float lantern = length((p - vec2(1048.0, 600.0)) * vec2(1.0, 0.78));
		flame += 0.90 * (1.0 - smoothstep(6.0, 12.0, lantern)) + 0.30 * (1.0 - smoothstep(3.0, 46.0, lantern));
	} else if (season == SUMMER) {
		p = uv * 1254.0 - vec2(856.0, 796.0);
		vec2 bay = vec2(min(abs(p.x - 43.0), abs(p.x - 76.0)), p.y - 70.0);
		flame = 0.74 * (1.0 - smoothstep(2.0, 5.1, length(bay * vec2(1.27, 0.79))));
		flame += 0.52 * (1.0 - smoothstep(1.4, 4.0, length((p - vec2(61.0, 42.0)) * vec2(0.66, 1.16))));
		flame += 0.22 * (1.0 - smoothstep(0.0, 18.0, length(bay)));
	} else if (season == AUTUMN || season == MOON_RIVER) {
		if (p.y > 120.0 && p.y < 405.0) {
			float window_y = 146.5 + 46.4 * floor((p.y - 124.0) / 46.4);
			vec2 door = (p - vec2(1028.0, window_y)) * vec2(1.0, 0.73);
			flame = 0.81 * (1.0 - smoothstep(3.0, 7.0, length(door)));
			flame += 0.20 * (1.0 - smoothstep(2.0, 18.0, length(door)));
			float lit_at = 1.21 + (378.5 - window_y) * 0.0257;
			flame *= smoothstep(lit_at, lit_at + 0.87, page_time);
		}
	} else {
		flame = lamplit_room(uv, p - vec2(1059.0, 598.0), vec2(23.0, 26.0), 2.34, 6.13);
		flame += lamplit_room(uv, p - vec2(1147.0, 584.0), vec2(24.0, 23.0), 4.82, 24.28);
	}
	float flicker = 0.966 + 0.034 * sin(current * 2.48 + uv.x * 36.0);
	return glaze(ground, vec3(1.0, 0.742, 0.377), flame * flicker * smoothstep(0.0, 0.72, age));
}
