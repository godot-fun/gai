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

// The long axis of the galaxy bends into the last daylight at the
// horizon. Cold star clouds, dark dust lanes and pinpoints have separate
// spatial scales so the sky retains depth as the sun dims.
vec3 deep_sky(vec2 uv, float aspect, float px, float t) {
	float y = uv.y;
	vec3 color = mix(vec3(0.008, 0.026, 0.088), vec3(0.047, 0.236, 0.391), smoothstep(0.012, 0.341, y));
	color += vec3(0.281, 0.137, 0.131) * smoothstep(0.26, 0.43, y);
	if (y > 0.42) {
		return color;
	}
	vec2 p = uv * vec2(aspect, 1.0);
	vec2 band = vec2(p.x + 0.001 * t, y - 0.29 + 0.231 * sin(uv.x * 3.32 + 0.09));
	float plasma = clouds(band * vec2(5.4, 9.3) + vec2(9.6, 1.27));
	float lanes = clouds(band * vec2(12.0, 23.0) + vec2(plasma * 2.3 + 1.7, -3.1));
	float r = band.y + 0.19 * (plasma - 0.5) + 0.037 * (lanes - 0.5);
	float halo = bell(r * 7.2);
	float mist = bell((r - 0.021) * 18.4) * (0.24 + 0.98 * lanes);
	float dust_lane = bell((r + 0.007) * 47.0) * smoothstep(0.22, 0.79, plasma);
	float stars = grains(p * vec2(69.0, 72.0) + 19.0, max(px * 49.0, 0.037), t * 0.071, 0.0);
	stars += grains(p * 132.0 + 5.3, max(px * 65.0, 0.038), t * 0.17, 0.0) * 0.61;
	float spark = grains(p * 23.0 + 14.41, max(px * 27.0, 0.026), t * 0.29, 0.0);
	vec3 gas = mix(vec3(0.21, 0.26, 0.635), vec3(0.20, 0.713, 0.89), smoothstep(0.13, 0.91, plasma));
	color += gas * (0.22 * halo + 0.89 * mist) * smoothstep(0.23, 0.89, lanes);
	color += vec3(0.63, 0.396, 0.272) * mist * pow(plasma, 2.0);
	color *= 1.0 - 0.51 * dust_lane;
	color += vec3(0.85, 0.94, 1.0) * (1.35 * stars * (0.23 + 0.51 * halo + mist) + 2.2 * spark) *
	         (1.0 - smoothstep(0.15, 0.385, y));
	return color;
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
	if (tide > 0.001) {
		sky = mix(sky, deep_sky(p, aspect, px, t), tide);
	}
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
	vec2 radial = s / max(r, 0.0001);
	float extent = max(0.0, rim) / radius;
	float totality = smoothstep(4.9, 9.4, phase) * (1.0 - smoothstep(15.4, 20.2, phase));
	float contact = bell((phase - RETURN_WAVE) * 1.39);
	float bead = 1.0 - totality + 0.36 * contact;
	float angle = 0.817 + 0.068 * sin(0.28 * t) + 0.64 * tide;
	vec2 point = s - radius * vec2(cos(angle), sin(angle));
	float flare = bell(length(point) / (0.31 * radius)) * bead;
	float edge = abs(rim);
	float plume = 0.0;
	float cells = 0.0;
	if (extent < 2.65 && rim > -2.0 * px) {
		// Advect the corona outwards. Angular strands widen with radius,
		// then bend back into the sky at the end of each streamer.
		vec2 v = rotate_plane(0.12 * extent + 0.022 * sin(t * 0.52)) * radial;
		float wisp = dust(v * 6.0 + vec2(t * 0.04, 1.5));
		cells = noise2(43.0 * v + 0.96 * wisp + t * 0.107);
		float atoms = noise2(v * 97.0 + 0.93 * cells - 0.36 * t);
		float field = 0.24 + 0.51 * wisp + 0.17 * cells + 0.08 * atoms;
		float stream = pow(smoothstep(0.21, 0.78, field), 1.52);
		plume = exp(-extent * (4.7 - 2.76 * stream)) * (0.17 + 0.71 * stream + 0.088 * gust);
		plume *= 1.0 - smoothstep(1.65, 2.65, extent);
		sky += mix(vec3(0.91, 0.39, 0.089), vec3(0.52, 0.49, 0.73), totality) * plume;
		sky += vec3(0.97, 0.42, 0.125) * exp(-edge * 112.0) * (0.87 + 0.29 * cells);
	}
	sky += vec3(0.92, 0.397, 0.076) * mix(0.61, 0.21, tide) * exp(-r * 3.6);
	vec3 disc = vec3(0.006, 0.013, 0.035) + vec3(0.41, 0.12, 0.028) * pow(clamp(h / 0.35, 0.0, 1.0), 4.0);
	disc = mix(disc, vec3(0.007, 0.017, 0.061) + vec3(0.042, 0.046, 0.105) * smoothstep(0.16, 0.38, h), tide);
	sky = mix(disc, sky, smoothstep(-px, px, rim));
	float ring = exp(-edge / (px + radius * (0.009 + 0.014 * flare)));
	sky += vec3(1.8, 1.145, 0.676) * ring;
	sky += vec3(1.24, 0.74, 0.39) * flare * exp(-edge * 42.0);
	sky += vec3(1.0, 0.44, 0.12) * glow * smoothstep(0.20, 0.39, h) * (1.0 - 0.57 * tide);

	sky = migration(sky, p, aspect, px);
	// Stretched, wind-sheared filaments crossing the limb.
	vec2 q = vec2(p.x * 3.6 + t * 0.016, p.y * 16.0 + p.x * 3.0);
	float f = clouds(q + 1.64 * dust(q * 0.5));
	float veil = smoothstep(0.44, 0.78, f) * (0.26 + 0.74 * smoothstep(0.08, 0.32, h));
	vec3 mist = mix(vec3(0.23, 0.24, 0.33), vec3(1.45, 0.64, 0.25), smoothstep(0.1, 0.37, h) + glow * 0.26);
	mist = mix(mist, vec3(0.073, 0.19, 0.32) + vec3(0.298, 0.235, 0.219) * glow, tide);
	sky = mix(sky, mist, veil * (0.78 - 0.47 * tide));
	float bloom = 0.33 * exp(-length(point) * 23.0) + 1.87 * exp(-length(point) * 112.0);
	float beam = bell(point.x * 12.0) * bell(point.y / (0.0015 + px));
	sky += vec3(1.44, 1.11, 0.84) * (bloom + 0.245 * beam) * (1.0 - 0.52 * veil) * bead;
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
		rock = mix(rock,
		           vec3(0.026, 0.043, 0.11) + rock * vec3(0.215, 0.42, 0.75) +
		               vec3(0.003, 0.05, 0.089) * (2.0 - k) + vec3(0.46, 0.124, 0.026) * glow,
		           tide);
		sky = mix(sky, rock, smoothstep(-px, px, h - ridge));
	}
	return sky;
}
