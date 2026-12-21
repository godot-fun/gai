// A miniature stellar system, in the same local space as the canyon walls.
// Distances returned here are along unit rays. Positive intersections only.
float sphere_distance(vec3 origin, vec3 ray, float radius) {
	float along = -dot(origin, ray);
	vec3 closest = origin + ray * along;
	float square = radius * radius - dot(closest, closest);
	if (square < 0.0) { return 100.0; }
	float near_hit = along - sqrt(square);
	return near_hit > 0.0 ? near_hit : 100.0;
}

mat2 spin(float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return mat2(vec2(c, s), vec2(-s, c));
}

// Advect fine, bright convective cells with the much slower dark filaments.
// All textures are evaluated on the sphere, including at grazing incidence.
vec3 photosphere(vec3 n, vec3 ray, vec3 seed_offset, float age, float footprint) {
	float facing = max(0.0, -dot(n, ray));
	n.xz = spin(0.22 * age + 0.15 * n.y * n.y) * n.xz;
	vec3 q = n * 2.52 + seed_offset;
	vec3 flow = vec3(fbm(q), fbm(q + 4.8), fbm(q - 8.1));
	vec3 surface = q + flow * 0.40;
	float magnetic = fbm(surface * 1.5 + 0.048 * age);
	float folds = fbm(surface * 4.1 + 1.2 * magnetic - n.yzx * (0.12 * age));
	float cells = fbm(surface * 20.0 + 1.45 * folds + 0.16 * age);
	float grains = fbm(surface * 67.0 + cells * 2.7);
	// Gradually lose unresolved granulation at the limb and in long shots.
	footprint /= max(0.27, facing);
	cells *= 1.0 - 0.74 * smoothstep(0.005, 0.052, footprint);
	grains *= 1.0 - smoothstep(0.002, 0.02, footprint);
	float heat = 0.54 + 0.91 * magnetic + 0.78 * folds + 0.66 * cells + 0.48 * grains;
	float filaments = exp(-abs(folds + 0.32 * cells + 0.24 * grains - 0.08) * 17.0);
	filaments = mix(filaments, 0.16, smoothstep(0.012, 0.084, footprint));
	float active = smoothstep(0.04, 0.53, magnetic - 0.5 * folds);
	float arcs = filaments * (0.21 + active * 1.3);
	vec3 coal = vec3(0.20, 0.008, 0.001);
	vec3 plasma = mix(coal, vec3(2.62, 0.45, 0.028), smoothstep(-0.19, 0.95, heat));
	plasma += vec3(2.82, 2.16, 1.02) * (arcs + smoothstep(0.72, 1.69, heat));
	float rim = exp(-facing * 6.7);
	return plasma * (0.54 + 0.87 * facing) + vec3(3.3, 2.15, 1.14) * rim * (0.97 + folds);
}

// Sample a curved tube in its own magnetic meridian. The footpoints sit
// below the surface so a bundle appears to break through the limb.
float prominence(vec3 p, vec3 axis, vec3 side, float radius, float flow) {
	vec2 plane = vec2(dot(p, side), dot(p, axis) - 0.91);
	float normal = dot(p, cross(axis, side));
	float bend = length(plane) - radius + flow * 0.027;
	float arc = length(vec2(bend, normal * 0.76));
	return exp(-arc * 54.0) + 0.21 * exp(-arc * 15.0) + 0.49 * exp(-abs(arc - 0.045) * 96.0);
}

