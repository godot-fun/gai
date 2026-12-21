// A thin, wrinkled photosphere is much closer than the midplane during
// the low pass. Solve each conical intersection analytically so the
// fine, bright threads do not swim between volume samples.
vec4 hot_skin(vec3 p, float r, float momentum, float level, vec3 offset, float pixel) {
	float lr = log(r);
	float seconds = horizon_path.x;
	vec2 lane = spin(normalize(p.xz), 1.29 * lr - 0.242 * seconds);
	vec3 q = vec3(lane * 19.2, lr * 67.3 + 0.97 * seconds) + offset;
	q.x += 2.31 * sin(3.14 * lr + 0.23 * seconds) + 11.2 * p.y;
	q.y -= 4.8 * p.y;
	q.z += 6.13 * p.y + 1.57 * sin(9.82 * lane.y - 0.34 * seconds);
	float a = cloud_sample(q) - 0.5;
	float b = cloud_sample(q.zxy * 2.54 + a * 1.38) - 0.5;
	float c = cloud_sample(q.yzx * 6.1 + a * 1.28 + b * 1.83) - 0.5;
	float d = cloud_sample(q * 14.78 + b * 1.44 + c * 1.69) - 0.5;
	float e = cloud_sample(q.zxy * 33.46 + c * 1.76 + d * 1.59) - 0.5;
	d *= 1.0 - smoothstep(0.00011, 0.0013, pixel);
	e *= 1.0 - smoothstep(0.00004, 0.00071, pixel);
	c *= 1.0 - smoothstep(0.00038, 0.0033, pixel);
	b *= 1.0 - smoothstep(0.00091, 0.0053, pixel);
	float f = a + 0.64 * b + 0.33 * c + 0.155 * d + 0.064 * e;
	float billow = smoothstep(-0.38, 0.49, f);
	float altitude = level - billow * billow - 0.19 * c;
	float core = bell(altitude * 3.17);
	float fire = bell((altitude + 0.039 * e) * 14.0) + 0.39 * bell((altitude - 0.23 - 0.14 * d) * 18.2);
	float wisp = bell((f - 0.19 + 0.19 * d) * 17.1) + 0.51 * bell((b + 0.51 * c + 0.21 * d - 0.157) * 26.42);
	float density = smoothstep(-0.26, 0.43, a + 0.93 * c + 0.52 * d + 0.27 * e);
	float shadow = smoothstep(0.061, 0.48, -b - 0.49 * d + 0.23 * c);
	float shift = spectral_shift(r, momentum);
	float power = shift * pow(5.5 / r, 0.84);
	float heat = power * (0.47 + 0.73 * density + 0.34 * fire);
	vec3 body = mix(vec3(0.18, 0.009, 0.037), disk_color(heat), 0.088 + 0.84 * density);
	vec3 edge = mix(vec3(1.23, 0.24, 0.029), vec3(1.54, 1.09, 0.61), density);
	float shreds = 1.39 * fire * (0.23 + 0.77 * density) + 1.24 * core * wisp * (0.41 + e);
	vec3 glow = body * core * (0.12 + 0.93 * density * density) + edge * shreds;
	// At grazing angles the upper layer fills the foreground. Keep its
	// small turbulent knots in the same moving frame and band-limit
	// the knots as the rays become parallel to the surface.
	float detail = 1.0 - smoothstep(0.00036, 0.0025, pixel);
	if (detail > 0.0) {
		vec3 fine = vec3(lane * 95.7, (q.z - offset.z) * 3.95) + offset + 2.94 * vec3(b, c, f);
		float m = cloud_sample(fine) - 0.5;
		float n = cloud_sample(fine.zxy * 2.67 + 2.38 * m) - 0.5;
		float o = cloud_sample(fine.yzx * 6.91 + 1.39 * m + 2.11 * n) - 0.5;
		float grain = m + 0.52 * n + 0.235 * o;
		float flare = bell((grain - 0.11 - 0.23 * d) * 17.67) + 0.53 * bell((grain - 0.26) * 33.81);
		glow *= 1.0 + detail * (1.18 * grain - 0.18);
		glow += edge * (0.51 + 0.45 * density) * (0.59 * flare + 0.49 * smoothstep(-0.14, 0.49, grain)) * core * detail;
	}
	float falloff = smoothstep(2.87, 3.49, r) * (1.0 - smoothstep(6.03, 11.9, r));
	float cover = (0.81 * core + 0.37 * shadow + 0.27 * fire) * (1.0 - smoothstep(0.13, 0.53, altitude));
	return vec4(glow * (0.13 + 0.72 * power), cover) * falloff * (1.0 - smoothstep(0.00113, 0.0094, pixel));
}

