// Three communicating clocks. The breeze travels from the top right across
// the sail and reaches the water last. Keep this function in step with Breeze.at.
float breeze(vec2 uv) {
	float angle = wind + uv.x * 3.6 - uv.y * 2.5;
	float gust = smoothstep(0.08, 0.95, sin(angle * 0.72) + 0.24 * sin(angle * 1.61));
	float ordinary = 0.13 + 0.78 * gust + 0.069 * sin(angle * 2.73 + uv.y * 4.0) + 0.038 * sin(angle * 4.21);
	if (airflow.x < -8.0) {
		return ordinary * (1.0 - airflow.y);
	}
	float front_time = airflow.x + uv.x * 3.6 - uv.y * 2.5;
	float push = smoothstep(-0.83, 0.08, front_time) * (1.0 - smoothstep(0.24, 1.43, front_time));
	float rebound = max(0.0, front_time - 1.09);
	float ripple = sin(rebound * 5.13) * exp(-1.4 * rebound);
	return max(0.018, ordinary * 0.42 + 0.96 * push - 0.31 * ripple) * (1.0 - airflow.y);
}

// A stroke advances along a broken spine. The tangent determines where a
// bristle touches down. Distance from the spine determines when the wet wash
// reaches that fibre. At bends the earlier of the two arrivals wins.
float sweep(vec2 p, vec2 a, vec2 b, float start, float duration) {
	vec2 axis = b - a;
	float fraction = clamp(dot(p - a, axis) / max(0.0001, dot(axis, axis)), 0.0, 1.0);
	float offset = length(p - a - axis * fraction);
	return start + duration * fraction + 1.54 * offset;
}

float stroke(vec2 p, vec2 a, vec2 b, vec2 c, vec2 d) {
	float first = sweep(p, a, b, 0.0, 0.22);
	float second = sweep(p, b, c, 0.22, 0.31);
	float third = sweep(p, c, d, 0.53, 0.29);
	return min(first, min(second, third));
}

float woodcut(vec2 p, bool overhang) {
	if (season == BAMBOO) {
		float culm = stroke(p, vec2(0.81, 0.84), vec2(0.93, 0.48), vec2(0.92, 0.22), vec2(0.84, 0.0));
		float twig = stroke(p, vec2(0.8, 0.44), vec2(0.63, 0.245), vec2(0.35, 0.296), vec2(0.08, 0.53));
		return min(culm, 0.32 + twig);
	}
	if (season == LOTUS) {
		float stem = stroke(p, vec2(0.27, 0.92), vec2(0.215, 0.62), vec2(0.253, 0.4), vec2(0.34, 0.2));
		float bud = stroke(p, vec2(0.44, 0.67), vec2(0.57, 0.52), vec2(0.727, 0.47), vec2(0.76, 0.312));
		return min(stem, 0.51 + bud);
	}
	if (season == PLUM) {
		float trunk = stroke(p, vec2(0.99, 0.83), vec2(0.72, 0.68), vec2(0.87, 0.49), vec2(0.56, 0.292));
		float spur = stroke(p, vec2(0.65, 0.34), vec2(0.434, 0.34), vec2(0.246, 0.304), vec2(0.033, 0.49));
		return min(trunk, 0.64 + spur);
	}
	if (overhang || season == MOON_RIVER) {
		return stroke(p, vec2(0.0, 0.13), vec2(0.177, 0.035), vec2(0.54, 0.242), vec2(0.95, 0.37));
	}
	return stroke(p, vec2(0.09, 0.875), vec2(0.07, 0.49), vec2(0.359, 0.281), vec2(0.851, 0.25));
}

// A tall crop loses the leftmost bamboo. Touch the first visible culm.
vec2 bamboo_contact() {
	return vec2(0.12 - min(0.0, shore_rect.x) / max(0.001, shore_rect.z), 0.2);
}