vec3 corona(vec3 origin, vec3 ray, float limit, vec3 seed_offset, float age) {
	float t = max(0.0, -dot(origin, ray));
	vec3 near_point = (origin + ray * t) / sun_radius;
	float radius = length(near_point);
	if (radius > 5.5 || t < 0.001) { return vec3(0.0); }
	vec3 direction = near_point / max(radius, 0.00001);
	vec3 q = direction * 5.3 + seed_offset;
	float gust = fbm(q + 0.08 * age);
	float streak = fbm(q * 6.0 + gust * 1.7);
	float outside = abs(radius - 1.0);
	float feather = max(0.02, 0.54 + gust + streak * 0.68);
	float base = max(0.0, radius - 1.0);
	float light = exp(-base * 5.2) * (0.37 + 0.52 * feather) + exp(-base * 1.23) * 0.093;
	light += exp(-outside * 68.0) * (1.1 + streak);
	float spikes = exp(-base * 3.1) * pow(feather, 3.0) * 1.31;
	vec3 glow = vec3(1.0, 0.22, 0.024) * (light + spikes);
	glow += vec3(1.0, 0.70, 0.33) * exp(-outside * 17.0) * 0.76;
	if (radius < 1.8 && t > 0.006) {
		// Integrate the actual 3D loops, clipped by the opaque star in front.
		float flux = 0.0;
		vec3 a = normalize(vec3(-0.92, 0.38, -0.12));
		vec3 b = normalize(vec3(0.71, 0.65, -0.27));
		vec3 c = normalize(vec3(-0.55, -0.79, -0.17));
		vec3 tangent_a = normalize(cross(vec3(0.28, 0.08, 1.0), a));
		vec3 tangent_b = normalize(cross(vec3(0.09, -0.11, 1.0), b));
		vec3 tangent_c = normalize(cross(vec3(-0.19, -0.41, 1.0), c));
		for (int i = 0; i < 36; i++) {
			float s = (float(i) - 17.5) * 0.058;
			float depth = t + s * sun_radius;
			if (depth <= 0.0 || depth > limit) { continue; }
			vec3 pos = near_point + ray * s;
			float flow = lattice_noise(pos * 16.0 + seed_offset + 0.26 * age);
			float filaments = prominence(pos, a, tangent_a, 0.45 + 0.047 * sin(age), flow);
			filaments += prominence(pos, b, tangent_b, 0.32 - 0.05 * cos(1.2 * age), flow);
			filaments += prominence(pos, c, tangent_c, 0.25 + 0.039 * sin(age), flow);
			flux += filaments * (0.8 + flow);
		}
		glow += vec3(1.85, 0.57, 0.12) * flux;
	}
	return glow * smoothstep(0.001, 0.041, t) * (1.0 - smoothstep(4.2, 5.5, radius));
}

const vec3 DISK_AXIS = vec3(0.425, 0.799, 0.425);

// Fine detail lives on the observer-facing optical surface. A single
// perspective intersection keeps the wisps continuous between volume samples.
vec4 streams(vec3 p, vec3 ray, vec3 x, vec3 y, float slope, float stop_at, vec3 offset, float age) {
	vec4 clear = vec4(0.0, 0.0, 0.0, 1.0);
	if (abs(slope) < 0.034) { return clear; }
	float t = (sign(dot(p, DISK_AXIS)) * 0.089 - dot(p, DISK_AXIS)) / slope;
	if (t <= 0.0 || t > stop_at) { return clear; }
	vec3 pos = p + ray * t;
	vec2 plane = vec2(dot(pos, x), dot(pos, y));
	float r = length(plane);
	if (r < 1.12 || r > 5.25) { return clear; }
	vec2 n = plane / r;
	vec3 spoke = n.x * x + n.y * y;
	float stretch = length(spoke - DISK_AXIS * dot(spoke, ray) / slope);
	float footprint = t * FIELD_SCALE * stretch / (lens.w * render_size.y);
	float ribbons = 1.0 - smoothstep(0.004, 0.029, footprint);
	float dust = 1.0 - smoothstep(0.0014, 0.010, footprint);
	float angular = 1.54 * age / pow(r, 1.5);
	vec2 twisted = spin(3.3 * log(r) - angular) * n;
	vec3 q = vec3(twisted * (1.8 + 0.31 * r), r * 3.5) + offset;
	float vortex = fbm(q);
	float wake = fbm(q * vec3(1.12, 1.12, 4.0) + vortex);
	float arm = twisted.x * twisted.y * 2.0;
	vec3 lane = vec3(twisted * 1.87, r * 12.0 + vortex + 0.31 * wake) + offset;
	float current = fbm(lane * vec3(2.8, 2.8, 3.8));
	float fine = fbm(lane * vec3(11.0, 11.0, 8.2) + current);
	float grit = fbm(vec3(twisted * 101.0, r * 107.0) + 2.2 * wake + offset);
	float wave = (0.23 + 0.77 * ribbons) * current + dust * (0.53 * fine + 0.27 * grit);
	wave += 0.36 * (1.0 - ribbons) * wake;
	float rim = exp(-abs(wave + 0.3 * wake - 0.045) * 8.9);
	rim = mix(0.30, rim, ribbons);
	float filaments = smoothstep(0.02, 0.89, wave + vortex * 0.86);
	float band = r + 0.22 * vortex + 0.33 * arm;
	float envelope = smoothstep(1.17, 1.5, r) * (1.0 - smoothstep(2.81, 4.93, band));
	envelope *= smoothstep(0.034, 0.23, abs(slope)) * smoothstep(0.0, 0.55, t);
	float density = smoothstep(-0.59, 0.47, vortex + wake + 0.43 * arm);
	float light = 0.21 + 0.8 * smoothstep(-0.67, 0.79, wake + 0.41 * arm + vortex);
	float fire = (rim * 0.63 + 1.47 * filaments + 0.28 * fine) * light;
	float hot = exp(-0.95 * (r - 1.16));
	vec3 tint = mix(vec3(0.83, 0.093, 0.021), vec3(3.02, 2.21, 0.92), sqrt(hot));
	vec3 glow = tint * max(0.0, fire) * (0.23 + hot * 1.86);
	glow += vec3(1.75, 1.33, 0.65) * pow(max(0.0, wave + 0.17 * grit), 5.0) * density;
	float shadow = smoothstep(-0.58, 0.86, -0.58 * arm + 0.38 * vortex + wake + 0.6 * wave);
	envelope *= smoothstep(0.09, 0.48, abs(dot(p, DISK_AXIS)));
	return vec4(glow * envelope, 1.0 - shadow * envelope * 0.78);
}

