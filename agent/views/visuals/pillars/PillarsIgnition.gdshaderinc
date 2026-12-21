// The last percent of the radius. Two opposing flows close over the
// optical axis just as the eye reaches the origin. The two curved faces
// have different turbulence and rotate relative to one another.
vec3 pinch_axes(vec3 p, float angle) {
	p.xy = spin(angle) * p.xy;
	p.xz = spin(0.127) * p.xz;
	return p;
}

vec3 fusion_rim(vec2 coord, float gap, float side, vec3 offset, float instant, out float mass) {
	vec2 v = coord * vec2(side, 1.0);
	vec2 d = v;
	d.y += side * (0.39 * instant + 0.085 * sin(4.8 * v.x + 2.76 * instant));
	d.x += instant * 0.47 + 0.16 * sin(d.y * 3.3 + instant);
	vec2 storm = coord * vec2(side, 1.0) * 6.63 + vec2(0.92, 1.47 * side) * instant;
	d += vec2(fbm(vec3(storm, 10.3) + offset), fbm(vec3(storm, -8.7) + offset)) * 0.126;
	vec3 p = vec3(d * vec2(2.4, 1.64), 7.5 * side + instant * 0.27) + offset;
	vec2 heat = vec2(fbm(p), fbm(p + 14.15));
	vec2 curl = d + 0.31 * heat;
	vec3 lane = vec3(curl * vec2(3.16, 1.47), p.z);
	float a = fbm(lane + 0.69 * heat.x);
	float b = fbm(lane * 3.28 + a * 1.1);
	float c = fbm(p * 14.0 + a + b * 1.7);
	float e = fbm(p * 48.1 + 1.37 * c + b * 1.69);
	float warp = 0.079 * sin(4.1 * v.y + 2.17 * side * instant);
	float edge = v.x - gap - 0.186 * v.y * v.y + warp + 0.19 * heat.y;
	edge += 0.19 * a + 0.11 * b + 0.061 * c + 0.019 * e;
	float cloud = smoothstep(-0.064, 0.17, edge);
	float cord = exp(-abs(edge + 0.013) * 113.0);
	float inner = exp(-abs(edge - 0.071 + c * 0.077) * 44.0);
	float jet = exp(-abs(edge) * 7.68);
	float rim = exp(-abs(edge + 0.24 + 0.19 * b + 0.04 * c) * 63.0);
	float salt = exp(-abs(b + 0.57 * c + 0.31 * e - 0.11) * 16.5);
	float knot = max(0.0, 0.51 + 0.58 * heat.x + 1.14 * b + 0.85 * c + e * 0.74);
	float flame = jet * (0.34 + knot) * (0.63 + salt + knot * 0.54);
	float arc = cord + 0.56 * inner + 0.47 * rim + 0.86 * salt * jet;
	float light = 0.46 + knot * 0.89;
	vec3 tint = side < 0.0 ? vec3(1.57, 0.113, 0.003) : vec3(0.008, 0.41, 1.83);
	vec3 hot = side < 0.0 ? vec3(2.92, 1.74, 0.44) : vec3(0.43, 1.96, 3.37);
	vec3 body = tint * (0.017 + knot * knot * 0.137 + 0.29 * salt);
	vec3 flash = tint * flame + hot * (arc * light + flame * knot * knot);
	flash += vec3(2.8, 2.3, 1.89) * knot * (cord + jet * arc);
	mass = clamp(0.93 * cloud + 0.64 * jet + 0.55 * rim, 0.0, 1.0);
	return body * cloud + flash;
}

