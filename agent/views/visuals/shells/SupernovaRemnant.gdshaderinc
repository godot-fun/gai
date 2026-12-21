// Resolve wisps much thinner than the spacing of the volume samples.
// Each ionisation front crosses a different stratum of the ejecta.
// Sample its near and far hemispheres separately, including the grazing
// chord where the luminous edges overlap.
vec4 remnant_filaments(vec3 eye, vec3 ray, vec3 offset, float growth, float elapsed) {
	float center = -dot(eye, ray);
	vec3 tangent = eye + ray * center;
	float impact = length(tangent);
	if (center <= 0.0 || impact > 1.48) {
		return vec4(0.0, 0.0, 0.0, 1.0);
	}
	vec3 seed_pos = tangent * 2.6 + offset;
	float a = cloud_sample(seed_pos + vec3(0.11, -0.04, 0.12) * elapsed) - 0.5;
	float b = cloud_sample(seed_pos.zxy * 2.2 + a * 1.19) - 0.5;
	float c = cloud_sample(seed_pos.yzx * 4.8 + b * 0.83 + a * 0.66) - 0.5;
	float edge = impact + 0.29 * a + 0.19 * b + 0.083 * c + 0.068 * sin(5.3 * tangent.x + growth * 1.9);
	vec3 luminous = vec3(0.0);
	float through = 1.0;
	for (int i = 0; i < 2; i++) {
		float side = i == 0 ? -1.0 : 1.0;
		float radius = 0.88 + 0.091 * side;
		float chord = sqrt(max(0.0, 1.27 - impact * impact) + 0.145) - sqrt(0.145);
		vec3 point = tangent - ray * (side * chord);
		point.xz = rotate(point.xz, 0.21 + 0.12 * growth);
		point.y += 0.092 * sin(4.6 * point.x + point.z + growth);
		vec3 p = point * 2.62 + offset + side * 2.78;
		float clump = cloud_sample(p * 0.83);
		float knot = cloud_field(p + 0.46 * vec3(a, b, c));
		float curl = cloud_field(p.zyx * 2.6 + knot * 1.52 - elapsed * 0.09);
		float thread = cloud_field(p.yzx * 10.1 + 2.16 * curl + 1.23 * knot);
		float dust = cloud_field(p * 26.1 - 1.8 * thread + 1.1 * curl);
		float d = edge - radius + 0.21 * (knot - 0.5) + 0.115 * (curl - 0.5) + 0.044 * (thread - 0.5);
		float skin = shock(d, 0.009) + 0.56 * shock(d - 0.068 + 0.12 * c, 0.005);
		float threads = bell((knot + curl * 0.47 + 0.22 * thread - 0.835) * 41.0);
		threads += 0.72 * bell((curl + thread * 0.23 + 0.063 * dust - 0.611) * 58.0);
		float froth = bell((thread - 0.535) * 25.0) + 0.71 * bell((dust - 0.58) * 19.0);
		float veil = bell((d + 0.053) / 0.21) * (0.073 + 0.47 * threads + 0.13 * froth);
		float filament = (1.05 * skin + veil) * (0.081 + 1.63 * dust);
		float patches = smoothstep(0.36, 0.74, 0.57 * clump + 0.24 * knot + 0.19 * curl + 0.36 * a);
		float density = filament * (0.024 + 1.69 * patches);
		float ion = smoothstep(0.31, 0.76, 0.55 + 0.29 * side + 0.27 * point.y - a + 0.61 * (thread - 0.5));
		vec3 oxygen = mix(vec3(0.096, 0.22, 0.98), vec3(0.04, 1.0, 0.94), smoothstep(0.35, 0.78, curl));
		vec3 hydrogen = mix(vec3(1.0, 0.046, 0.24), vec3(1.0, 0.62, 0.083), smoothstep(0.29, 0.71, thread));
		vec3 tint = mix(hydrogen, oxygen, ion);
		vec3 lace = tint * density + vec3(0.24, 0.13, 0.69) * veil * 0.41;
		lace += vec3(0.66, 0.64, 0.41) * skin * patches * threads * (0.21 + 1.29 * dust);
		float absorption = exp(-0.68 * patches * bell((d + 0.124) / 0.18) * smoothstep(0.45, 0.61, curl) - 0.18 * density);
		luminous = luminous * absorption + lace;
		through *= absorption;
	}
	float edge_fade = 1.0 - smoothstep(1.26, 1.48, impact);
	return vec4(luminous * edge_fade, mix(1.0, through, edge_fade));
}

