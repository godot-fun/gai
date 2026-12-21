// Narrow, short-lived jets punch out of the newborn remnant along the
// angular momentum axis. March only across their widening columns.
vec3 merger_jets(vec3 eye, vec3 ray, float age, float jitter) {
	float launch = pulse_window(age, vec4(0.099, 0.48, 5.9, 16.0));
	float speed2 = dot(ray.xz, ray.xz);
	if (launch <= 0.0 || speed2 < 0.001) {
		return vec3(0.0);
	}
	float centre = -dot(eye.xz, ray.xz) / speed2;
	float y = eye.y + centre * ray.y;
	float reach = 4.67 * (1.0 - exp(-1.68 * max(0.0, age - 0.099)));
	float width = 0.051 + 0.103 * abs(y);
	float miss = length(eye.xz + ray.xz * centre) / width;
	if (miss > 5.3 || centre < 0.0 || abs(y) > reach + 0.63) {
		return vec3(0.0);
	}
	float opening = smoothstep(0.49, 7.5, age);
	float span = 3.23 * width * inversesqrt(speed2);
	float ds = 2.0 * span / 16.0;
	float time = 3.82 * log(1.0 + age);
	vec3 light = vec3(0.0);
	for (int i = 0; i < 16; i++) {
		float dist = centre - span + (float(i) + 0.5 + 0.16 * jitter) * ds;
		vec3 hit = eye + dist * ray;
		float height = abs(hit.y);
		float w = 0.051 + 0.103 * height;
		vec2 p = spin(hit.xz / w, 4.15 * log(1.0 + height) - time);
		p.y += sin(3.4 * hit.y - time) * 0.19 * opening;
		vec3 q = vec3(p * 1.47, height * 5.1 - time * 2.53);
		float a = cloud_sample(q) - 0.5;
		float b = cloud_sample(q.zxy * 2.73 + 1.72 * a) - 0.5;
		float c = cloud_sample(q.yzx * 7.09 + 2.13 * b + 1.48 * a) - 0.5;
		float f = a + 0.53 * b + 0.31 * c;
		float r = length(p) + f * (0.076 + 0.27 * opening);
		float jet = bell(r / (0.29 + 0.19 * opening));
		float knot = 0.5 + 0.5 * cos(31.0 * log(1.0 + height) - 6.52 * time + 2.1 * f);
		float ring = bell((r - 0.83 + 0.11 * a) * 5.34) + 0.51 * bell((r - 1.38 + b * 0.3) * 9.5);
		float curl = bell(length(p - vec2(1.05, 0.0)) / 0.34);
		float colour = smoothstep(-0.28, 0.22, b + 0.66 * a);
		vec3 cool = mix(vec3(0.29, 0.043, 1.29), vec3(0.021, 0.61, 1.34), colour);
		vec3 core = vec3(0.77, 1.32, 1.48) * jet * (1.41 + 0.88 * knot);
		vec3 sheath = cool * ((ring + curl) * (0.29 + knot) + 0.21 * bell(r * 0.76));
		float head = 1.0 - smoothstep(0.68 * reach, reach, height);
		light += (core + sheath * (0.42 + 0.79 * colour)) * ds / w * head * exp(-0.84 * height);
	}
	float visible = (1.0 - smoothstep(0.68 * reach, reach, abs(y))) * exp(-0.72 * abs(y));
	// Resolve the thin spine analytically. Bright packets move outwards
	// inside the slower, turbulent sheath in both directions.
	float wave = 19.6 * log(1.0 + abs(y)) - 3.38 * time;
	float packet = bell((1.0 - cos(wave + 0.59 * sin(wave * 0.37))) * 3.9);
	float spine = bell(miss / (0.124 + 0.076 * opening + 0.12 * packet));
	light += vec3(0.53, 1.14, 1.94) * spine * visible * (1.73 + 2.6 * packet);
	light += vec3(0.017, 0.12, 0.55) * bell(miss / 2.56) * visible;
	return light * launch * (1.0 - smoothstep(3.5, 5.3, miss));
}