// Bound the disk in both radius and height before integration. Resolve
// differential rotation on its surface, and turbulent lanes through its body.
vec4 accretion(vec3 eye, vec3 ray, float stop_at, vec3 seed_offset, float age) {
	vec4 result = vec4(0.0, 0.0, 0.0, 1.0);
	vec3 p = eye / sun_radius;
	float t = -dot(p, ray);
	vec3 closest = p + ray * t;
	float span_sq = 28.1 - dot(closest, closest);
	if (span_sq <= 0.0) { return result; }
	float first = max(0.0, t - sqrt(span_sq));
	float last = min(stop_at / sun_radius, t + sqrt(span_sq));
	float h = dot(p, DISK_AXIS);
	float slope = dot(ray, DISK_AXIS);
	if (abs(slope) > 0.00001) {
		float along = -h / slope;
		float half_length = 0.325 / abs(slope);
		first = max(first, along - half_length);
		last = min(last, along + half_length);
	}
	if (last <= first) { return result; }
	vec3 x = normalize(cross(DISK_AXIS, vec3(0.0, 0.0, 1.0)));
	vec3 y = cross(DISK_AXIS, x);
	vec4 detail = streams(p, ray, x, y, slope, stop_at / sun_radius, seed_offset, age);
	const int SAMPLES = 26;
	float step_len = (last - first) / float(SAMPLES);
	for (int i = 0; i < SAMPLES; i++) {
		float dist = first + (float(i) + 0.5) * step_len;
		vec3 at = p + ray * dist;
		vec2 plane = vec2(dot(at, x), dot(at, y));
		float r = length(plane);
		if (r < 1.12 || r > 5.25) { continue; }
		float turn = log(r) * 3.3 - 1.54 * age / pow(r, 1.5);
		vec2 stream = spin(turn) * (plane / r);
		float arm = stream.x * stream.y * 2.0;
		float height = dot(at, DISK_AXIS);
		vec3 q = vec3(stream * 1.74, r * 1.87) + seed_offset;
		float eddy = lattice_noise(q) + 0.47 * lattice_noise(q * 2.7 + 5.0);
		float layer = (height + 0.043 * eddy + arm * 0.026) / (0.056 + r * 0.021);
		float strands = lattice_noise(q * vec3(1.15, 1.15, 1.96) + eddy + 0.34 * layer);
		float dust = lattice_noise(q * 3.72 + 0.87 * strands);
		float edge = r + eddy * 0.23 + 0.34 * arm;
		float profile = smoothstep(1.13, 1.63, r) * (1.0 - smoothstep(2.14, 4.77, edge));
		float mass = max(0.0, 0.41 + eddy * 0.72 + strands * 0.54 + dust * 0.29 + arm * 0.31);
		float depth = profile * mass * step_len * exp(-layer * layer * 1.37);
		float absorb = exp(-depth * 9.8);
		float hot = exp(-(r - 1.08) * 1.06);
		float skin = exp(-abs(abs(layer) - 0.93) * 3.3);
		vec3 tint = mix(vec3(0.025, 0.004, 0.009), vec3(2.78, 0.71, 0.061), hot);
		tint *= 0.22 + mass * 0.95;
		float rim = exp(-abs(r - 1.52 + strands * 0.09) * 8.3);
		tint += vec3(2.35, 1.63, 0.75) * (rim + hot * smoothstep(0.83, 1.43, mass));
		tint += vec3(0.96, 0.27, 0.061) * skin * (0.13 + hot) * (0.46 + mass);
		result.rgb += result.a * tint * (1.0 - absorb);
		result.a *= absorb;
		if (result.a < 0.018) { break; }
	}
	return vec4(result.rgb * detail.a + detail.rgb, result.a * detail.a);
}