vec4 disk_atmosphere(LightRay path, vec3 offset) {
	float strength = 1.0 - smoothstep(8.3, 19.0, horizon_path.y);
	vec3 light = vec3(0.0);
	float clear = 1.0;
	if (strength <= 0.0) {
		return vec4(light, clear);
	}
	float momentum = path.impact * (path.radial.x * path.tangent.z - path.radial.z * path.tangent.x);
	float amplitude = length(vec2(path.radial.y, path.tangent.y));
	float node = atan(path.radial.y, -path.tangent.y);
	for (int i = 0; i < 6; i++) {
		float level = 1.0 - float(i) * 0.2;
		float height = 0.029 + 0.024 * level;
		float angle = node - asin(height / max(0.054, amplitude));
		if (angle > path.sweep || clear < 0.01) {
			break;
		}
		float r = orbit_radius(path, angle);
		float pixel = fwidth(r) / max(0.01, r);
		if (r < 2.87 || r > 11.9) {
			continue;
		}
		vec3 p = path.radial * cos(angle) + path.tangent * sin(angle);
		vec4 gas = hot_skin(p, r, momentum, level, offset, pixel);
		float thickness = strength * 0.67 * (1.0 - smoothstep(0.3, 0.93, angle));
		float extinction = exp(-gas.a * thickness);
		light += gas.rgb * thickness * clear * (0.5 + 0.5 * extinction);
		clear *= extinction;
	}
	return vec4(light, clear);
}

// Magnetised sheets lift out of the flow. Each emitting radius is
// fixed in space. Intersect the incoming ray with it before its radial
// turning point, so the closest sheets slide past the observer first.
vec4 disk_wind(LightRay path, vec3 offset) {
	float strength = 1.0 - smoothstep(9.2, 20.5, horizon_path.y);
	vec3 light = vec3(0.0);
	float clear = 1.0;
	if (strength <= 0.0) {
		return vec4(light, clear);
	}
	float momentum = path.impact * (path.radial.x * path.tangent.z - path.radial.z * path.tangent.x);
	for (int i = 0; i < 13; i++) {
		float shell = float(i);
		float r = 11.7 * exp(-0.102 * shell);
		float gap = 1.0 - r / horizon_path.y;
		if (gap <= 0.0) {
			continue;
		}
		float slope = 1.0 - path.impact * path.impact / (r * r) * (1.0 - 1.0 / r);
		if (slope <= 0.0) {
			break;
		}
		float angle = observer_sweep(path.impact / r, 1.0 / r) - path.start;
		vec3 p = path.radial * cos(angle) + path.tangent * sin(angle);
		if (p.y < 0.022 || p.y > 0.218) {
			continue;
		}
		float h = p.y - 0.034;
		float t = horizon_path.x;
		vec2 lane = spin(normalize(p.xz), 2.12 * log(r) - t * 4.85 / (r * sqrt(r)) + 1.63 * h);
		vec3 q = vec3(lane * 9.4, h * 16.7 - t * 0.45) + offset + 7.83 * shell;
		float a = cloud_sample(q) - 0.5;
		float b = cloud_sample(q.zxy * 2.16 + a * 1.59) - 0.5;
		float c = cloud_sample(q.yzx * 4.54 + a * 1.2 + b * 1.79) - 0.5;
		float d = cloud_sample(q * 10.74 + b * 1.4 + c * 1.69) - 0.5;
		float e = cloud_sample(q.zxy * 27.81 + c * 2.13 + d * 2.27) - 0.5;
		float f = a + 0.62 * b + 0.34 * c + 0.163 * d + 0.076 * e;
		float crest = f - 4.64 * h - 0.056;
		float filaments = bell((crest + 0.11 * e) * 25.1) + 0.43 * bell((crest - 0.15 - 0.13 * c) * 48.4);
		float storm = smoothstep(-0.21, 0.29, crest);
		float body = smoothstep(-0.029, 0.39, crest - 0.28 * b + 0.13 * d);
		float strength_here = strength * smoothstep(0.015, 0.28, slope) * smoothstep(0.031, 0.24, gap);
		strength_here *= smoothstep(-0.012, 0.016, h) * (1.0 - smoothstep(0.036, 0.173, h));
		strength_here *= 1.0 - smoothstep(6.1, 12.2, r);
		float shift = spectral_shift(r, momentum);
		vec3 heat = disk_color(shift * (0.65 + 0.64 * body + 0.14 * d));
		vec3 hot = mix(vec3(1.09, 0.18, 0.008), vec3(1.69, 1.34, 0.84), clamp(shift - 0.42, 0.0, 1.0));
		float density = (0.54 * storm + 0.22 * filaments) * strength_here;
		vec3 fire = heat * (0.41 * body + 0.177 * storm) + hot * filaments * (0.26 + 0.73 * storm);
		light += clear * fire * strength_here * (0.47 + 0.43 * shift);
		clear *= exp(-density);
	}
	return vec4(light, clear);
}
