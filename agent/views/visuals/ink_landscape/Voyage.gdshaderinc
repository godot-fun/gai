// The three windows move across one continuous water plane. Switching
// the middle window only evicts a plate wholly outside the canvas.
uniform bool voyage = false;
uniform int station = 0;
uniform float camera_x;
uniform float distance_along = 0.0;
uniform vec4 west;
uniform vec4 middle;
uniform vec4 east;

float coast_foot(int index) {
	if (index == 0) { return 0.858; }
	if (index == 1) { return 0.744; }
	if (index == 2) { return 0.885; }
	if (index == 3) { return 0.919; }
	if (index == 4) { return 0.965; }
	if (index == 5) { return 0.89; }
	if (index == 6) { return 0.979; }
	if (index == 7) { return 0.921; }
	if (index == 8) { return 0.835; }
	return 0.778;
}

vec4 coast(vec4 ground, sampler2D image, int index, vec4 rect, vec2 p, float fog, float t) {
	if (index < 0 || index > 9 || p.x < rect.x || p.x > rect.x + rect.z) { return ground; }
	vec2 uv = (p - rect.xy) / rect.zw;
	float cut = 0.042 * (noise(uv * vec2(3.8, 15.7)) - 0.5) + 0.039 * (fog - 0.48);
	float veil = smoothstep(0.003, 0.163, uv.x + cut) * (1.0 - smoothstep(0.823, 1.003, uv.x + cut));
	veil *= smoothstep(0.0, 0.041, min(uv.x, 1.0 - uv.x));
	float foot = coast_foot(index);
	float depth = p.y - shore_line;
	if (depth > 0.0) {
		float stretch = 1.0 + 1.41 * smoothstep(0.0, 0.265, depth);
		float flow = noise(vec2(p.x * 14.361 - current * 0.38, 316.42 * depth - current * 2.1)) - 0.5;
		float ripple = noise(vec2(8.6 * uv.x, 103.0 * depth + current * 1.426)) - 0.5;
		vec2 ray = vec2(uv.x, foot - depth * stretch / rect.w);
		ray += vec2(flow * 0.147, ripple * 0.39) * smoothstep(0.001, 0.21, depth);
		float ink = load_ink(image, ray, 1.433 + 3.163 * smoothstep(0.011, 0.26, depth));
		float wave = 0.31 + 0.47 * flow + 0.32 * ripple;
		float fade = 1.0 - smoothstep(0.0, 0.289, depth);
		vec3 silver = night ? vec3(0.51, 0.657, 0.667) : vec3(0.18, 0.334, 0.328);
		return glaze(ground, silver, wave * ink * fade * veil * smoothstep(1.09, 1.94, t));
	}
	if (uv.y <= 0.0 || uv.y > 1.0) { return ground; }
	float mist = 1.0 - 0.53 * fog;
	float height = smoothstep(0.0, 0.067, uv.y);
	if (depth < -0.012) { height *= 1.0 - 0.19 * smoothstep(0.62, 0.888, fog); }
	if (index == 5 || index == 6 || index == 4) {
		height *= 1.0 - smoothstep(foot - 0.276, foot + 0.016, uv.y + 0.061 * (fog - 0.5));
	}
	// Behind a solid cliff the orb must not show through the ink.
	vec2 to_sun = (p - sun) * vec2(extent.x / extent.y, 1.0);
	if (length(to_sun) < 0.168) {
		vec2 orb_uv = (sun - rect.xy) / rect.zw;
		float mass = load_ink(image, orb_uv, 5.75);
		float edge = smoothstep(0.0, 0.156, min(orb_uv.x, 1.0 - orb_uv.x));
		float cover = smoothstep(0.021, 0.213, mass) * edge * smoothstep(0.0, 0.126, orb_uv.y);
		float silhouette = cover * (1.0 - smoothstep(sun_radius, 0.167, length(to_sun)));
		ground = mix(ground, ground * 0.01, silhouette);
	}
	float age = t - 0.576 - clamp(0.99 * uv.x + uv.y * 0.601, 0.0, 1.65);
	ground = paint_plate(ground, image, uv, rect.zw, veil * mist * height, age, wet.y);
	if (index == 7) {
		ground = cascade(ground, uv, age);
	}
	if (index == 9 || index == 1 || index == 0) {
		float sunset = night ? 0.91 : smoothstep(7.64, 8.79, distance_along) * 0.68;
		vec3 plate = textureLod(image, uv, 1.43).rgb;
		float amber = smoothstep(0.113, 0.459, plate.r - plate.b) * smoothstep(0.36, 0.678, plate.r);
		ground = glaze(ground, vec3(1.0, 0.649, 0.17), amber * sunset * veil * smoothstep(0.13, 1.13, age));
	}
	return ground;
}

