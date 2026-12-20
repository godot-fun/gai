// A dorsoventral stroke travels to the flukes. The fins, pleated throat
// and trailing filaments ride on the tangent of the same curved spine.
vec2 whale_spine(float u, float beat) {
	float tail = smoothstep(0.4, 1.12, u);
	float stroke = sin(beat - 4.6 * u);
	return vec2(0.827 * (u - 0.52), -0.035 * sin(PI * u) + 0.093 * tail * stroke);
}

vec2 whale(float part, vec2 uv, bool calf, out vec3 hue, out float power) {
	float t = visit_time * (calf ? 1.23 : 1.0);
	float s = act.z;
	float u = uv.x;
	float v = 2.0 * uv.y - 1.0;
	float beat = t * 2.42 + 1.56 + s * 3.1;
	vec3 pearl = vec3(0.96, 0.82, 0.52);
	vec3 cyan = vec3(0.021, 0.86, 1.0);
	vec3 blue = vec3(0.063, 0.182, 0.881);
	vec3 gold = vec3(1.0, 0.401, 0.086);
	float track = u;
	vec2 local = vec2(0.0);
	float edge = sqrt(max(0.0, 1.0 - u * u));
	power = 1.0;
	if (part < 0.5) {
		float brow = sqrt(max(0.0, 1.0 - exp(-u * 21.7)));
		float back = (0.076 + 0.021 * sin(5.2 * u)) * brow;
		float jaw = 0.119 * sqrt(max(0.0, 1.0 - exp(-u * 16.0)));
		float taper = 1.0 - smoothstep(0.212, 1.0, u);
		float belly = mix(back, jaw, 0.5 + 0.5 * v);
		local.y = (taper * belly + 0.009 * u) * v;
		local.y += 0.013 * sin(PI * u * 2.17) * taper;
		hue = mix(blue, cyan, smoothstep(-0.91, 0.11, -v));
		hue = mix(hue, pearl, 0.72 * smoothstep(0.21, 1.0, v));
	} else if (part < 2.5) {
		float near = 2.0 - part;
		float paddle = 0.57 + 0.234 * sin(beat * 0.8 - 1.33 * u + near * 0.63);
		track = 0.281 + near * 0.057;
		float span_x = 0.17 + 0.037 * near;
		float slope = 0.41 + 0.63 * paddle;
		local = vec2(span_x * u, 0.041 + 0.077 * sin(PI * u) + 0.123 * u * u);
		local *= 0.83 + 0.27 * near;
		local.y += (0.018 + 0.072 * u) * paddle;
		local.x -= 0.138 * (1.0 - near) * u;
		local.y += 0.049 * (1.0 - near) * u;
		local += vec2(sin(slope), -cos(slope)) * (0.031 - 0.013 * u + 0.0016 * sin(52.0 * u)) * v * edge;
		hue = mix(cyan, pearl, u * u);
		power = (0.53 + 0.84 * near) * smoothstep(0.0, 0.12, u);
	} else if (part < 3.5) {
		track = 0.55 + 0.173 * u;
		local = vec2(0.047 * u * (v + 1.0), -0.051 * (1.0 - u) - 0.024 * (v + 1.0) * sin(PI * u));
		hue = cyan;
	} else if (part < 5.5) {
		track = 1.0;
		float side = part < 4.5 ? -1.0 : 1.0;
		float roll = 0.81 + 0.19 * cos(beat - 4.39);
		float sweep = 0.018 + 0.151 * pow(u, 1.11) - 0.024 * sin(PI * u);
		float width = 0.023 * (1.0 - u) + 0.034 * pow(max(0.0, sin(PI * u)), 0.91) * edge;
		local = vec2(sweep, side * (0.139 * roll * u + 0.022 * sin(PI * u)));
		local += vec2(-1.0, side * 0.36) * width * v;
		local.y += side * 0.018 * u * sin(4.3 * u - beat);
		hue = mix(blue, cyan, uv.y);
	} else if (part < 11.5) {
		track = 1.0;
		float k = part - 8.5;
		float curl = 0.035 * sin(9.5 * u + k - 1.27 * beat);
		local = vec2(u * (0.41 + 0.064 * k), (0.056 * k + curl) * u + 0.017 * v);
		hue = mod(part, 2.0) > 0.5 ? gold : cyan;
		power = (1.0 - u) * smoothstep(0.0, 0.29, u) * 0.51;
	} else {
		// Traces of starlight peel away from the whale's back.
		float k = (part - 12.0) / 6.0;
		track = 0.19 + 0.52 * k;
		float plume = 0.097 * (1.0 - k * k) + 0.017;
		local = vec2(0.36 * u, -plume + v * 0.034 - 0.059 * sin(PI * u) * (0.52 + k));
		local.y += 0.026 * u * sin(beat + 9.8 * u + part);
		hue = mix(cyan, pearl, k);
		power = smoothstep(0.0, 0.22, u) * (1.0 - u);
	}
	vec2 center = whale_spine(track, beat);
	vec2 tangent = normalize(whale_spine(track + 0.001, beat) - center);
	vec2 p = center + mat2(tangent, vec2(-tangent.y, tangent.x)) * local;
	bool sea = int(act.x) == HORIZON;
	float lift = sin(0.46 * t + 0.28);
	float width = min(extent.x * 0.667, 1.0);
	float drift = 0.426 - 0.158 * t;
	float tilt = 0.29 * cos(0.55 * t + 0.15);
	if (staging % 3 == 1) {
		tilt += 0.356 * sin(t * 0.91 - 0.4);
		lift = 0.51 + 0.47 * sin(t * 1.1 - 0.74);
		drift = 0.743 - 0.196 * t;
		width *= 0.83;
		hue = mix(hue, hue.bgr, 0.71);
	} else if (staging % 3 == 2) {
		tilt -= 0.243 * cos(t * 1.41);
		width *= 0.53 + 0.41 * smoothstep(0.48, 4.7, t);
		drift += 0.13 * sin(0.71 * t + 0.81);
		hue = mix(hue, hue.rbg, 0.47);
	}
	if (whale_pair) {
		float phase = sin(visit_time * 0.713 - 0.67);
		float side = act.z < 0.5 ? 1.0 : -1.0;
		float slide = 0.59 - 0.157 * visit_time;
		vec2 path = vec2(slide * width, -0.167 - 0.072 * phase);
		float bank = 0.421 * cos(0.713 * visit_time - 0.67);
		if (calf) {
			float swim = sin(visit_time * 1.27 - 0.227);
			path += vec2((0.342 + 0.148 * swim) * width, -0.119 + 0.046 * swim);
			path.y = max(path.y, -0.35 * extent.y);
			bank -= 0.236 * cos(visit_time * 1.27);
			hue = mix(hue.bgr, pearl, 0.44);
			power *= smoothstep(0.38, 1.69, visit_time);
		}
		p = path + turn(bank) * p * width * (calf ? 0.373 : 0.762);
		p.x *= side;
		return p;
	}
	p = turn(tilt) * p * width;
	if (sea) {
		p += vec2(drift * width, -0.126 - 0.122 * lift);
	} else {
		float near = 0.82 - 0.21 * sin(t * 0.82);
		vec2 sky = vec2(drift * width, -0.201 - 0.033 * lift);
		if (int(act.x) == MEDUSA) {
			sky.y = backdrop == CITY ? 0.026 - 0.021 * lift : 0.183 + 0.034 * lift;
			near *= 0.89;
		}
		p = p * near + sky;
	}
	p.x *= s > 0.5 ? 1.0 : -1.0;
	return p;
}

