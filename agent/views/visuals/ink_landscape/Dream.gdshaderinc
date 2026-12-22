uniform sampler2D grove : filter_linear_mipmap, repeat_disable;

// A snow shelf running out from the pines. The track shares this contour.
vec4 deer_bank(vec4 ground, vec2 p, float age, float fibre) {
	if (p.x > 0.372 || p.y < 0.42 || p.y > 0.95) { return ground; }
	float aspect = extent.x / extent.y;
	float rim = 0.853 - 0.031 * cos(7.63 * p.x) + 0.005 * sin(74.0 * p.x);
	float pale = smoothstep(0.12, 1.32, age);
	float dry = noise(p * vec2(111.9, 349.4)) - 0.5;
	float shore_y = p.y - rim - 0.011 * dry + 0.003 * fibre;
	float inside = 1.0 - smoothstep(0.274, 0.327, p.x + 0.017 * dry + 8.4 * shore_y * shore_y);
	float slope = smoothstep(-0.098, -0.02, shore_y) * (1.0 - smoothstep(-0.003, 0.005, shore_y));
	float colour = 0.74 + 0.19 * noise(p * vec2(21.0, 68.0));
	vec3 snow = night ? vec3(0.53, 0.656, 0.747) * colour : vec3(0.934, 0.963, 0.981);
	ground = glaze(ground, snow, pale * inside * slope * (0.94 + dry * 0.103));
	float scarp = 1.0 - smoothstep(0.0007, 0.007, abs(shore_y));
	ground = glaze(ground, vec3(0.12, 0.19, 0.217), pale * inside * scarp * (0.42 + 0.56 * dry));
	float width = clamp(0.443 / aspect, 0.131, 0.281);
	vec2 size = vec2(width, min(0.413, width * 0.71 * aspect));
	vec2 tree = vec2((p.x + 0.054) / size.x, (p.y - 0.841) / size.y + 0.891);
	return paint_plate(ground, grove, tree, size, 0.94, age, 0.0);
}


// A lantern is the eye. The two trails of rising vapour complete the head
// briefly, when the nearer bank of cloud rolls off the ridge.
vec4 breathing_ridge(vec4 ground, vec2 uv, float age, float cloud) {
	float t = page_time;
	float wake = smoothstep(13.4, 16.93, t) * (1.0 - smoothstep(19.74, 22.91, t));
	if (wake < 0.001 || age < 0.21) { return ground; }
	vec2 q = (uv - vec2(0.535, 0.415)) * vec2(2.50, 1.0);
	float orifice = length(q * vec2(1.0, 1.72));
	float slit = 1.0 - smoothstep(0.004, 0.014, orifice);
	float glint = 1.0 - smoothstep(0.0002, 0.0051, orifice);
	float flicker = 0.94 - 0.089 * sin(wind * 1.59) - 0.05 * sin(wind * 5.7);
	float flame = 0.91 * slit + 0.47 * exp(-19.1 * length(q));
	ground = glaze(ground, vec3(1.0, 0.491, 0.094), flame * wake * flicker);
	ground = glaze(ground, vec3(1.0, 0.914, 0.546), wake * glint);
	float run = -q.x - 0.176;
	if (run > 0.0 && run < 0.63) {
		float curl = sin(run * 17.1 - 0.72 * wind) * (0.021 + 0.069 * run);
		float vapour = abs(q.y - 0.043 + run * 0.237 - curl - 0.027 * (cloud - 0.5));
		float density = smoothstep(0.002, 0.077, run) * (1.0 - smoothstep(0.37, 0.61, run));
		float dissolve = 1.0 - smoothstep(0.006, 0.044 + 0.084 * run, vapour);
		ground = glaze(ground, night ? vec3(0.71, 0.755, 0.681) : vec3(1.0, 0.966, 0.907), density * dissolve * cloud * wake * 0.61);
	}
	return ground;
}
