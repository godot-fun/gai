// Shared optical response for the close-up model and its lighter companions.
// Filtering the barbs in screen space keeps small, rapidly moving wings calm.
float ribs(float x) {
	float width = fwidth(x);
	return sin(x) * (1.0 - smoothstep(1.6, 4.4, width));
}

vec3 body_paint(vec3 coat, vec3 snow, vec2 local) {
	float angle = atan(abs(rest.y), rest.z - 0.043 * smoothstep(0.08, 0.21, rest.x));
	float bib = smoothstep(1.52, 2.20, angle) * smoothstep(-0.319, 0.130, rest.x);
	float tones = 0.5 + 0.5 * ribs(73.0 * angle + 32.0 * rest.x);
	float crown = smoothstep(0.15, 0.22, rest.x) * (1.0 - smoothstep(0.39, 1.74, angle));
	vec3 color = mix(coat, twilight * 0.59, crown) * (0.66 + 0.25 * tones);
	color = mix(color, snow, bib * (0.49 + 0.12 * tones));
	if (part == CONTOUR) {
		float hair = ribs(1.93 * serial + 31.6 * local.x + 14.7 * abs(local.y));
		float rim = smoothstep(0.78, 1.0, local.x);
		float fleck = 0.5 + 0.5 * sin(serial * 2.3147);
		color *= (0.63 + 0.32 * fleck + 0.29 * local.x - 0.14 * abs(local.y) + 0.12 * hair);
		color = mix(color, snow, rim * (0.05 + 0.52 * pow(fleck, 7.0)));
	}
	float cheek = rest.z - 0.057 - (rest.x - 0.26) * 0.198;
	float brow = smoothstep(0.146, 0.236, rest.x) * smoothstep(0.034, 0.065, abs(rest.y));
	color = mix(color, vec3(0.024, 0.046, 0.103), brow * (1.0 - smoothstep(0.012, 0.035, abs(cheek))));
	color += vec3(0.82, 0.76, 0.51) * brow * (1.0 - smoothstep(0.0, 0.009, abs(cheek - 0.031)));
	float collar = 1.0 - smoothstep(0.0, 0.034, abs(rest.x - 0.129 + rest.z * 0.31));
	return mix(color, vec3(0.99, 0.69, 0.28), collar * (0.51 + 0.41 * tones) * (1.0 - bib));
}

vec3 feathers(vec3 coat, vec3 snow, vec3 gold, vec2 feather) {
	float t = feather.x;
	float v = abs(feather.y);
	float tone = 0.5 + 0.5 * sin(serial * 3.421 + 0.48);
	float edge = smoothstep(0.41, 0.99, t);
	float barb = t + (0.105 - 0.034 * t) * v + 0.036 * v * v;
	float fibres = ribs(barb * (part == COVERT ? 113.0 : 271.0) + serial);
	float rachis = 1.0 - smoothstep(0.011, 0.049 + fwidth(v), v);
	float margin = smoothstep(0.67, 0.99, v);
	vec3 base = mix(coat, twilight * vec3(0.59, 0.54, 0.85), 0.86 * t);
	base *= mix(vec3(0.41, 0.58, 0.76), vec3(1.07, 0.96, 1.02), edge);
	base *= 0.41 + 0.36 * tone + 0.31 * (1.0 - v) + 0.141 * fibres;
	// The shaft curves more sharply near the tip. A few separated barbs
	// interrupt the specular sheen along the trailing edge.
	float break_at = 0.61 + 0.28 * tone;
	float slit = 1.0 - smoothstep(0.0, 0.007 + fwidth(barb), abs(barb - break_at));
	base *= 1.0 - 0.53 * slit * smoothstep(0.18, 0.85, v);
	float terminal = smoothstep(0.82 + 0.076 * tone, 1.0, t);
	float subterminal = 1.0 - smoothstep(0.0, 0.026, abs(t - 0.788 - 0.046 * v - 0.016 * tone));
	float sheen = 0.17 + 0.63 * smoothstep(0.26, 0.96, t);
	if (part == UNDER) {
		base = mix(base, snow, 0.09 + 0.19 * tone);
		base *= 0.74 + 0.25 * (1.0 - v) + 0.10 * fibres;
		terminal *= 0.44;
		subterminal *= 0.23;
	}
	if (part == COVERT) {
		float scallop = smoothstep(0.52 + 0.12 * v, 0.9, t);
		base = mix(base, plume, (0.21 + 0.44 * tone) * (0.52 + 0.48 * scallop));
		base *= 0.55 + 0.28 * (1.0 - v) + 0.26 * t + 0.13 * fibres;
		terminal *= 0.29 + 0.72 * pow(tone, 2.6);
		if (serial >= 61.0) {
			base = mix(base, twilight * 0.29, 0.74);
			terminal = smoothstep(0.74, 0.98, t);
		}
		sheen *= 0.48;
		subterminal *= 0.25;
	}
	if (part == REMEX && serial < 11.0) {
		base = mix(base, gold, 0.31 * rachis * edge);
	}
	if (part == TAIL) {
		base = mix(base, plume, tone * 0.48);
		terminal *= smoothstep(1.0, 4.0, serial);
	}
	base = mix(base, snow, 0.14 * rachis + 0.26 * margin * sheen + 0.21 * subterminal);
	return mix(base, gold, terminal * (0.44 + tone * 0.54) + sheen * 0.19 * rachis);
}