// Coronal strands run along different meridians of the pinch. The
// central node and the hot tips move together as the two fronts close.
vec3 reconnect(vec3 origin, vec3 direction, vec3 offset, float gap) {
	float envelope = smoothstep(-2.91, -2.15, core_time) * (1.0 - smoothstep(-0.68, -0.19, core_time));
	if (envelope <= 0.0) { return vec3(0.0); }
	vec3 glow = vec3(0.0);
	for (int i = 0; i < 5; i++) {
		float id = float(i) - 2.0;
		float angle = 1.77 * id + 0.84 * core_time;
		vec3 normal = normalize(vec3(0.24 * sin(angle), 0.41 * cos(angle), 1.0));
		float along = -dot(origin, normal) / max(0.18, dot(direction, normal));
		if (along <= 0.0) { continue; }
		vec2 p = (origin + direction * along).xy / (0.13 + gap);
		if (abs(p.x) > 1.51) { continue; }
		float phase_offset = core_time * 1.72 + id * 3.54;
		float x = abs(p.x);
		float arc = x * (1.0 - x);
		float span = 0.39 * id + 0.31 * sin(phase_offset);
		float y = p.y - p.x * span - arc * (0.95 * cos(phase_offset - p.x) + id * 0.37);
		if (abs(y) > 0.49) { continue; }
		vec3 q = vec3(p.x * 6.21, p.y * 1.88, id * 10.19 + 1.54 * core_time) + offset;
		float rope = fbm(q);
		float branch = fbm(q * 2.91 + rope * 1.33);
		float grit = fbm(q * 6.26 + 0.86 * branch);
		float distance = y + min(x, 0.21) * (0.68 * rope + 0.21 * branch + 0.071 * grit);
		float charge = 0.46 + 0.43 * cos(id * 5.92 - 4.79 * core_time);
		float energy = charge * (0.47 + 0.41 * branch + 0.27 * grit);
		energy *= 1.0 - smoothstep(0.64, 1.44, x);
		float fibre = exp(-abs(distance) * 197.0) + 0.61 * exp(-abs(distance + 0.103 * branch) * 248.0);
		float haze = exp(-abs(distance) * 28.4) + 0.16 * exp(-abs(y) * 8.3);
		vec3 tint = mix(vec3(1.94, 0.49, 0.035), vec3(0.081, 0.73, 2.25), smoothstep(-0.23, 0.23, p.x));
		glow += max(0.0, energy) * (tint * (haze + 1.8 * fibre) + vec3(1.31, 1.21, 1.34) * fibre);
	}
	return glow * envelope;
}

vec4 ignition_wave(vec3 eye, vec3 ray, vec3 offset) {
	vec4 sum = vec4(0.0, 0.0, 0.0, 1.0);
	float gate = smoothstep(-3.26, -2.38, core_time) * (1.0 - smoothstep(-0.048, 0.276, core_time));
	if (gate <= 0.0) { return sum; }
	float tilt = 0.24 + 0.41 * sin(core_time * 1.23);
	vec3 origin = pinch_axes(eye * 100.0, tilt);
	vec3 direction = pinch_axes(ray, tilt);
	float gap = 0.98 * pow(clamp(-core_time / 2.5, 0.0, 1.0), 1.09) + 0.008;
	float convergence = exp(-12.67 * gap);
	float start = max(origin.z, -2.06);
	const int N = 66;
	float delta = (2.06 - start) / float(N);
	bool front_pending = origin.z < 0.0;
	float dz = 1.0 / max(0.05, direction.z);
	vec3 near_axis = origin - direction * dot(origin, direction);
	for (int i = 0; i < N; i++) {
		float z = start + (float(i) + 0.5) * delta;
		vec3 p = origin + direction * ((z - origin.z) * dz);
		float side = sign(p.x);
		float radius = length(p.yz);
		float d = abs(p.x) - 0.21 * radius * radius - gap;
		vec3 q = p * vec3(2.41, 1.37, 1.62) + offset;
		q.x += 0.69 * side * core_time + 0.35 * sin(3.74 * p.y * side - core_time);
		q.y += core_time * (side * 0.73 + 0.3) - p.x * 0.59;
		vec3 flow = vec3(lattice_noise(q), lattice_noise(q + 9.34), lattice_noise(q - 3.71));
		float cloud = lattice_noise(q * 2.37 + flow) + 0.49 * lattice_noise(q * 5.2 + 1.3 * flow);
		float dust = lattice_noise(q * 9.7 + cloud * 2.36 + flow);
		float front = d + 0.28 * flow.y + 0.19 * cloud + 0.059 * dust;
		float wall = smoothstep(-0.12, 0.27, front);
		float fire = exp(-abs(front) * 8.6);
		float light = max(0.0, 0.46 + flow.z + 1.32 * cloud + dust);
		float weight = delta * dz * (1.0 - smoothstep(0.74, 2.06, abs(z)));
		float cover = exp(-weight * (1.63 * wall + 0.42 * fire));
		vec3 warm = vec3(0.973, 0.087, 0.008);
		vec3 cold = vec3(0.003, 0.13, 1.0);
		vec3 glow = mix(warm, cold, smoothstep(-0.17, 0.17, p.x));
		float shell = exp(-abs(front + 0.34 + 0.043 * cloud) * 32.0);
		vec3 gas = glow * ((0.043 * wall + fire + 0.23 * shell) * light * light + fire * 0.11);
		sum.rgb += sum.a * gas * weight;
		if (front_pending && z >= 0.0) {
			front_pending = false;
			vec2 uv = origin.xy - direction.xy * (origin.z * dz);
			float a;
			float b;
			vec3 fusion = fusion_rim(uv, gap, -1.0, offset, core_time, a);
			fusion += fusion_rim(uv, gap, 1.0, offset, core_time, b);
			float visibility = smoothstep(0.0, 0.37, -origin.z);
			visibility *= 0.67 + 0.33 * smoothstep(0.14, 0.74, -core_time);
			sum.rgb += sum.a * fusion * visibility;
			cover *= 1.0 - max(a, b) * visibility;
		}
		sum.a *= cover;
	}
	float r = length(near_axis);
	float filament = exp(-r * 23.81) + 0.64 * exp(-r * 67.0);
	float point = (0.039 + convergence * 0.57) / (0.009 + r * r * 34.15);
	sum.rgb += reconnect(origin, direction, offset, gap);
	sum.rgb += vec3(0.92, 1.35, 1.59) * (filament + 0.21 * point);
	return vec4(sum.rgb * gate, mix(1.0, 0.29 * sum.a, gate));
}

