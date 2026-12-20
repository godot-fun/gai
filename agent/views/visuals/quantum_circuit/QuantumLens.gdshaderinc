float beam(float d, float width) {
	float x = d / width;
	return 1.0 / (1.0 + x * x);
}

// The core, diffraction streak and scattered light have different lifetimes.
// Keep a small luminous seed after the streak and the glass have gone.
vec3 lens_focus(vec2 p, float r, float radius, float px, float lens_age, float luminosity) {
	float residual = smoothstep(-0.056, 0.024, lens_age) * (1.0 - smoothstep(0.22, 0.35, lens_age));
	float pin = 0.33 * residual + 2.84 * luminosity;
	float size = max(px, 0.025 + 0.046 * luminosity);
	float core = beam(r, size);
	float last = smoothstep(0.41, 1.09, lens_age);
	float haze = beam(r, 0.22 + 0.42 * radius - 0.068 * last) * (0.24 * residual + 0.74 * luminosity);
	float mist = beam(r, 0.64 + 0.40 * radius - 0.22 * last) * (0.095 * residual + 0.17 * luminosity);
	float streak = luminosity * (1.0 - smoothstep(0.36, 0.72, lens_age));
	float span_x = 0.19 + streak * (0.55 + 0.94 * smoothstep(-0.4, 1.3, p.x));
	float ray = beam(p.y, max(px, 0.012)) * beam(p.x, span_x);
	float shaft = beam(p.x, max(px * 0.93, 0.009)) * beam(p.y, 0.30);
	float diffraction = beam(p.y, 0.061) * beam(p.x, span_x * 0.73);
	float feather = 1.0 - smoothstep(1.25, 3.62, abs(p.x) / span_x);
	float halo = beam(abs(p.y) - 0.047, 0.027) * beam(p.x, span_x * 0.97);
	float star = (1.31 * ray + 0.65 * shaft + 0.31 * diffraction) * streak * feather;
	float cross_ray = beam(abs(p.y) - 0.54 * abs(p.x), max(px, 0.007)) * beam(r, 0.19);
	star += 0.13 * cross_ray * streak * streak;
	float cool = (0.33 + 1.26 * last) * mist + 0.48 * last * haze;
	cool += (0.43 * diffraction + 0.14 * halo) * streak * feather;
	return vec3(haze + mist + 0.18 * star, cool, pin * core + star);
}

// The same curved paths run in opposite directions at dawn and at rest. Seed each sector
// once, so pausing or dropping a frame never changes a particle's path.
vec3 lens_grains(float r, float angle, float radius, float px, float grain_age, float winding) {
	float orbit = angle - 1.33 * winding + 0.74 * r;
	float cell = (orbit / TAU + 0.5) * 23.0;
	float id = mod(floor(cell), 23.0);
	vec3 seed = fract(sin((id + 2.0) * vec3(81.13, 53.6, 19.61)) * vec3(396.54, 736.45, 746.3));
	float target = radius * (0.46 + 1.18 * seed.x) + 0.42 * (1.0 - winding) * seed.y;
	float dx = (fract(cell) - 0.5 + 0.55 * (seed.z - 0.5)) * TAU / 23.0;
	float width = max(px * 0.77, 0.008 + 0.006 * seed.y);
	float dot_light = beam(dx * r, width) * beam(r - target, width * 1.19);
	float trail = beam(dx * r, width) * beam(r - target - 0.05, 0.064);
	float life = smoothstep(-0.01, 0.12, grain_age) * smoothstep(0.095, 0.56, radius) * seed.y;
	life *= 1.0 - smoothstep(0.34, 0.5, abs(fract(cell) - 0.5));
	return vec3(0.13 * trail, 0.31 * trail, 1.69 * dot_light) * life;
}
