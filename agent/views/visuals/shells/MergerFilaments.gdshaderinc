// Resolve narrow, radiatively cooled shock fronts separately from the
// broad volumetric glow. They share comoving coordinates with the gas.
vec4 tidal_fan(vec3 p, float layer, float age, vec3 offset) {
	float r = length(p);
	if (r < 0.13 || r > 1.62) {
		return vec4(0.0);
	}
	float time = log(1.0 + age);
	float delay = 1.94 * r - 0.34 * time + 0.14 * layer;
	vec2 curled = spin(p.xz, delay - binary_orbit.z);
	vec3 q = vec3(curled.x * 5.14, curled.y * 8.21, 2.17 * r + 0.93 * layer) + offset;
	q.z -= 0.57 * time;
	float a = cloud_sample(q) - 0.5;
	float b = cloud_sample(q.zxy * 2.35 + 2.24 * a) - 0.5;
	float c = cloud_sample(q.yzx * 6.17 + 1.79 * b + 1.83 * a) - 0.5;
	float d = cloud_sample(q * 15.78 + 2.22 * c + 1.56 * b) - 0.5;
	float e = cloud_sample(q.zxy * 42.26 + 1.85 * d + 1.41 * c) - 0.5;
	float f = a + 0.57 * b + 0.31 * c + 0.15 * d + 0.056 * e;
	float density = smoothstep(-0.31, 0.47, f - 0.14 * d);
	// A sheared, ragged edge. Faster parcels overtake slower material
	// and stretch it into luminous strands with fine, dark gaps.
	float wing = length(curled * vec2(0.79, 1.42));
	float edge = wing - 0.92 + 0.29 * f + 0.063 * c - 0.097 * curled.x + 0.094 * layer;
	float plume = (0.06 + 0.94 * smoothstep(0.11, 0.8, abs(curled.x) / r)) * bell(edge * 3.53);
	float silk = shock(edge + 0.014 * e, 0.013) + 0.64 * shock(edge + 0.13 + 0.041 * b, 0.0076);
	float ribbons = bell((b + 0.45 * c + 0.21 * d - 0.12) * 22.9) + 0.41 * bell((c + 0.23 * d - 0.19) * 41.3);
	float ashes = smoothstep(0.12, 0.57, c + 0.74 * d);
	float hot = silk * (0.134 + 0.86 * density) + 1.23 * plume * ribbons * (0.17 + 1.14 * ashes);
	float cool = smoothstep(4.8, 21.0, age);
	float violet = smoothstep(-0.68, 0.72, curled.x + b * 0.63);
	vec3 low = mix(vec3(0.59, 0.012, 0.22), vec3(0.99, 0.082, 0.015), violet);
	vec3 high = mix(vec3(1.69, 0.37, 0.14), vec3(1.46, 0.83, 0.18), violet);
	vec3 tint = mix(low, high, density * (1.0 - 0.68 * cool));
	vec3 ice = mix(vec3(1.43, 0.83, 0.44), vec3(1.42, 0.34, 0.037), cool);
	vec3 light = tint * plume * (0.113 + 0.82 * density * density + 0.34 * ribbons);
	light += mix(tint, ice, 0.66) * hot * (0.62 + 0.89 * e);
	// Broken highlights at the leading edge where clumps overtake the fan.
	float clump = smoothstep(0.092, 0.55, c + 0.71 * d + 0.53 * e);
	float fingers = shock(edge - 0.047 + 0.041 * c + 0.014 * d, 0.032);
	vec3 glint = mix(vec3(2.11, 1.47, 0.54), vec3(1.76, 0.46, 0.057), cool);
	light += glint * (0.18 + 0.82 * density) * (silk + 0.65 * fingers + 1.36 * plume * ribbons) * clump;
	light += low * (0.31 + 0.49 * d) * bell((edge - 0.23) * 8.53) * (0.11 + ribbons);
	float mask = pulse_window(r, vec4(0.13, 0.36, 1.19, 1.62));
	float soot = smoothstep(0.09, 0.56, -b - 0.48 * d) * plume;
	return vec4(light, 2.37 * soot + 0.38 * plume * density) * mask;
}