void fragment() {
#ifdef CLOSE_PASS
	vec3 eye_ray = VIEW;
#else
	vec3 eye_ray = normalize(sight);
#endif
	vec3 n = normalize(NORMAL);
	n = dot(n, eye_ray) > 0.0 ? n : -n;
	vec3 key = normalize(light_dir);
	vec3 half_vector = normalize(eye_ray + key);
	vec3 gold = vec3(1.0, 0.696, 0.267);
	vec3 snow = vec3(0.91, 0.987, 1.0);
	float edge = 1.0 - clamp(dot(n, eye_ray), 0.0, 1.0);
	float sweep = 0.5 + 0.5 * cos(7.2 * edge + 1.64 * n.y - 1.83 * n.x + 4.91 * rest.x + 3.14 * abs(rest.y));
	float light = dot(n, key);
	vec3 coat = mix(twilight * vec3(0.49, 0.52, 0.81), plume * 1.05, smoothstep(0.16, 0.93, sweep));
	coat += vec3(0.29, 0.072, 0.29) * (1.0 - smoothstep(0.04, 0.43, sweep)) * edge;
	vec3 color = coat;
	if (part == BODY || part == CONTOUR) {
		color = body_paint(coat, snow, UV);
	} else if (part == WING) {
		float lip = pow(max(0.0, cos(TAU * UV.y)), 7.0);
		color = mix(coat, snow, 0.54 * lip);
	} else if (part == EYE) {
		float iris = smoothstep(0.47, 0.63, length(UV));
		float ring = 0.61 + 0.35 * smoothstep(-0.74, 0.64, -UV.y) + 0.12 * ribs(atan(UV.y, UV.x) * 29.0);
		color = mix(vec3(0.009, 0.016, 0.026), gold * ring, iris);
		color += vec3(0.13, 0.24, 0.36) * smoothstep(0.0, 0.56, UV.y) * (1.0 - iris);
		color = mix(color, coat * 0.20, smoothstep(0.75, 0.96, length(UV)));
		color += vec3(1.0) * (1.0 - smoothstep(0.089, 0.29, length(UV - vec2(0.26, 0.22))));
	} else if (part == BILL) {
		color = mix(gold, twilight * 0.14, smoothstep(0.301, 0.431, rest.x)) * (0.69 + 0.31 * n.y);
		color *= 0.29 + 0.71 * smoothstep(0.001, 0.005, abs(rest.z - 0.027));
	} else {
		color = feathers(coat, snow, gold, UV);
	}
	// The surface tangent follows the curved feather shaft through the pose.
	// Reflect the barbs on either side in two slightly different directions.
	float mirror = 0.0;
	bool vane = part == REMEX || part == COVERT || part == TAIL || part == UNDER;
	if (vane) {
		vec3 shaft = normalize(TANGENT);
		float splay = 0.25 + 0.14 * (1.0 - UV.x) + 0.04 * sin(serial * 2.58);
		float side = 2.0 * smoothstep(-0.37, 0.37, UV.y) - 1.0;
		vec3 fibre = shaft + cross(n, shaft) * (splay * side);
		float alignment = dot(fibre, half_vector);
		float lobe = exp(-49.0 * alignment * alignment) * smoothstep(0.43, 0.97, dot(n, half_vector));
		mirror = lobe * (0.61 + 0.34 * UV.x + 0.13 * ribs(213.0 * UV.x + 19.1 * abs(UV.y)));
		vec3 tint = mix(twilight, plume, 0.49 + 0.51 * cos(5.7 * alignment - 4.63 * UV.x));
		color += (0.12 * snow + 0.59 * tint) * mirror;
	}
	float spec = pow(max(dot(n, half_vector), 0.0), part == EYE ? 42.0 : 13.0);
#ifdef CLOSE_PASS
	float sunlit = visibility(abs(light));
#else
	float sunlit = 0.73 + 0.22 * max(0.0, light);
#endif
	float shadow = smoothstep(-0.58, 0.93, light);
	float skirt = smoothstep(0.13, 0.99, abs(rest.y)) + 0.6 * smoothstep(0.31, 0.66, -rest.x);
	float silk = pow(max(0.0, dot(n, half_vector)), 31.0);
	float rim = pow(edge, 2.4) * (part == EYE ? 0.06 : 1.0);
	float caustic = sunlit * (spec * 0.19 + silk * 0.27) * (vane ? 0.4 + 0.27 * mirror : 1.0);
	vec3 edge_color = mix(snow, gold, 0.33 + 0.59 * sun);
	color *= (0.44 + 0.63 * shadow * sunlit) * vec3(0.96, 0.97, 1.0);
	color += (0.034 + 0.47 * sun) * gold * max(0.0, light) * sunlit;
	color += (caustic + 0.43 * rim) * edge_color;
	color += (rim * 0.23 + 0.21 * skirt) * sunlit * gold * max(0.0, -light);
	if (part == EYE) {
		color += 0.86 * snow * (1.0 - smoothstep(0.077, 0.23, length(UV - vec2(0.26, 0.22))));
	}
	if (ink) {
		color *= vec3(0.68, 0.78, 0.83) * (1.0 - edge * 0.44);
	}
#ifndef CLOSE_PASS
	color += (ink ? 0.0 : 0.081) * plume;
#endif
	ALBEDO = color / (1.0 + max(vec3(0.0), color - 0.78) * 0.79);
}