float whale_stars(vec2 p) {
	vec2 cell = floor(p);
	float seed = hash21(cell + 1.13);
	vec2 delta = fract(p) - 0.32 - 0.36 * vec2(seed, hash21(cell + 3.72));
	return exp(-dot(delta, delta) * 29.0) * smoothstep(0.63, 0.98, seed) * (0.78 + 0.22 * sin(73.0 * seed + age * 3.1));
}

vec3 whale_light(float part, vec2 uv, vec3 hue) {
	float u = uv.x;
	float v = uv.y * 2.0 - 1.0;
	float rim = thread(1.0 - abs(v), 0.019);
	vec3 ivory = vec3(1.0, 0.893, 0.684);
	vec3 amber = vec3(1.0, 0.466, 0.12);
	if (part < 0.5) {
		float mouth = v - (-0.271 + 0.439 * smoothstep(0.04, 0.193, u) + 0.134 * exp(-u * 41.4));
		float lips = thread(mouth, 0.021) * (1.0 - smoothstep(0.183, 0.27, u));
		float pleat = (v + 0.731 * exp(-9.2 * u) - 0.168 * sin(7.1 * u)) * (1.0 + 0.22 * sin(u * 6.14));
		float gill = thread(sin(pleat * 26.4), 0.253) * smoothstep(0.04, 0.21, mouth);
		gill *= 1.0 - smoothstep(0.36, 0.645, u);
		float cloud = turbulence(vec2(u * 11.4 - 0.149 * age, 1.93 * v));
		float stream = turbulence(vec2(12.6 * u, 7.21 * v + 2.67 * cloud));
		float stars = whale_stars(vec2(u * 97.3, v * 9.42)) * (0.15 + 0.89 * stream);
		float vein = v + 0.514 - 0.28 * sin(u * 8.3 - 0.75) - 0.63 * (cloud - 0.48);
		float galaxy = exp(-abs(vein) * 2.84) * pow(stream, 3.0);
		vec3 light = hue * (0.005 + 0.127 * stream * stream + 0.183 * pow(cloud, 5.0) + 0.74 * galaxy);
		light += mix(hue, ivory, 0.65) * (0.294 * gill + 0.794 * rim + 0.113 * exp(-abs(v + 1.0) * 4.81));
		light += mix(ivory, amber, 0.55) * (0.63 * lips + stars + galaxy * 0.16);
		vec2 q = (vec2(u, v) - vec2(0.218, 0.107)) * vec2(67.0, 8.74);
		float pupil = length(q);
		light *= smoothstep(0.64, 1.0, pupil);
		light += amber * (0.99 * thread(pupil - 0.84, 0.119) + 0.154 * exp(-pupil * 0.89));
		light += ivory * 2.1 * exp(-length(q + vec2(0.23, 0.17)) * 4.31);
		return light;
	}
	if (part < 5.5) {
		float fan = v * (0.81 + 0.28 * u) + 0.21 * (1.0 - v * v) * sin(5.34 * u);
		float groove = thread(sin(fan * 9.42), 0.234);
		float sheen = turbulence(vec2(2.9 * u - 0.42 * age, part + fan * 6.1));
		float lit_edge = thread(0.948 - abs(v), 0.038) + 0.71 * rim;
		float speck = whale_stars(vec2(u * 27.0, v * 4.33 + part * 1.35));
		float light = 0.019 + (0.61 * lit_edge + 0.132 * groove + 0.15 * sheen) * (0.43 + 1.67 * sheen * sheen);
		return hue * light + ivory * (0.145 * speck + lit_edge * (0.06 + u * 0.39));
	}
	if (part < 11.5) {
		return hue * (0.67 * thread(v, 0.108) + 0.216 * thread(v + 0.31, 0.078));
	}
	float spark = whale_stars(vec2(u * 53.2 - age * 8.19, v * 4.77 + part));
	return hue * exp(-abs(v) * 1.75) * (0.032 + 1.78 * spark);
}
