// Thin cooling sheets at the ends of the expanding fingers. Intersect
// them explicitly so their edges stay detailed as they pass the lens.
vec4 ejecta_caps(vec3 origin, vec3 sight, float middle, float impact, vec3 offset, float age) {
	vec3 light = vec3(0.0);
	float transmission = 1.0;
	for (int i = 0; i < 3; i++) {
		float layer = float(i);
		float radius = 0.67 + 0.156 * layer;
		float det = radius * radius - impact * impact;
		if (det <= 0.0) {
			continue;
		}
		float chord = sqrt(det);
		float depth = middle - chord;
		if (depth <= 0.0) {
			continue;
		}
		vec3 point = (origin + sight * depth) / radius;
		vec3 p = point * (4.2 + layer * 1.23) + offset + 7.4 * layer;
		vec3 drift = vec3(0.21 * age, 0.14 * age, -age * 0.25);
		float broad = cloud_field(p + drift);
		float fold = cloud_field(p.zyx * 2.23 + 2.63 * broad + drift.yzx);
		float detail = cloud_field(p.yzx * 7.6 + 3.73 * fold + 1.4 * broad - drift);
		float smoke = cloud_field(p * 29.2 + 3.4 * detail - 2.1 * fold);
		float heat = 0.57 * broad + 0.31 * fold + 0.12 * detail + 0.069 * (smoke - 0.5);
		float cover = smoothstep(0.39, 0.68, heat + 0.073 * (fold - 0.5));
		float edge = bell((heat - 0.541) * 46.0) + 0.36 * bell((heat - 0.494) * 76.0);
		float strands = bell((fold + 0.29 * detail - 0.699) * 36.0) + 0.49 * bell((smoke - 0.56) * 23.0);
		float wall = smoothstep(0.09, 0.44, chord) * smoothstep(0.0, 0.081, depth);
		wall *= 0.32 + 0.68 * smoothstep(0.42, 0.61, broad + 0.3 * (detail - 0.5));
		float extinction = exp(-wall * (2.1 * cover + 0.34 * edge));
		vec3 coal = vec3(0.23, 0.015, 0.005);
		vec3 fire = mix(vec3(1.0, 0.152, 0.026), vec3(1.0, 0.68, 0.17), smoothstep(0.36, 0.68, detail));
		vec3 source = mix(coal, fire, smoothstep(0.33, 0.69, fold)) * cover * (0.12 + smoke + 0.65 * strands);
		source += fire * edge * (0.07 + 0.54 * strands + 0.62 * smoke * smoke);
		light = light * extinction + source * wall;
		transmission *= extinction;
	}
	return vec4(light, transmission);
}