// A blue wind from the surviving core. Project the equatorial waves on
// a tilted plane and measure each ray's closest approach to the spin
// axis, so the two bent polar jets can be seen emerging from the cavity.
vec3 pulsar_wind(vec3 eye, vec3 ray, vec3 offset, float age) {
	float centre = -dot(eye, ray);
	float distance_to_star = length(eye + ray * centre);
	if (centre <= 0.0 || distance_to_star > 0.57) {
		return vec3(0.0);
	}
	float elapsed = age - 19.0;
	float twist = 0.24 + 0.063 * sin(elapsed * 0.61);
	eye.xy = rotate(eye.xy, twist);
	ray.xy = rotate(ray.xy, twist);
	eye.yz = rotate(eye.yz, 0.39);
	ray.yz = rotate(ray.yz, 0.39);
	float t = -dot(eye.xz, ray.xz) / max(0.001, dot(ray.xz, ray.xz));
	vec3 p = eye + t * ray;
	float h = abs(p.y);
	float drift = h * 29.0 - elapsed * 1.47;
	float curl = cloud_field(p * 23.1 + offset - elapsed * 0.19);
	float width = 0.004 + 0.039 * h + 0.024 * h * curl;
	float bend = p.y * (0.73 * h + 0.084 * sin(drift * 0.58) + 0.12 * (curl - 0.5));
	float radius = length(p.xz - vec2(bend, 0.041 * h * cos(drift))) / width;
	float jet = (0.57 * bell(radius) + 0.16 * bell(0.38 * radius)) * bell(h / 0.36);
	jet *= (0.27 + 1.21 * curl) * (0.76 + 0.24 * sin(drift + 3.61 * curl)) * (p.y > 0.0 ? 0.77 : 1.19);
	float rings = 0.0;
	if (ray.y < -0.045) {
		vec3 plane = eye - ray * (eye.y / ray.y);
		float r = length(plane);
		if (r < 0.31) {
			float gas = cloud_field(plane * 29.0 + offset + elapsed * 0.22);
			float wave = 0.5 + 0.5 * cos(r * 103.0 - elapsed * 2.1 + 2.7 * gas);
			float lip = bell((r - 0.098 + 0.038 * (gas - 0.5)) * 88.0);
			rings = (0.09 * wave * wave + 0.31 * lip) * bell(r / 0.171) * (0.39 + gas + plane.z * 3.6);
		}
	}
	vec3 inner = vec3(0.11, 0.55, 1.0) * (jet + rings + 0.24 * bell(distance_to_star / 0.105));
	inner += vec3(0.66, 0.91, 1.0) * (bell(distance_to_star / 0.024) + jet * jet);
	return inner * (1.0 - smoothstep(0.42, 0.57, distance_to_star));
}

// In time lapse a reverse shock illuminates progressively more of the
// expanding debris. At first the fast fingers can still be picked out
// against a dark sky. Later the much older surrounding wind glows too.
vec4 cooling_remnant(vec3 eye, vec3 ray, vec3 offset, float age, float growth, vec4 background, vec4 residue, float hot) {
	float illumination = smoothstep(20.1, 28.75, age);
	residue.rgb = mix(residue.rgb, residue.bgr, 0.72 * growth);
	eye.xy = rotate(eye.xy, 0.436);
	ray.xy = rotate(ray.xy, 0.436);
	vec3 shape = vec3(1.19 + 0.36 * growth, 0.86 - 0.11 * growth, 0.82);
	vec4 folds = remnant_filaments(eye / shape, normalize(ray / shape), offset, growth, (age - 20.0) * 0.39);
	float cool = 0.16 + 0.84 * smoothstep(19.0, 24.9, age);
	float behind = mix(1.0, folds.a, cool);
	vec3 result = background.rgb * (0.062 + 0.95 * illumination) * behind;
	float core = pulse_window(age, vec4(17.9, 20.1, 28.1, 34.4));
	if (core > 0.0) {
		float cavity = bell(length(cross(eye, ray)) / (0.12 + 0.25 * growth));
		residue.rgb *= 1.0 - 0.87 * cavity * core;
		result += pulsar_wind(eye, ray, offset, age) * core * behind;
	}
	result += residue.rgb * hot * behind + folds.rgb * cool;
	return vec4(result, background.a * behind * mix(1.0, residue.a, hot));
}

// Follow the same volume from the first flash to the look back. A single
// integration serves both shots, with the observer in units of the visible
// shock radius. The first incandescent fingers fade as the wisps light up.
vec4 stellar_debris(vec3 eye, vec3 ray, vec4 background, float jitter) {
	float age = mod(blast_age, STELLAR_SECONDS);
	float echo = pulse_window(age, vec4(15.1, 18.9, 31.0, 39.0));
	if (echo <= 0.0 && (blast_age <= -3.4 || blast_age >= 7.4)) {
		return background;
	}
	vec3 offset = vec3(seed_offset(), fract(seed * 0.0721) * 60.0);
	float growth = smoothstep(19.46, 27.94, age);
	float scale = echo > 0.0 ? 0.41 + 0.53 * growth : 1.0;
	vec3 origin = eye / (stellar_radii.y * scale);
	float heat = echo > 0.0 ? 1.0 - smoothstep(19.75, 26.5, age) : pulse_window(blast_age, vec4(0.0, 0.12, 4.3, 6.8));
	vec4 debris = vec4(0.0, 0.0, 0.0, 1.0);
	if (heat > 0.0) {
		float drift = echo > 0.0 ? 2.12 + 0.076 * (age - 20.0) : blast_age;
		debris = blast_volume(origin, ray, offset, jitter, drift);
	}
	if (echo > 0.0) {
		vec4 remnant = cooling_remnant(origin, ray, offset, age, growth, background, debris, heat);
		return mix(background, remnant, echo);
	}
	return supernova(eye, ray, offset, background, debris, heat);
}