// Order the ridges, shoreline and near brush independently. Once the original
// wash is dry, the costly spine work is skipped even as a new turn darkens it.
vec3 arrival(vec2 p, vec2 hill, vec2 bank_uv, vec2 tree, bool overhang, float fibre) {
	if (spread >= 3.8) {
		return vec3(4.0);
	}
	vec2 metres = p * vec2(extent.x / extent.y, 1.0);
	float d = wash_noise(metres * 8.9);
	float edge = (d - 0.5) * 0.51 + (fibre - 0.5) * 0.067;
	float tip = stroke(hill, vec2(0.145, 0.22), vec2(0.021, 0.57), vec2(0.238, 0.391), vec2(0.737, 0.753));
	float bank = stroke(bank_uv, vec2(0.73, 0.13), vec2(0.65, 0.47), vec2(0.81, 0.745), vec2(0.071, 0.83));
	if (season == DESERT) {
		bank = stroke(bank_uv, vec2(0.773, 0.427), vec2(0.681, 0.551), vec2(0.567, 0.792), vec2(0.104, 0.685));
	} else if (season == JADE) {
		bank = stroke(bank_uv, vec2(0.14, 0.47), vec2(0.41, 0.62), vec2(0.74, 0.411), vec2(0.964, 0.657));
	} else if (season == BAMBOO) {
		bank = stroke(bank_uv, bamboo_contact(), vec2(0.345, 0.424), vec2(0.324, 0.66), vec2(0.785, 0.831));
	}
	if (season == STUDY) {
		bank = stroke(bank_uv, vec2(0.73, 0.17), vec2(0.719, 0.63), vec2(0.51, 0.69), vec2(0.85, 0.86));
	} else if (season == HOME) {
		bank = stroke(bank_uv, vec2(0.824, 0.105), vec2(0.955, 0.374), vec2(0.68, 0.58), vec2(0.236, 0.913));
	} else if (season == REEDS) {
		bank = stroke(bank_uv, vec2(0.08, 0.87), vec2(0.19, 0.367), vec2(0.36, 0.634), vec2(0.8, 0.87));
	} else if (season == HARBOR) {
		bank = stroke(bank_uv, vec2(0.21, 0.11), vec2(0.28, 0.45), vec2(0.072, 0.64), vec2(0.94, 0.676));
	} else if (season == ISLE) {
		bank = stroke(bank_uv, vec2(0.384, 0.093), vec2(0.36, 0.43), vec2(0.517, 0.56), vec2(0.486, 0.784));
	}
	float start = season == DESERT || season == BAMBOO || season == JADE || season >= STUDY ? 0.38 : 0.92;
	float trunk = season == PLUM || season == LOTUS ? 0.73 : 1.47;
	vec3 path = vec3(0.366 + tip, start + bank, trunk + woodcut(tree, overhang));
	return spread + edge - min(path, vec3(2.965));
}

vec2 first_mark() {
	if (season >= STUDY) {
		vec2 nib = vec2(0.73, 0.13);
		if (season == STUDY) {
			nib.y = 0.17;
		} else if (season == HOME) {
			nib = vec2(0.824, 0.105);
		} else if (season == REEDS) {
			nib = vec2(0.08, 0.87);
		} else if (season == HARBOR) {
			nib = vec2(0.21, 0.11);
		} else if (season == ISLE) {
			nib = vec2(0.384, 0.093);
		}
		return clamp(shore_rect.xy + shore_rect.zw * nib, vec2(0.068, 0.083), vec2(0.942, 0.895));
	}
	if (season == DESERT) {
		return shore_rect.xy + shore_rect.zw * vec2(0.773, 0.427);
	}
	if (season == BAMBOO || season == JADE) {
		return shore_rect.xy + shore_rect.zw * (season == BAMBOO ? bamboo_contact() : vec2(0.14, 0.47));
	}
	return vec2(0.145, far_bank - 0.719 * far_height);
}

// Fall, impact and radial wicking in the first second. A small final bead
// withdraws to that same mark as the paper dries at the end of a run.
vec4 ink_drop(vec4 ground, vec2 p, float aspect, float fibre) {
	if (spread > 1.56 && drying < 0.51) {
		return ground;
	}
	bool final_drop = drying > 0.51;
	float time = final_drop ? 1.18 - 2.01 * (drying - 0.51) : spread;
	vec2 d = (p - first_mark()) * vec2(aspect, 1.0);
	d.y += 1.85 * pow(max(0.0, 0.286 - time), 1.6);
	if (dot(d, d) > 0.035) {
		return ground;
	}
	float contact = smoothstep(0.263, 0.382, time);
	float radius = (0.008 + 0.046 * smoothstep(0.27, 0.91, time)) * min(1.0, aspect);
	float grit = wash_noise(d * 78.0 + vec2(61.0));
	float edge = length(d * vec2(1.0, mix(0.63, 1.08, contact))) / radius;
	edge += contact * (0.67 * (grit - 0.5) + 0.061 * (fibre - 0.5));
	float core = 1.0 - smoothstep(0.52, 0.97, edge);
	float tide = 1.0 - smoothstep(0.0, 0.13, abs(edge - 0.91));
	float seep = 1.0 - smoothstep(0.76, 1.68, edge);
	float dots = 0.0;
	for (int i = 1; i < 7; i++) {
		float a = float(i) * 2.392;
		float distance = 0.06 + 0.042 * sin(a * 1.3);
		vec2 fleck = vec2(cos(a), 0.71 * sin(a)) * distance * contact;
		dots += 1.0 - smoothstep(0.00092, 0.0022 + 0.0023 * fract(a), length(d - fleck));
	}
	float mark = (core + 0.18 * tide + 0.33 * seep) * (1.0 - smoothstep(0.316, 1.03, time));
	mark += dots * contact * (1.0 - smoothstep(0.45, 1.54, time));
	vec3 pigment = night ? vec3(0.697, 0.79, 0.799) : vec3(0.027, 0.045, 0.042);
	return glaze(ground, pigment, mark * smoothstep(0.015, 0.162, time) * (0.74 + 0.26 * fibre));
}