// A ray through the expanding ejecta, in units of the current blast
// radius. Distort the shock radially so dense fingers keep their
// directions as they expand. Integrate front to back to hide the far
// bank once the incandescent near wall comes between it and the lens.
vec4 blast_volume(vec3 origin, vec3 sight, vec3 offset, float jitter, float age) {
	const int SAMPLES = 80;
	float middle = -dot(origin, sight);
	vec3 tangent = origin + sight * middle;
	float impact = length(tangent);
	float chord2 = 1.64 * 1.64 - impact * impact;
	if (chord2 <= 0.0) {
		return vec4(0.0, 0.0, 0.0, 1.0);
	}
	float chord = sqrt(chord2);
	float start = max(0.0, middle - chord);
	float end = middle + chord;
	if (end <= start) {
		return vec4(0.0, 0.0, 0.0, 1.0);
	}
	float ds = (end - start) / float(SAMPLES);
	float cooling = smoothstep(0.17, 2.35, age);
	float transmission = 1.0;
	vec3 light = vec3(0.0);
	for (int i = 0; i < SAMPLES; i++) {
		float depth = start + (float(i) + 0.5 + 0.035 * jitter) * ds;
		vec3 p = origin + sight * depth;
		float r = length(p);
		vec3 direction = p / max(r, 0.001);
		vec3 flow = mix(p, direction, 0.79);
		vec3 q = flow * 2.76 + offset;
		float broad = cloud_sample(q + vec3(0.13, -0.14, 0.09) * age) - 0.5;
		float curl = cloud_sample(q.zxy * 2.45 + broad * 1.65 + 0.46 * p) - 0.5;
		float fold = cloud_sample(q.yzx * 6.76 + 2.3 * curl + broad * 1.28 - age * 0.21) - 0.5;
		float fine = cloud_sample(q * 21.8 + 2.31 * fold + curl + 0.56 * p) - 0.5;
		float billow = broad + 0.71 * curl + 0.36 * fold + 0.17 * fine;
		float axis = dot(direction, normalize(vec3(0.88, 0.41, 0.23)));
		float pole = pow(abs(axis), 6.0);
		float speed = 0.76 + 0.57 * billow + 0.39 * pole;
		float front = r - speed;
		float ridge = bell((fold + 0.45 * fine - 0.10) * 12.1);
		float knot = smoothstep(-0.06, 0.53, billow + 0.44 * fine);
		float skin = bell(front / 0.066) * (0.03 + 1.26 * knot);
		float layers = bell((front + 0.152) / 0.201);
		float strands = smoothstep(0.14, 0.49, curl + fold * 0.52 + fine * 0.27);
		float flame = layers * (0.021 + 2.12 * knot * knot) * (0.07 + 1.87 * ridge);
		float rays = bell((r - 0.51) / 0.43) * strands * (0.08 + 0.94 * knot);
		float density = skin * 1.4 + flame * 4.13 + 0.81 * layers + 0.67 * rays;
		vec3 red = vec3(1.05, 0.047, 0.004);
		vec3 gold = mix(vec3(1.2, 0.72, 0.28), vec3(1.36, 0.37, 0.032), cooling);
		vec3 heat = mix(red, gold, smoothstep(-0.06, 0.61, fold + ridge * 0.39 + knot * 0.31));
		vec3 shock_tint = mix(vec3(0.22, 0.46, 1.0), vec3(1.0, 0.38, 0.083), smoothstep(1.16, 2.51, age));
		vec3 source = heat * (flame * 6.67 + rays * 2.93) + shock_tint * skin * (0.83 + 5.1 * ridge);
		float extinction = exp(-density * ds);
		light += source * transmission * ds * sqrt(extinction);
		transmission *= extinction;
	}
	// A much thinner precursor traces the apparent limb between steps.
	// The compressed, cool skin lies just outside the hot turbulent front.
	vec3 n = tangent / max(impact, 0.001);
	float seam = cloud_field(n * 5.2 + offset + age * 0.16) - 0.5;
	float fray = cloud_field(n * 27.7 + offset - age * 0.27) - 0.5;
	float d = impact - 1.049 - 0.39 * seam - 0.14 * fray - 0.112 * (n.x * n.x - n.y * n.y);
	float bow = shock(d, 0.013) + 0.46 * shock(d + 0.13 + 0.23 * seam, 0.007);
	float side = smoothstep(0.05, 0.41, middle);
	light += vec3(0.18, 0.49, 1.0) * side * (bow + 0.31 * bell(d / 0.125)) * smoothstep(-0.16, 0.37, fray + seam);
	// Resolve the knots only when the shock looms large enough to see them.
	float detail = 1.0 - smoothstep(1.16, 2.55, length(origin));
	if (detail > 0.0) {
		vec4 caps = ejecta_caps(origin, sight, middle, impact, offset, age);
		float clear = mix(1.0, caps.a, detail);
		light = light * clear + caps.rgb * detail;
		transmission *= clear;
	}
	return vec4(light, transmission);
}

