// Fixed studio. The softbox has two broad diffusion panels, a narrow
// exposed strip and black flags. The long side lamp and the warm card
// have different spectra. Sample their reflections, never a copy of text.
vec2 studio_direction(vec3 ray, vec3 origin, float height) {
	// Place the cards at finite distance so the curved front surface and
	// the returning ray from inside the element see different projections.
	vec2 parallax = (center_uv - vec2(0.5)) * vec2(0.105, 0.070);
	float z = 0.19 + 0.81 * max(ray.z, 0.0);
	return ray.xy / z * (1.0 - 0.092 * (height - 0.78 + origin.z)) + 0.062 * origin.xy + parallax;
}

// RGB is incident radiance. Alpha is the footprint of the black flag.
vec4 studio(vec2 q, float blur) {
	float a = dot(q, KEY_LIGHT);
	float b = dot(q, CROSS_LIGHT);
	// Rectangular diffuser behind a pair of barn doors, with one exposed tube.
	float cut = a + 0.30 * b * b - 0.05 * b;
	float panel = band(cut, 0.49, 0.862, 0.048 + blur) * band(b, -0.68, 0.62, 0.046 + blur);
	float feather = smoothstep(0.46, 0.88, cut);
	float gap = band(b + 0.08 * a, -0.246, -0.208, 0.012 + blur);
	float tube = band(cut, 0.842, 0.892, 0.014 + blur) * band(b, -0.66, 0.61, 0.034 + blur);
	float split = 0.13 * (1.0 - smoothstep(0.635, 0.775, stage));
	float line = strip(cut - (0.897 + split), 0.006 + blur) * band(b, -0.66, 0.61, 0.048 + blur);
	line *= 0.023 / (0.023 + blur);
	float window = (panel * (0.048 + 0.67 * feather) + 1.24 * tube + 0.50 * line) * (1.0 - 0.78 * gap);
	float door = band(cut, 0.46, 0.93, 0.023 + blur) * band(b, -0.78, 0.75, 0.020 + blur);
	float right_edge = q.x - q.y * 0.16 + 0.35 * q.y * q.y;
	float rim = band(right_edge, 1.05, 1.087, 0.019 + blur) * band(q.y, -0.74, 0.42, 0.094 + blur);
	float warmth = strip(q.y - 1.13 + q.x * 0.23, 0.13 + blur) * band(q.x, -0.74, 0.32, 0.13);
	float flag = band(right_edge, 0.72, 1.034, 0.054 + blur) * band(q.y, -0.62, 0.38, 0.10 + blur);
	vec3 room = mix(vec3(0.022, 0.034, 0.067), vec3(0.12, 0.25, 0.33), smoothstep(-0.56, 0.98, a));
	if (light_theme) {
		// Negative fill on white paper makes the curvature readable.
		room = vec3(0.64, 0.77, 0.99) * (0.95 + 0.16 * a);
		room *= 1.0 - 0.98 * band(cut, 0.38, 0.86, 0.048 + blur) * band(b, -0.78, 0.76, 0.037 + blur);
	}
	room *= 1.0 - 0.97 * flag;
	room += vec3(0.57, 0.84, 1.0) * (window * 2.35 + 0.085 * door);
	// One end of the diffuser catches an exposed lamp. Its image is
	// reflected from the rear element as well, at a different scale.
	float spot = strip(cut - 0.857, 0.031 + blur) * strip(b - 0.372, 0.067 + blur);
	float bloom = strip(cut - 0.842, 0.124 + blur) * strip(b - 0.372, 0.18 + blur);
	spot *= 0.054 / (0.054 + blur);
	room += vec3(0.76, 0.93, 1.0) * (tube * strip(b - 0.365, 0.18) * 1.68 + 4.35 * spot + 0.65 * bloom);
	room += vec3(0.58, 0.74, 1.0) * (rim * 2.10 + 0.20 * strip(right_edge - 1.12, 0.12));
	room += vec3(1.0, 0.72, 0.40) * warmth * 0.65;
	return vec4(room, flag);
}

// Three spectral samples of two thin films. Optical round trips and RGB
// wavelengths are in nanometres. A second, weaker coating shifts the tint
// of the rear reflection without staining the transmitted type.
vec3 film_response(float cosine, float layer) {
	vec3 wave = vec3(650.0, 545.0, 455.0);
	float sine2 = max(0.0, 1.0 - cosine * cosine);
	float travel_a = (966.0 + 38.0 * layer) * sqrt(1.0 - sine2 / (1.38 * 1.38));
	float travel_b = (536.0 - 25.0 * layer) * sqrt(1.0 - sine2 / (2.03 * 2.03));
	vec3 residual = 0.68 + 0.30 * cos(TAU * travel_a / wave) + 0.11 * cos(TAU * travel_b / wave);
	return mix(residual, vec3(1.0), 0.10 + 0.29 * layer);
}

// Reflect at the back, then exit through the front. A secondary virtual
// image has a different scale and parallax from the surface reflection.
vec3 rear_image(GlassPath path, float nz, float height, float back_cos) {
	vec3 bounce = reflect(path.inside, path.back_normal);
	vec3 exit_point = hit_cap(path.rear, bounce, front_center(), FRONT_R, 1.0);
	vec3 inward = (vec3(0.0, 0.0, front_center()) - exit_point) / FRONT_R;
	vec3 ghost = refract(bounce, inward, IOR);
	float transmission = 1.0 - dielectric(-dot(inward, bounce), max(0.0, -dot(inward, ghost)), 1.0 / IOR);
	vec3 ray = to_room(ghost, nz);
	vec2 uv = studio_direction(ray, to_room(exit_point, nz), height);
	float window = smoothstep(0.06, 0.48, ray.z);
	return studio(uv, 0.052).rgb * window * transmission * film_response(back_cos, 1.0);
}