// Ray/sphere transit and the thin illuminated crescent on the observer side.
vec3 satellite(vec3 center, vec3 n, vec3 ray, vec3 seed_offset) {
	vec3 light = normalize(-center);
	float sun = max(0.0, dot(n, light));
	float grazing = max(0.0, -dot(n, ray));
	float ridge = fbm(n * 3.08 + seed_offset);
	float craters = fbm(n * 16.0 + ridge);
	float continents = smoothstep(-0.4, 0.35, ridge + 0.37 * craters);
	vec3 rock = mix(vec3(0.009, 0.006, 0.017), vec3(0.049, 0.039, 0.063), continents);
	rock += vec3(1.45, 0.66, 0.22) * pow(sun, 0.61) * (0.43 + continents * 0.78);
	rock += vec3(1.0, 0.39, 0.095) * exp(-grazing * 9.0) * (0.46 + 2.55 * sun);
	return rock;
}

// A large magnetic arcade rises from two footpoints on the near limb.
// Integrate its twisted flux tubes only inside their shallow bounding slab.
// The flight turns into the photosphere beneath this arch.
vec4 arcade(vec3 origin, vec3 direction, float stop_at, vec3 offset, float age) {
	vec4 result = vec4(0.0, 0.0, 0.0, 1.0);
	vec3 radial = normalize(vec3(-0.975, 0.112, 0.19));
	vec3 tangent = normalize(cross(radial, vec3(0.15, -0.084, 1.0)));
	mat3 local = transpose(mat3(tangent, radial, cross(tangent, radial)));
	vec3 start = local * (origin / sun_radius);
	vec3 ray = local * direction;
	if (abs(ray.z) < 0.002) { return result; }
	float crossing = -start.z / ray.z;
	float half_span = 0.17 / abs(ray.z);
	float first = max(0.0, crossing - half_span);
	float last = min(stop_at / sun_radius, crossing + half_span);
	if (last <= first) { return result; }
	vec3 at = start + ray * max(0.0, crossing);
	if (abs(at.x) > 1.07 || at.y < 0.18 || at.y > 2.05) { return result; }
	float rise = 0.49 + 0.179 * smoothstep(0.31, 2.86, age);
	float step_len = (last - first) / 28.0;
	for (int i = 0; i < 28; i++) {
		vec3 p = start + ray * (first + (float(i) + 0.5) * step_len);
		vec2 axis = vec2(p.x * 1.13 - p.z * 0.36, p.y - 0.795);
		float rho = length(axis);
		float bend = rho - rise;
		if (abs(bend) > 0.29 || p.y < 0.69) { continue; }
		float angle = atan(axis.x, axis.y);
		float wave = angle * 5.2 - age * 3.91;
		float depth = p.z + 0.06 * sin(3.1 * angle + age * 0.42);
		vec3 q = vec3(angle * 3.4 - age, bend * 13.2, depth * 15.0) + offset;
		float warp = lattice_noise(q) + 0.56 * lattice_noise(q * 2.18 + 4.1);
		float strands = lattice_noise(q * vec3(3.5, 7.1, 4.24) + warp * 2.4);
		float grit = lattice_noise(q * vec3(9.1, 14.8, 7.7) + strands * 0.84);
		vec2 d = vec2(bend + 0.032 * warp + 0.014 * sin(wave), depth);
		vec2 twist = vec2(sin(wave), cos(wave)) * 0.027;
		float rope = length(d + twist);
		float thread = length(d - twist);
		float radius = length(d);
		float field = exp(-rope * 98.0) + 0.74 * exp(-thread * 151.0);
		float flame = exp(-abs(radius - 0.061 + 0.034 * warp) * 67.0);
		float stream = max(0.0, 0.62 + 1.17 * warp + 0.91 * strands + 0.49 * grit);
		float veil = exp(-radius * 13.0) * stream;
		float prominence_light = (field * (1.53 + strands) + 0.63 * flame * stream) * stream;
		float inner = exp(-abs(radius - 0.013 + 0.007 * warp) * 235.0);
		float gas = step_len * smoothstep(0.69, 0.91, p.y) * (1.0 - smoothstep(0.12, 0.17, abs(p.z)));
		vec3 plasma = vec3(1.0, 0.068, 0.015) * (veil * 14.0 + flame * 3.2);
		plasma += vec3(1.0, 0.43, 0.062) * prominence_light * 89.0;
		plasma += vec3(1.7, 1.2, 0.62) * inner * stream * 78.0;
		result.rgb += plasma * gas * result.a;
		result.a *= exp(-gas * (flame + veil) * 14.0);
	}
	return result;
}