// A spherical pressure wave expands out of the origin. The camera travels
// inside it, through the torn, cooler pole, then overtakes it. Sample its
// far side so the opening really grows with the distance to the wave.
vec3 breakout(vec3 eye, vec3 ray, vec3 offset, vec3 background) {
	float t = core_time;
	float radius = 0.009 + t * (0.05 + 0.009 * t);
	if (t <= 0.0 || t > 1.92 || length(eye) > radius) { return background; }
	float closest = -dot(eye, ray);
	vec3 limb = eye + ray * closest;
	float hit = closest + sqrt(max(0.0, radius * radius - dot(limb, limb)));
	vec3 n = (eye + ray * hit) / radius;
	float gate = smoothstep(0.04, 0.29, t) * smoothstep(0.0, 0.41, hit / radius);
	vec2 v = spin(-0.67 * t) * (n.xy - vec2(0.043, -0.057));
	vec3 q = vec3(v * vec2(4.13, 4.61), t * 0.72) + offset;
	vec3 wave = vec3(fbm(q), fbm(q + 11.17), fbm(q - 4.73));
	vec3 fold = q + wave * 0.91;
	float ridge = fbm(fold * 2.17 + t * 0.69);
	float detail = fbm(q * 8.74 + ridge * 1.54 + wave);
	float fleck = fbm(q * 28.91 + detail * 2.19 + 1.07 * ridge);
	float r = length(v * vec2(0.91, 1.23));
	float blast = r - 0.063 - 0.38 * smoothstep(0.06, 1.5, t);
	float d = blast + 0.23 * wave.y + 0.114 * ridge + 0.061 * detail + 0.014 * fleck;
	float density = smoothstep(-0.089, 0.079, d);
	float rim = exp(-abs(d) * 22.91);
	float froth = exp(-abs(d - 0.11 + 0.067 * detail) * 53.13);
	float tendril = exp(-abs(ridge + 0.43 * detail + 0.23 * fleck - 0.09) * 11.5);
	float heat = max(0.0, 0.48 + 0.76 * ridge + 0.77 * detail + 0.47 * fleck + 0.39 * wave.x);
	float hot = smoothstep(-0.18, 0.67, dot(v, vec2(0.32, 0.82)) + 0.32 * wave.z);
	vec3 tint = mix(vec3(0.014, 0.171, 1.0), vec3(1.01, 0.062, 0.022), hot);
	vec3 edge = mix(vec3(0.083, 1.27, 2.08), vec3(2.28, 1.13, 0.18), hot);
	vec3 flame = edge * (rim + 0.51 * froth + 0.22 * tendril) * (0.29 + heat);
	flame += tint * exp(-abs(d) * 5.18) * (0.73 + heat + tendril);
	flame += vec3(1.41, 1.67, 2.13) * (rim + 0.47 * froth) * heat * heat;
	vec3 shed = vec3(0.004, 0.009, 0.04) + tint * (0.083 + 0.39 * heat * heat);
	return mix(background, shed, density * gate * 0.92) + gate * flame;
}
