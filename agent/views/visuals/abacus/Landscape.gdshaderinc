// A moving blue-green landscape, from a single 64 KiB tile. The same paper
// grain becomes rolling fog, vertical brush marks and broken gold leaf.
uniform sampler2D paper_grain : filter_linear, repeat_enable;
uniform vec2 gaze;

float ink_sample(vec2 p) {
	vec2 f = fract(p);
	return textureLod(paper_grain, (floor(p) + f * f * (3.0 - 2.0 * f) + 0.5) / 256.0, 0.0).r;
}

float wash(vec2 p) {
	mat2 octave = mat2(vec2(1.59, 1.32), vec2(-1.32, 1.59));
	float result = 0.51 * ink_sample(p);
	p = octave * p;
	result += 0.255 * ink_sample(p);
	p = octave * p;
	result += 0.13 * ink_sample(p);
	p = octave * p;
	result += 0.066 * ink_sample(p);
	return result + 0.039 * ink_sample(octave * p);
}

// Several jagged ridges with independent parallax. Only the upper edge
// takes the gold leaf. Dense, broken, vertical strokes cut the rock faces.
vec3 peaks(vec3 sky, vec2 p, float height, float depth, float pixel, float fleck, float t) {
	p.x += depth * (0.24 * gaze.x + 0.15 * sin(t * 0.17)) + 12.81 * depth;
	float v = p.x * (0.96 + 0.35 * depth) + p.y * (0.071 - 0.18 * depth);
	float rock = wash(vec2(v * 1.56, 2.35 + 6.5 * depth));
	float crest = 1.0 - abs(ink_sample(vec2(v * 1.43, depth * 14.0)) * 2.0 - 1.0);
	float ridge = height + 2.03 * (rock - 0.5) + 0.28 * crest;
	ridge += 0.12 * (ink_sample(vec2(v * 29.0, 8.2)) - 0.5) + 0.049 * (fleck - 0.5);
	float d = ridge - p.y;
	if (d < -0.52) { return sky; }
	vec2 brush = vec2(v * 14.0 + 1.9 * rock + 0.56 * sin(v * 5.0 + p.y), p.y * 2.1);
	float strokes = wash(brush);
	float veins = ink_sample(brush * vec2(3.17, 1.8));
	float light = exp(-abs(d) * 1.62) * (0.06 + 0.92 * strokes * strokes + 0.11 * veins);
	float mist = wash(vec2(p.x * 0.84 + depth * t * 0.104, p.y * 4.2));
	light += mist * mist * smoothstep(0.23, 0.94, d) * 0.68;
	vec3 wall = daylight ? vec3(0.098, 0.31, 0.324) : vec3(0.015, 0.039, 0.083);
	vec3 jade = daylight ? vec3(0.52, 0.69, 0.61) : vec3(0.054, 0.422, 0.421);
	vec3 leaf = daylight ? vec3(0.71, 0.41, 0.121) : vec3(0.99, 0.661, 0.263);
	float sun = (0.29 + 0.53 * rock) * (0.41 + 0.58 * fleck);
	float glint = (0.18 + 0.83 * veins) * exp(-abs(d) * 18.0);
	glint += line(d, 0.006, pixel * 2.26) + 0.42 * line(d - 0.061 + 0.022 * strokes, 0.004, pixel * 1.92);
	vec3 face = mix(wall, jade, light + 0.22 * (1.0 - depth));
	face = mix(face, sky, (1.0 - depth) * 0.53 + (daylight ? 0.33 : 0.08));
	sky = mix(sky, face, smoothstep(-pixel * 1.2, pixel * 1.4, d));
	return mix(sky, leaf, min(0.82, sun * glint));
}

vec3 landscape(vec2 p, float pixel, float t, float drift) {
	float d = length(p);
	vec2 q = p + gaze * 0.13;
	float wing = smoothstep(3.37, 6.74, abs(q.x) + 0.29 * abs(q.y));
	// The nebula follows the outer rim of the clock. Two flows pass
	// through one another at different speeds without moving the horizon.
	vec2 band = vec2(q.x * 0.38, 0.51 * q.y + 1.23);
	band.y += 0.38 * sin(1.46 * band.x + t * 0.12) - 0.92 * wing;
	vec2 warp = vec2(wash(band * 1.4 + vec2(1.5, 0.051 * t)),
			wash(band * 1.57 + vec2(-0.04 * t, 7.89)));
	vec2 fold = band * vec2(1.61, 2.72) + 3.17 * warp;
	float scroll = wash(fold + vec2(0.048 * t, 0.52 * sin(t * 0.134)));
	float lace = wash(fold * 2.93 + scroll * 1.82 - t * 0.067);
	float haze = 0.51 * scroll + 0.238 * lace + 0.251 * warp.x;
	float arch = exp(-0.68 * abs(0.37 * d - 1.84 - 0.46 * (warp.y - 0.5)));
	float veil = 0.31 + 0.69 * smoothstep(2.46, 5.47, d);
	float cloud = smoothstep(0.285, 0.79, haze) * arch * veil;
	vec3 deep = daylight ? vec3(1.0, 0.973, 0.898) : vec3(0.011, 0.026, 0.075);
	vec3 blue = daylight ? vec3(0.46, 0.733, 0.73) : vec3(0.018, 0.31, 0.429);
	vec3 fog = daylight ? vec3(0.956, 0.758, 0.494) : vec3(0.148, 0.787, 0.674);
	vec3 sky = mix(deep, blue, cloud * 0.84 + 0.067);
	float gleam = pow(cloud, 2.92) * (0.67 + 0.47 * drift);
	sky = mix(sky, fog, gleam);
	float fine = textureLod(paper_grain, p / (256.0 * pixel), 0.0).r;
	vec3 saffron = daylight ? vec3(0.765, 0.48, 0.146) : vec3(1.0, 0.646, 0.284);
	float gild = smoothstep(0.551, 0.724, haze) * smoothstep(0.39, 0.8, lace);
	sky = mix(sky, saffron, gild * (0.31 + 0.62 * fine) * arch * veil);
	// A band of high-altitude mist separates the three mountain planes.
	vec2 foot = vec2(q.x, 0.5 * field.y - p.y);
	float horizon = 0.38 + 2.03 * wing + 0.18 * sin(q.x * 0.84) - 0.11 * gaze.y;
	float glow = exp(-0.93 * abs(foot.y - horizon - 0.08 - warp.y));
	sky = mix(sky, saffron, glow * (0.12 + 0.27 * warp.x) * (0.58 + 0.42 * wing));
	if (foot.y < horizon + 2.1) {
		sky = peaks(sky, foot, horizon + 0.16, 0.17, pixel, fine, t);
		float vapour = wash(vec2(0.81 * q.x + 0.11 * t, 4.53 * foot.y));
		float valley = exp(-abs(foot.y - 0.61 * horizon - 0.32 * vapour) * 2.42);
		sky = mix(sky, daylight ? deep : blue, 0.52 * vapour * valley);
		sky = peaks(sky, foot, horizon * 0.71 - 0.11, 0.55, pixel, fine, t);
		sky = mix(sky, daylight ? deep : fog, 0.24 * vapour * valley * valley);
		sky = peaks(sky, foot, horizon * 0.49 - 0.38, 1.0, pixel, fine, t);
	}
	float vignette = smoothstep(0.21, 0.78, length(p / field));
	sky *= 1.0 - (daylight ? 0.064 : 0.39) * vignette;
	return sky + (fine - 0.5) * (daylight ? 0.029 : 0.023);
}
