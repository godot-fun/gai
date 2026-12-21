// Use the expanding shell's own coordinates so a fold keeps its identity
// while the observer catches up to it. The view eventually crosses the
// near side of every layer, leaving only a faint veil towards the remnant.
float cloud_sample(vec3 q) {
	return textureLod(turbulence, q / float(textureSize(turbulence, 0).x), 0.0).r;
}

float cloud_field(vec3 p) {
	float total = 0.0;
	float weight = 0.51;
	for (int i = 0; i < 6; i++) {
		total += weight * cloud_sample(p);
		p = p.zxy * 2.09 + vec3(6.1, 1.4, 7.3);
		p.xy = rotate(p.xy, 0.54);
		weight *= 0.50;
	}
	return total;
}

// A distant, inclined lane of dust seen through breaks in the gas. Its
// apparent size stays constant as the nearer layers rush past the lens.
vec3 distant_clouds(vec3 ray, vec3 offset) {
	vec3 p = ray;
	p.yz = rotate(p.yz, 0.11);
	p.xy = rotate(p.xy, -0.33);
	float a = cloud_field(p * 3.1 + offset);
	float b = cloud_field(p * 9.3 + 2.6 * a + offset.zxy);
	float c = cloud_field(p * 32.0 + 4.0 * b + offset.yzx);
	float h = p.y + 0.13 * (a - 0.5) + 0.053 * (b - 0.5) + 0.029 * (c - 0.5);
	float band = bell(h * 5.9) * (0.18 + smoothstep(0.33, 0.75, 0.65 * b + 0.35 * c));
	float light = bell(h * 15.0) * smoothstep(0.27, 0.65, c);
	float soot = bell((h + 0.031) * 20.0) * smoothstep(0.25, 0.56, b + (c - 0.5) * 0.46);
	vec3 tint = mix(vec3(0.095, 0.22, 0.57), vec3(0.73, 0.25, 0.21), smoothstep(0.34, 0.74, a));
	vec3 dust = tint * band * 0.52 + vec3(0.41, 0.36, 0.44) * light * (a + 0.18);
	return dust * (1.0 - 0.95 * soot) + vec3(0.038, 0.066, 0.16) * bell(h * 2.4) * b;
}

// Compress the flow along one dimension, then wind it back through
// itself. The hot leading rim and its cool trail share the same folds.
vec4 illuminated_fold(vec3 normal, vec3 offset, float layer, float time) {
	vec3 coord = normal;
	coord.xy = rotate(coord.xy, 0.34 + layer * 0.32);
	coord.y += 0.11 * sin(coord.x * 5.2 - layer * 1.7 + 1.6 * time);
	vec3 p = coord * vec3(5.0, 8.8, 4.6) + offset + vec3(layer * 7.73, 0.0, time * 3.8);
	float large = cloud_field(p);
	float slip = cloud_field(p.zxy * 1.82 - 1.7 * large);
	vec3 wind = vec3(large, slip, 0.5 * (large + slip)) - 0.5;
	float curl = cloud_field(p * 3.06 + 4.4 * wind);
	float ash = cloud_field(p * 12.5 + 7.0 * wind + 1.8 * curl);
	float folds = 0.62 * slip + 0.38 * large + 0.26 * (curl - 0.5) + 0.075 * (ash - 0.5);
	float thread = bell((folds - 0.553) * 37.0) + 0.58 * bell((folds - 0.512) * 63.0);
	float wisps = bell((curl - 0.52) * 16.0) + 0.42 * bell((ash - 0.54) * 26.0);
	float dust = smoothstep(0.32, 0.69, folds);
	float ridge = 0.22 * dust + (0.86 * thread + 0.23 * wisps) * (0.06 + 0.94 * dust);
	vec3 cool = mix(vec3(0.052, 0.095, 0.49), vec3(0.035, 0.84, 1.0), smoothstep(0.24, 0.78, curl));
	vec3 warm = mix(vec3(0.55, 0.037, 0.19), vec3(1.0, 0.48, 0.095), smoothstep(0.32, 0.72, ash));
	vec3 hue = mix(cool, warm, smoothstep(0.45, 0.66, large + layer * 0.09 - 0.07));
	vec3 light = hue * ridge * (0.21 + 1.22 * ash) + vec3(0.28, 0.36, 0.41) * thread * thread * dust * wisps;

	// The pole has been hollowed out by the wind. At grazing incidence the
	// shredded lip lights up long before the eye reaches the final skin.
	vec2 q = rotate(normal.xy, 0.55 - layer * 0.9);
	q.y += 0.029 * sin(19.0 * q.x + 1.7 * layer) + 0.048 * (slip - 0.5);
	q.x += 0.025 * cos(q.y * 24.0 + layer * 4.1) + 0.046 * (large - 0.5);
	float edge = length(q * vec2(0.77, 1.14)) + max(-normal.z, 0.0);
	edge += 0.082 * (large - 0.5) + 0.034 * (curl - 0.5) + 0.013 * (ash - 0.5);
	edge -= 0.105 - 0.059 * layer;
	float torn = smoothstep(-0.016, 0.035, edge);
	float skin = shock(edge, 0.0035) + 0.49 * shock(edge - 0.017 - 0.01 * (slip - 0.5), 0.0017);
	vec3 rim = mix(vec3(0.079, 0.76, 1.0), vec3(1.0, 0.39, 0.11), smoothstep(0.44, 0.59, large - q.y));
	float structure = (0.19 + dust) * (0.26 + ash + 0.91 * wisps);
	light *= torn * (0.43 + 0.29 * bell(edge / 0.07));
	light += rim * (1.44 * skin + 0.38 * bell(edge / 0.028)) * structure;
	return vec4(light, torn * (0.63 * dust + 0.35 * thread));
}

vec4 expelled_gas(vec3 eye, vec3 sight, float shell, float time) {
	vec3 offset = vec3(seed_offset(), seed * 0.078);
	vec3 shade = vec3(0.0);
	float transmission = 1.0;
	float center = -dot(eye, sight);
	float impact2 = dot(eye, eye) - center * center;
	// Start at the outermost layer. The far intersection lies in front
	// of the camera until it has overtaken this particular layer.
	for (int i = 0; i < 4; i++) {
		float layer = float(i) / 3.0;
		float radius = shell * (1.108 - 0.287 * layer);
		float det = radius * radius - impact2;
		if (det <= 0.0) {
			continue;
		}
		float half_chord = sqrt(det);
		float distance_to_wall = center + half_chord;
		if (distance_to_wall <= 0.0) {
			continue;
		}
		vec3 normal = (eye + sight * distance_to_wall) / radius;
		vec4 gas = illuminated_fold(normal, offset, layer, time);
		float fade = smoothstep(0.0, 0.021, distance_to_wall) * smoothstep(0.0, 0.085, half_chord);
		float path = fade * (0.62 + 0.18 * layer) * (1.0 + 0.65 * bell(half_chord / 0.13));
		float extinction = exp(-gas.a * path);
		shade = shade * extinction + gas.rgb * path;
		transmission *= extinction;
	}
	return vec4(shade, transmission);
}