// A fast, irregular flash of illuminated gas passes the observer before
// the slower mass-bearing ejecta fill the view. The radius is independent
// of the optical zoom. The ring grows from the actual point of impact.
vec3 prompt_shock(vec3 eye, vec3 ray, float age, vec3 offset) {
	float active = pulse_window(age, vec4(0.0, 0.18, 1.2, 2.15));
	if (active <= 0.0) {
		return vec3(0.0);
	}
	float radius = 0.24 + 6.15 * age;
	vec3 tangent = eye - ray * dot(eye, ray);
	float r = length(tangent) / radius;
	if (r < 0.48 || r > 1.26) {
		return vec3(0.0);
	}
	vec3 p = tangent / (radius * r);
	vec3 q = p * 5.16 + offset + (r - 0.91) * vec3(4.31, 5.53, 3.74);
	float a = cloud_sample(q) - 0.5;
	float b = cloud_sample(q.zxy * 2.44 + a * 1.84) - 0.5;
	float c = cloud_sample(q.yzx * 6.17 + b * 1.98) - 0.5;
	float d = cloud_sample(q * 16.22 + b * 1.37 + c * 1.5) - 0.5;
	float f = a + 0.58 * b + 0.21 * c + 0.11 * d;
	float gap = r - 0.98 - 0.089 * f + 0.12 * p.y * p.y;
	float rim = shock(gap, 0.009 + 0.009 * (a + 0.5)) + 0.38 * shock(gap + 0.104 + 0.05 * b, 0.007);
	float bow = bell((gap + 0.044) / 0.11);
	float heat = smoothstep(-0.31, 0.46, f - 0.54 * c);
	vec3 tint = mix(vec3(1.09, 0.41, 0.046), vec3(0.17, 0.56, 1.03), smoothstep(0.17, 0.68, abs(p.y) + 0.34 * b));
	vec3 light = tint * (0.26 * bow + rim * (0.26 + 0.68 * heat)) * (0.37 + heat + 0.61 * d);
	return light * active * pulse_window(r, vec4(0.48, 0.66, 1.18, 1.26));
}

// The prompt flash escapes through gaps in the fast ejecta. Sample
// angular structure in world space so shafts keep their direction as
// the camera moves, with separate speeds for the leading knots.
vec3 breakout_rays(vec3 eye, vec3 ray, float age, vec3 offset) {
	float pulse = pulse_window(age, vec4(0.013, 0.29, 0.94, 4.63));
	if (pulse <= 0.0) {
		return vec3(0.0);
	}
	vec3 tangent = eye - ray * dot(eye, ray);
	float distance_to_flash = length(tangent);
	float radius = 0.41 + 5.9 * age;
	float r = distance_to_flash / radius;
	if (r > 1.92 || distance_to_flash < 0.032) {
		return vec3(0.0);
	}
	vec3 direction = tangent / distance_to_flash;
	vec3 q = direction * 6.41 + offset;
	float a = cloud_sample(q + 0.19 * age) - 0.5;
	float b = cloud_sample(q.zxy * 2.91 + 1.21 * a) - 0.5;
	float c = cloud_sample(q.yzx * 6.53 + 2.28 * b + 0.19 * r) - 0.5;
	float d = cloud_sample(q * 17.21 + 1.36 * c + 1.9 * b + 0.36 * r) - 0.5;
	float e = cloud_sample(q.zxy * 39.62 + 2.36 * d + 0.51 * r) - 0.5;
	float f = a + 0.77 * b + 0.47 * c + 0.19 * d;
	float lane = smoothstep(-0.19, 0.59, f);
	float clear = smoothstep(0.11, 0.73, c + 0.54 * d + 0.29 * b);
	float shaft = 0.053 + 0.38 * lane * lane + (0.94 + e) * clear * clear;
	float head = 0.73 + 0.61 * b + 0.33 * c + 0.19 * d + 0.13 * a;
	float flash = bell((r - head) / 0.061) * smoothstep(0.221, 0.61, d + 0.73 * e);
	float streak = exp(-3.27 * max(0.0, head - r)) * (1.0 - smoothstep(head, head + 0.072, r));
	float scatter = exp(-2.1 * r) * (1.0 - smoothstep(0.87, 1.53, r));
	float cold = smoothstep(0.19, 0.72, abs(direction.y) + 0.21 * f);
	vec3 tint = mix(vec3(1.43, 0.44, 0.089), vec3(0.11, 0.42, 1.36), cold);
	vec3 light = mix(tint, vec3(1.0, 0.87, 0.69), clear * 0.54) * shaft * (scatter + streak * 0.78);
	light += vec3(0.98, 0.94, 0.81) * flash * lane * 1.31;
	return light * pulse * smoothstep(0.032, 0.64, distance_to_flash) * exp(-0.45 * age);
}
