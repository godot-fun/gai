// Local coordinates keep the regolith and the ice fixed to the tidally locked globe.
// 0 Moon, 1 Io, 2 Europa, 3 Ganymede, 4 Callisto, 5 Enceladus.

// Short, curved segments overlay older fractures. The two bright ice walls
// part around the rusty seam and fade together below pixel resolution.
vec3 europa_ice(vec3 p, float ice, float drift, float grain) {
	vec3 q = p + vec3(0.043, -0.021, 0.038) * (ice - 0.5);
	vec3 bands = mat3(vec3(12.6, 19.2, -6.7), vec3(-9.9, -6.4, 18.7), vec3(5.4, -4.7, 9.2)) * q;
	bands += 2.6 * sin(5.4 * p.yzx + 6.2 * p.xyz) + 1.4 * sin(11.3 * p.zxy - 4.3 * p.yzx);
	bands += vec3(3.3, 0.65, 1.7) + (drift - 0.5) * 0.27;
	vec3 gaps = abs(sin(bands));
	gaps += 0.36 * smoothstep(vec3(0.21), vec3(0.87), sin(p.yzx * 7.8 + 1.7 * p.xzy));
	float d = min(gaps.x, min(gaps.y * 1.91, gaps.z * 1.28));
	float cover = 1.0 - smoothstep(0.15, 0.61, fwidth(d));
	float scar = 1.0 - smoothstep(0.017, 0.088, d);
	float walls = smoothstep(0.04, 0.085, d) - smoothstep(0.085, 0.15, d);
	float edge = 1.0 - smoothstep(0.09, 0.29, d);
	float fine = abs(sin(4.78 * bands.z + 2.26 * bands.y + 0.46 * grain));
	float threads = (1.0 - smoothstep(0.02, 0.16, fine)) * smoothstep(0.33, 0.64, ice);
	vec3 frost = mix(vec3(0.29, 0.50, 0.65), vec3(0.96, 0.94, 0.86), ice * 0.63 + 0.41 * grain);
	frost += (0.26 * walls - 0.13 * threads) * cover;
	return mix(frost, vec3(0.43, 0.19, 0.072), (0.66 * scar + 0.21 * edge) * cover) * (0.82 + 0.35 * drift);
}

vec3 moon_land(vec3 p, vec3 rock, float detail, out float heat) {
	heat = 0.0;
	vec3 w = p * p;
	float latitude = 0.34 * float(satellite_type);
	float ridges = surface(convection, p * 1.22 + 0.64 + latitude, w);
	float mist = surface(convection, p * 4.52 + ridges * 0.075, w);
	float grit = surface(convection, p * 14.1 + 0.83 * p.y + latitude, w);
	float basin = smoothstep(0.28, 0.67, ridges + (mist - 0.5) * 0.47);
	vec3 land = rock;
	if (satellite_type == 0) {
		land = mix(vec3(0.28, 0.31, 0.37), vec3(0.61, 0.62, 0.65), basin) * (0.66 + 0.44 * mist + 0.23 * grit);
		land += 0.11 * smoothstep(0.7, 0.98, grit + 0.09 * mist);
	} else if (satellite_type == 1) {
		// Sulfurous deposits, a darker chilled crust and incandescent fissures.
		vec3 sulfur = mix(vec3(0.60, 0.32, 0.11), vec3(0.89, 0.73, 0.35), basin);
		sulfur = mix(sulfur, vec3(0.95, 0.90, 0.62), smoothstep(0.54, 0.81, mist + 0.09 * grit));
		float lava = ridges + 0.24 * (mist - 0.5) + 0.076 * (grit - 0.5);
		float caldera = smoothstep(0.64, 0.72, lava);
		float crust = smoothstep(0.56, 0.66, lava) - caldera;
		sulfur = mix(sulfur, vec3(0.62, 0.15, 0.051), 0.63 * crust);
		land = sulfur * (0.73 + 0.43 * grit) * (1.0 - 0.92 * caldera);
		float seam = 1.0 - smoothstep(0.003, 0.021, abs(lava - 0.712));
		float hot = smoothstep(0.68, 0.81, grit + 0.16 * mist + 0.028 * sin(elapsed * 1.3 + 24.0 * lava));
		heat = detail * (0.62 * seam * smoothstep(0.38, 0.76, grit) + caldera * (0.14 + hot));
	} else if (satellite_type == 2) {
		land = europa_ice(p, basin, mist, grit);
	} else if (satellite_type == 3) {
		// Bright grooved ice cuts across older, darker blocks of terrain.
		float arc = 13.0 * dot(p, vec3(0.81, 0.55, -0.12)) + 1.13 * sin(p.z * 6.48 + 0.41 * ridges);
		float belt = 1.0 - smoothstep(0.12, 0.54, abs(sin(arc + 0.13 * mist)));
		float folds = sin(18.7 * arc + 1.9 * mist + 2.6 * ridges);
		vec3 ice = mix(vec3(0.35, 0.24, 0.20), vec3(0.79, 0.79, 0.77), basin);
		ice = mix(ice, vec3(0.61, 0.73, 0.80) * (1.0 + 0.19 * folds), 0.71 * belt);
		land = ice * (0.56 + 0.53 * grit + 0.23 * mist);
	} else if (satellite_type == 5) {
		float cap = polar_cap(p);
		float d = fault_distance(p) + 0.007 * (grit - 0.5);
		float cut = 1.0 - smoothstep(0.003, 0.017, d);
		float edge = 1.0 - smoothstep(0.01, 0.068, d);
		vec3 frost = mix(vec3(0.40, 0.65, 0.76), vec3(0.92, 0.98, 1.00), basin);
		float lane = 69.0 * (p.z - bend_fault(p.x)) + mist * 5.3;
		float shards = abs(sin(lane + 0.7 * sin(26.0 * p.x + grit * 3.0)));
		float ribs = smoothstep(0.44, 0.86, shards) * (1.0 - smoothstep(0.17, 1.2, fwidth(lane)));
		land = frost * (0.60 + 0.49 * mist + 0.22 * grit + 0.19 * ribs);
		land = mix(land, vec3(0.025, 0.24, 0.39), cap * (0.65 * cut + 0.31 * edge));
	} else {
		// Concentric scarps around two pale impact basins on dark Callisto.
		float radius = min(distance(p, vec3(0.08, -0.95, -0.30)), distance(p, vec3(-0.14, -0.88, 0.45)));
		radius += 0.034 * (mist - 0.5) + 0.015 * (grit - 0.5);
		float wall = pow(0.5 + 0.5 * cos(111.0 * radius + 2.0 * ridges), 6.0);
		float ejecta = 1.0 - smoothstep(0.01, 0.16, radius);
		ejecta += 0.35 * wall * (1.0 - smoothstep(0.13, 0.46, radius));
		float white = smoothstep(0.69, 0.91, grit + 0.20 * mist);
		land = mix(rock * vec3(0.42, 0.48, 0.56), vec3(0.84, 0.86, 0.92), min(1.0, white * 0.78 + ejecta));
	}
	if (satellite_type != 1 && satellite_type != 2) {
		float impact = relief_height(p);
		land *= clamp(1.0 + impact * 24.0, 0.70, 1.24);
	}
	return mix(rock, land, detail);
}