// Intersect expanding, inclined sheets to preserve near/far parallax
// and the dark lanes separating luminous layers of ejecta.
vec4 equatorial_fans(vec3 eye, vec3 ray, vec3 offset, float age) {
	vec3 light = vec3(0.0);
	float clear = 1.0;
	float strength = pulse_window(age, vec4(0.15, 1.18, 16.1, 29.0));
	for (int i = 0; i < 5; i++) {
		float layer = float(i) - 2.0;
		float a = 2.39996 * layer + 0.48 * log(age + 1.0) + binary_orbit.z;
		vec3 normal = vec3(0.091 * sin(a), 1.0, 0.126 * cos(a));
		float denom = dot(ray, normal);
		if (abs(denom) < 0.054) {
			continue;
		}
		float depth = (0.062 * layer - dot(eye, normal)) / denom;
		if (depth <= 0.0) {
			continue;
		}
		vec4 fan = tidal_fan(eye + depth * ray, layer, age, offset);
		float gain = strength * smoothstep(0.054, 0.38, abs(denom)) * (0.89 - 0.14 * abs(layer));
		light += fan.rgb * clear * gain;
		clear *= exp(-gain * fan.a);
	}
	return vec4(light, clear);
}

// A folded, blue-violet skin around the two polar bubbles. The ray
// meets each hemisphere once, with a different emitting face on each.
vec3 polar_veil(vec3 n, vec3 offset, float age, float layer) {
	float time = log(1.0 + age);
	n.xz = spin(n.xz, layer * 1.04 - 1.15 * n.y + time * 0.21);
	vec3 q = n * (3.61 + 0.43 * layer) + offset + layer * 11.38;
	q.y -= 0.56 * time;
	float a = cloud_sample(q) - 0.5;
	float b = cloud_sample(q.zxy * 2.73 + a * 1.37) - 0.5;
	float c = cloud_sample(q.yzx * 5.83 + a * 1.31 + b * 1.93) - 0.5;
	float d = cloud_sample(q * 16.2 + b * 1.48 + c * 1.62) - 0.5;
	float e = cloud_sample(q.zxy * 39.8 + c * 1.34 + d * 1.93) - 0.5;
	float f = a + 0.66 * b + 0.26 * c + 0.12 * d + 0.046 * e;
	float height = abs(n.y);
	float curl = height - 0.66 - 0.12 * n.x + 0.48 * f + 0.076 * c;
	float fog = bell(curl * 4.67) * smoothstep(0.15, 0.59, height);
	float rim = shock(curl, 0.027) + 0.53 * shock(curl - 0.083 - 0.107 * b, 0.013);
	float filament = bell((f - 0.16 + 0.17 * c) * 17.46) + 0.36 * bell((b + 0.55 * c - 0.19) * 30.7);
	float silk = fog * (0.11 + filament + 0.83 * d * d) + rim * smoothstep(-0.18, 0.49, b + 0.44 * d);
	float heat = smoothstep(-0.38, 0.54, a + 0.73 * c + 0.53 * d);
	float side = smoothstep(-0.51, 0.49, n.x + 0.86 * b);
	vec3 cold = mix(vec3(0.07, 0.097, 0.86), vec3(0.58, 0.034, 0.89), side);
	vec3 hot = mix(vec3(0.047, 0.91, 1.4), vec3(0.87, 0.41, 1.29), side);
	vec3 tint = mix(cold, hot, heat);
	vec3 glints = mix(vec3(0.29, 1.13, 1.58), vec3(1.23, 0.55, 1.37), side);
	float knots = smoothstep(0.19, 0.57, b + 0.71 * d - 0.28 * e);
	return tint * (silk * (0.19 + 1.54 * heat) + 0.19 * fog) * (0.82 + 0.59 * e) + glints * knots * (rim + fog * filament);
}

vec3 polar_bubbles(vec3 eye, vec3 ray, vec3 offset, float age) {
	float rise = pulse_window(age, vec4(0.21, 2.56, 6.2, 22.1));
	vec3 light = vec3(0.0);
	if (rise <= 0.0) {
		return light;
	}
	for (int i = 0; i < 3; i++) {
		float layer = float(i);
		vec3 extent = vec3(0.64, 1.39, 0.69) * (1.0 - 0.16 * layer);
		vec3 origin = eye / extent;
		vec3 dir = normalize(ray / extent);
		vec3 tangent = origin - dir * dot(origin, dir);
		float h2 = 1.0 - dot(tangent, tangent);
		if (h2 <= 0.0) {
			continue;
		}
		float h = sqrt(h2);
		float weight = smoothstep(0.014, 0.53, h) * rise * (0.71 - 0.12 * layer);
		light += polar_veil(tangent - h * dir, offset, age, layer) * weight;
		light += polar_veil(tangent + h * dir, offset, age, layer) * (0.76 * weight);
	}
	return light;
}