// The central system is a radiance and transmission sample at the closest
// approach to the core. Near clouds attenuate it, distant walls cannot.
vec4 stellar_system(vec3 eye, vec3 direction, vec3 seed_offset, out float layer_z) {
	vec3 ray = normalize(direction);
	float age = phase * loop_seconds - 14.0;
	vec3 moon = vec3(-0.024 + 0.002 * age, 0.0065 + 0.004 * age, -0.078);
	float hit = sphere_distance(eye, ray, sun_radius);
	float transit = sphere_distance(eye - moon, ray, 0.0094);
	vec4 result = vec4(0.0, 0.0, 0.0, 1.0);
	if (hit < 99.0) {
		float pixel = hit * FIELD_SCALE / (sun_radius * lens.w * render_size.y);
		result = vec4(photosphere(normalize(eye + ray * hit), ray, seed_offset, age, pixel), 0.0);
	}
	vec3 glow = corona(eye, ray, hit, seed_offset, age);
	result.rgb += glow * (hit < 99.0 ? 0.14 : 1.46);
	if (transit < hit) {
		hit = transit;
		result = vec4(satellite(moon, normalize(eye + ray * hit - moon), ray, seed_offset) + glow * 0.033, 0.0);
	}
	// A thin atmosphere catches a white-hot rim as the satellite transits.
	float moon_depth = dot(moon - eye, ray);
	if (moon_depth > 0.0) {
		vec3 limb = eye - moon + ray * moon_depth;
		float edge = length(limb) / 0.0094 - 1.0;
		float lit = clamp(dot(limb, -normalize(moon)) / 0.0094 + 0.24, 0.0, 1.0);
		float line = exp(-abs(edge) * 65.0) + 0.16 * exp(-abs(edge) * 14.0);
		vec3 tint = mix(vec3(0.55, 0.11, 0.022), vec3(2.21, 1.32, 0.55), lit);
		result.rgb += tint * line * smoothstep(0.0, 0.019, moon_depth);
	}
	layer_z = eye.z + min(hit, max(0.0, -dot(eye, ray))) * ray.z;
	vec4 disk = accretion(eye, ray, hit, seed_offset, age);
	result.rgb = result.rgb * disk.a + disk.rgb;
	result.a *= disk.a;
	if (eye.z > -0.66 && eye.z < 0.14) {
		vec4 arc = arcade(eye, ray, hit, seed_offset, age);
		float erupt = smoothstep(-0.66, -0.23, eye.z);
		arc.a = mix(1.0, arc.a, erupt);
		result.rgb = result.rgb * arc.a + arc.rgb * erupt;
		result.a *= arc.a;
	}
	return result;
}
