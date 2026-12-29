float clouds(vec2 q) {
	float value = 0.0;
	float weight = 0.52;
	for (int i = 0; i < 6; i++) {
		value += weight * noise2(q);
		q = mat2(vec2(1.82, 0.96), vec2(-0.96, 1.82)) * q + 8.1;
		weight *= 0.51;
	}
	return value;
}

vec3 sunset(vec2 p, float aspect, float px, float t) {
	vec2 s = (p - ECLIPSE_CENTER) * vec2(aspect, 1.0);
	float radius = 0.119 * min(1.0, aspect);
	float r = length(s);

	float h = p.y;
	float glow = exp(-3.8 * abs(s.x));
	vec3 sky = mix(vec3(0.006, 0.025, 0.064), vec3(0.079, 0.21, 0.285), smoothstep(-0.04, 0.24, h));
	sky = mix(sky, vec3(0.93, 0.408, 0.18), smoothstep(0.195, 0.423, h));
	vec2 band = (p - vec2(0.29, 0.095)) * vec2(aspect, 1.0);
	float nebula = clouds(band * 9.0 + vec2(t * 0.003, 1.17));
	float belt = bell((band.y + band.x * 0.37 + 0.079 * (nebula - 0.52)) * 13.0);
	sky += vec3(0.092, 0.155, 0.20) * smoothstep(0.24, 0.80, nebula) * belt;
	float star = grains(p * vec2(aspect, 1.0) * 48.0, max(px * 42.0, 0.029), t * 0.28, 0.0);
	sky += (0.3 + 0.8 * star + belt) * star * (1.0 - smoothstep(0.08, 0.29, h));
	if (meteor < 1.0) {
		vec2 head = mix(vec2(0.43, 0.012), vec2(0.11, 0.226), meteor);
		vec2 offset = (p - head) * vec2(aspect, 1.0);
		vec2 axis = normalize(vec2(0.32 * aspect, -0.214));
		float along = dot(offset, axis);
		float across = dot(offset, vec2(axis.y, -axis.x));
		float life = smoothstep(0.0, 0.15, meteor) * (1.0 - smoothstep(0.52, 1.0, meteor));
		float streak = exp(-max(0.0, along) * 17.0) * smoothstep(-px, px, along);
		float spark = bell(length(offset) / (0.0016 + px)) + 0.32 * bell(length(offset) / 0.011);
		sky += vec3(1.0, 0.795, 0.48) * life * (streak * bell(across / (px + 0.00055)) + spark);
	}
	float rim = r - radius;
	float fringe = noise2(6.0 * s + vec2(0, t * 0.02));
	float corona = dust(s / max(r, 0.0001) * 7.0 + t * 0.025);
	// A single bead of sunlight peeks past the lower limb. Move it on
	// the circle so the glint stays attached for every aspect ratio.
	float angle = 0.817 + 0.068 * sin(0.28 * t);
	vec2 point = s - radius * vec2(cos(angle), sin(angle));
	float flare = bell(length(point) / (0.32 * radius));
	float radiance = exp(-abs(rim) * (12.0 + 16.0 * fringe)) * (0.36 + 0.66 * corona + 0.15 * gust);
	sky += vec3(0.93, 0.39, 0.075) * (radiance + 0.62 * exp(-r * 3.6));
	sky += vec3(0.95, 0.47, 0.195) * exp(-abs(rim) * 100.0);
	vec3 disc = vec3(0.006, 0.013, 0.035) + vec3(0.41, 0.12, 0.028) * pow(clamp(h / 0.35, 0.0, 1.0), 4.0);
	sky = mix(disc, sky, smoothstep(-px, px, rim));
	float ring = abs(length(s - vec2(0.0012, 0.0012)) - radius);
	sky += vec3(1.8, 1.23, 0.93) * exp(-ring / (px + 0.0012 + 0.002 * flare));
	sky += vec3(1.25, 0.8, 0.44) * flare * exp(-abs(rim) * 36.0);
	sky += vec3(1.0, 0.44, 0.12) * glow * smoothstep(0.20, 0.39, h);
	// Stretched, wind-sheared filaments crossing the limb.
	vec2 q = vec2(p.x * 3.6 + t * 0.016, p.y * 16.0 + p.x * 3.0);
	float f = clouds(q + 1.64 * dust(q * 0.5));
	float veil = smoothstep(0.44, 0.78, f) * (0.26 + 0.74 * smoothstep(0.08, 0.32, h));
	vec3 mist = mix(vec3(0.23, 0.24, 0.33), vec3(1.45, 0.64, 0.25), smoothstep(0.1, 0.37, h) + glow * 0.26);
	sky = mix(sky, mist, veil * 0.78);
	float bloom = 0.33 * exp(-length(point) * 23.0) + 1.87 * exp(-length(point) * 112.0);
	float beam = bell(point.x * 12.0) * bell(point.y / (0.0015 + px));
	sky += vec3(1.44, 1.11, 0.84) * (bloom + 0.245 * beam) * (1.0 - 0.52 * veil);
	if (h < 0.176) {
		return sky;
	}
	for (int i = 0; i < 3; i++) {
		float k = float(i);
		float x = 4.8 * p.x + 81.7 * k;
		float cliff = clouds(vec2(x * 2.5, k + 0.72));
		float ridge = 0.387 + 0.029 * k - (0.047 + 0.091 * bell((p.x - 0.138 - 0.09 * k) * 4.5)) * cliff;
		ridge -= 0.13 * bell((p.x - 1.04) * 8.0) * cliff;
		ridge = 0.5 + (ridge - 0.5) / vertical_scale(aspect);
		vec3 rock = mix(vec3(0.57, 0.295, 0.24), vec3(0.12, 0.095, 0.16), k * 0.5);
		rock += vec3(0.9, 0.44, 0.13) * glow +
		        vec3(0.36, 0.15, 0.04) * smoothstep(0.295 + 0.03 * k, 0.42 + 0.02 * k, h + 0.018 * f);
		// Eroded spurs catch a thin band of light. Their grooves diverge
		// away from the ridge and disappear into the haze at its foot.
		if (h > ridge - px && h < ridge + 0.12) {
			float slope = h - ridge;
			float sign_x = tanh((0.71 - p.x) * 12.0);
			vec2 gully = vec2((p.x * aspect - 0.38 * sign_x * h) * 117.0 + k * 11.2, h * 48.4);
			gully.x += 3.1 * noise2(gully * 0.51) + 0.78 * noise2(gully * 1.72);
			float cuts = 0.65 * dust(gully) + 0.35 * noise2(gully * 4.94);
			float face = smoothstep(0.18, 0.65, cliff) * exp(-slope * 42.0);
			float sheen = pow(smoothstep(0.27, 0.82, cuts), 2.0);
			rock += vec3(0.151, 0.082, 0.047) * face * (sheen - 0.21) * (0.46 + 0.31 * k);
		}
		sky = mix(sky, rock, smoothstep(-px, px, h - ridge));
	}
	return sky;
}