// The first light also catches a tilted belt of circumstellar dust. In
// perspective the far rim slips behind the blast and the near rim races
// across its face. Local gaps break the moving echo into separate arcs.
vec3 light_echo(vec3 eye, vec3 ray, vec3 offset) {
	vec3 normal = normalize(vec3(-0.115, 0.99, -0.215));
	float denom = dot(ray, normal);
	if (abs(denom) < 0.001) {
		return vec3(0.0);
	}
	float depth = -dot(eye, normal) / denom;
	vec3 q = (eye + ray * depth) / stellar_radii.y;
	float r = length(q);
	if (depth <= 0.0 || r > 3.7 || r < 0.62) {
		return vec3(0.0);
	}
	vec3 radial = q / r;
	float drift = cloud_field(radial * 9.6 + offset);
	float n = cloud_field(q * 7.7 + drift * 2.31 + offset.yzx);
	float f = cloud_field(q.zxy * 26.9 + n * 2.4);
	float radius = 1.76 + 0.46 * exp(-blast_age * 1.08);
	float d = r / radius - 1.0 + 0.10 * (drift - 0.5) + 0.053 * (n - 0.5);
	float rim = shock(d, 0.012) + 0.46 * shock(d + 0.096 + 0.087 * (n - 0.5), 0.006);
	float gas = bell(d / 0.093) * (0.16 + bell((n - 0.55) * 23.0));
	float fragments = smoothstep(0.34, 0.65, 0.63 * n + 0.35 * drift + 0.26 * (f - 0.5));
	float reveal = smoothstep(-0.72, 0.18, dot(radial, normalize(eye)));
	float light = (rim + 0.54 * gas) * (0.12 + 1.46 * fragments) * (0.24 + 0.89 * f);
	vec3 tint = mix(vec3(0.105, 0.43, 1.0), vec3(0.63, 0.89, 1.0), fragments);
	return light * tint * (0.24 + 0.76 * reveal) * smoothstep(0.04, 0.18, abs(denom));
}

// The hot front sweeps through the eye. Resolve a much smaller scale
// around the observer than in the distant sphere, following the same
// signed radial displacement on either side of the crossing.
vec4 shock_passage(vec3 eye, vec3 ray, vec3 offset) {
	float distance_to_front = front_distance();
	float proximity = bell(distance_to_front / 0.075);
	float peak = engulfment();
	vec3 color = vec3(0.0);
	float transmission = 1.0;
	for (int i = 0; i < 4; i++) {
		float layer = float(i);
		float distance_to_fold = distance_to_front - 0.093 + 0.094 * layer;
		float weight = smoothstep(-0.12, 0.13, distance_to_fold) * bell(distance_to_fold / 0.157);
		if (weight < 0.0001) {
			continue;
		}
		float depth = max(0.0, distance_to_fold) / max(0.45, -ray.z);
		vec3 sample_pos = (eye / stellar_radii.y - vec3(0.0, 0.0, 1.0)) + ray * (depth + 0.044);
		vec3 q = sample_pos * (18.0 + layer * 8.0) + offset + 11.6 * layer;
		float noise_a = cloud_field(q);
		float b = cloud_field(q.zxy * 2.23 + 3.49 * noise_a);
		float c = cloud_field(q * 8.73 + 4.94 * b);
		float billow = 0.48 * noise_a + 0.36 * b + 0.16 * c;
		float lines = bell((billow - 0.56) * 31.0) + 0.47 * bell((b - 0.59) * 47.0);
		float opacity = weight * smoothstep(0.26, 0.72, billow) * 0.88;
		float crust = smoothstep(0.43, 0.63, noise_a + 0.31 * (c - 0.5));
		vec3 heat = mix(vec3(0.52, 0.019, 0.004), vec3(1.18, 0.59, 0.091), smoothstep(0.42, 0.68, b));
		color += heat * (0.12 + lines + 0.89 * c) * (0.24 + crust) * transmission * weight;
		transmission *= 1.0 - opacity;
	}
	color = color * (0.29 + 1.49 * proximity) + vec3(1.91, 1.08, 0.47) * peak;
	return vec4(color, transmission * (1.0 - peak));
}

vec4 supernova(vec3 eye, vec3 ray, vec3 offset, vec4 background, vec4 blast, float explosion) {
	float age = blast_age;
	float exposure = pulse_window(age, vec4(-3.4, -0.21, 3.8, 7.4));
	background.rgb *= 1.0 - 0.91 * exposure;
	if (explosion > 0.0) {
		float through = mix(1.0, blast.a, explosion);
		background *= through;
		background.rgb += blast.rgb * explosion;
		float echo = pulse_window(age, vec4(0.03, 0.43, 1.58, 2.55));
		if (echo > 0.0) {
			background.rgb += light_echo(eye, ray, offset) * echo;
		}
	}
	float arrival = pulse_window(age, vec4(1.9, 3.07, 4.54, 6.7));
	if (arrival > 0.0) {
		vec4 wall = shock_passage(eye, ray, offset);
		background *= mix(1.0, wall.a, arrival);
		background.rgb += wall.rgb * arrival;
	}
	return background;
}