vec4 journey(vec4 ground, vec2 p, float aspect, float fog, float cloud, float t, float fibre) {
	// Distant groups drift past slowly. A mirrored turn in the range is
	// hidden by a genuine valley, with a different height on the far side.
	float travel = p.x * max(0.33, 0.489 * aspect) + 0.349 * camera_x + 0.361;
	float summit = 0.872 + 0.173 * sin(travel * 4.98);
	vec2 distant = vec2(1.0 - abs(mod(travel, 2.0) - 1.0), 0.94 + (p.y - far_bank) / (far_height * summit));
	float fade = smoothstep(0.0, 0.071, min(distant.x, 1.0 - distant.x));
	ground = paint_plate(ground, ranges, distant, vec2(1.0, far_height), fade * (0.39 - 0.21 * fog), t - 0.31 - p.x, wet.x);
	ground = coast(ground, next_range, station - 1, west, p, fog, t);
	ground = coast(ground, shore, station, middle, p, fog, t);
	ground = coast(ground, next_shore, station + 1, east, p, fog, t);
	float bank_mist = smoothstep(0.24, 0.727, cloud) * (1.0 - smoothstep(0.024, 0.247, abs(p.y - 0.638)));
	float valley = smoothstep(2.73, 5.03, distance_along) * (1.0 - smoothstep(5.1, 7.72, distance_along));
	vec3 veil = night ? vec3(0.398, 0.528, 0.618) : vec3(0.982, 0.989, 0.975);
	ground = glaze(ground, veil, bank_mist * (0.273 + 0.693 * valley) * smoothstep(0.619, 1.433, t));
	if (p.y > far_bank) {
		// An out-of-bounds shore ray disables the ordinary single-bank reflection.
		ground = lake(ground, p, aspect, vec2(4.0, 0.0), vec2(5.0), t, fibre);
	}
	ground = hull(ground, p, fibre);
	// Closer spits of rock and reed beds cross the frame more quickly.
	float foreground = p.x + camera_x * 1.459;
	float offset = mod(foreground + 0.291, 4.713);
	float stretch = clamp(1.232 / aspect, 0.339, 1.31);
	vec2 size = vec2(0.721 * stretch, clamp(0.29 * aspect * stretch, 0.253, 0.39));
	vec2 branch = vec2(offset / size.x, (p.y - 1.039) / size.y + 0.891);
	float feather = smoothstep(0.0, 0.265, branch.x) * (1.0 - smoothstep(0.914, 1.0, branch.x));
	if (p.y > 0.56 && branch.x < 1.0) {
		ground = paint_plate(ground, bough, branch, size, feather, t - 1.74, wet.z);
	}
	vec2 rushes = vec2((1.83 - offset) / stretch, (p.y - 1.012) / 0.338 + 0.883);
	if (p.y > 0.67 && rushes.x > 0.0 && rushes.x < 1.0) {
		float fringe = smoothstep(0.0, 0.203, rushes.x) * (1.0 - smoothstep(0.86, 1.0, rushes.x));
		ground = paint_plate(ground, next_tree, rushes, vec2(stretch, 0.338), fringe, t - 1.79, wet.z);
	}
	return ground;
}
