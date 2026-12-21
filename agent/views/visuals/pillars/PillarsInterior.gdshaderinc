// The cavity is eroded into the middle column. Its near lip is evaluated
// at a fixed world depth, not at a fixed screen radius.
float opening(vec3 eye, vec3 ray, vec3 offset) {
	vec2 p = eye.xy + ray.xy * max(0.0, -0.94 - eye.z) - vec2(-0.036, 0.067);
	vec3 q = vec3(p * 2.15, 0.0) + offset;
	float curl = fbm(q);
	float r = length(vec2(p.x - 0.26 * p.y, p.y * 0.75));
	float rough = r + curl * 0.22 + fbm(q * 4.1 + curl) * 0.074;
	float gap = 1.0 - smoothstep(0.28, 0.82, rough);
	return mix(gap * smoothstep(-16.0, -5.1, eye.z), 1.0, smoothstep(-2.6, -1.42, eye.z));
}

// A winding, uneven passage inside the pillar. Two different wind systems
// have excavated a hot red cleft and a cold, broader chimney on the far side.
vec2 channel(float z) {
	float front = min(z, 0.0);
	vec2 entrance = vec2(-0.39, 0.122) * smoothstep(0.92, 1.93, -front);
	entrance += vec2(0.113, -0.047) * exp(-16.81 * (front + 0.56) * (front + 0.56));
	entrance += vec2(-0.008, 0.108) * exp(-12.25 * (front + 1.15) * (front + 1.15));
	vec2 exit_path = vec2(0.163, -0.104) * exp(-18.49 * (z - 0.53) * (z - 0.53));
	exit_path -= vec2(0.25, 0.07) * smoothstep(0.83, 1.59, z);
	return entrance + exit_path;
}

float span(float z) {
	return 0.144 + 0.21 * abs(z) + 0.082 * exp(-z * z * 21.0)
		+ 0.044 * sin(z * 7.5) - 0.089 * exp(-45.0 * (z - 0.34) * (z - 0.34));
}

float vault(vec3 pos) {
	vec2 d = (pos.xy - channel(pos.z)) / span(pos.z);
	d.x -= 0.22 * d.y + 0.18 * sin(4.1 * d.y + pos.z * 9.5);
	d.y += 0.27 * sin(3.15 * d.x + 7.2 * pos.z);
	float gully = length(d * vec2(1.10, 0.76));
	float shelves = max(abs(d.x) * 1.08, abs(d.y) * 0.86);
	return mix(gully, shelves, 0.52) - 1.0;
}

vec3 polar_wind(vec3 p, vec3 offset) {
	float h = dot(p, DISK_AXIS);
	float altitude = abs(h);
	float width = 0.0051 + 0.165 * altitude;
	vec3 radial = p - h * DISK_AXIS;
	float ring = length(radial) / width;
	if (ring > 2.3 || altitude < sun_radius) { return vec3(0.0); }
	float t = phase * TAU;
	vec3 q = p * 46.0 + offset - DISK_AXIS * sign(h) * t;
	float gas = fbm(q);
	float bands = sin(91.0 * altitude - t * 12.0 + gas * 2.2);
	float spine = exp(-ring * ring * 9.0) * (0.76 + 0.28 * bands);
	float cone = exp(-abs(ring - 1.0 + gas * 0.35) * 7.0) * (0.37 + 0.3 * gas);
	float fan = exp(-2.2 * ring) * (0.79 + gas);
	float strength = smoothstep(sun_radius, 0.065, altitude) * exp(-altitude * 3.51);
	float train = 1.0 - abs(sin(altitude * 47.0 - 5.0 * t + 0.97 * gas));
	float shock = exp(-abs(altitude + 0.028 * ring * ring - 0.196 + gas * 0.014) * 145.0);
	float beam = exp(-ring * ring * 38.0) * (0.55 + 0.56 * train);
	float knot = pow(train, 4.0) * (0.74 + gas) * exp(-ring * 1.87);
	vec3 jet = vec3(0.15, 0.66, 1.0) * (spine * 1.51 + cone + 1.65 * knot);
	jet += vec3(0.074, 0.25, 1.0) * fan + vec3(0.52, 0.92, 1.0) * beam * 2.31;
	jet += vec3(0.29, 0.78, 1.0) * shock * exp(-ring * 1.26) * (1.52 + gas);
	return jet * strength;
}

// Thin wind fronts catch starlight on the edges of the much thicker gas.
// Each has its own depth, tilt and silhouette. Marching through a front
// changes its parallax relative to the layers on both sides of it.
vec4 escarpment(vec3 p, float approach, vec3 offset, vec2 orbit, int layer) {
	float scale = span(p.z);
	vec2 d = (p.xy - channel(p.z)) / scale;
	float id = float(layer);
	float cut = smoothstep(0.019, 0.41, approach / scale);
	vec4 empty = vec4(0.0, 0.0, 0.0, 1.0);
	if (cut <= 0.0 || dot(d, d) > 11.0) { return empty; }
	float end = smoothstep(0.0, 0.6, p.z);
	float reach = 0.86 + 0.23 * sin(1.17 * id);
	float angle = 0.36 * sin(id * 2.12);
	float face = mod(id, 2.0) == 0.0 ? 1.0 : -1.0;
	if (layer == 2) { reach = 0.51; angle = -0.21; face = 1.0; }
	if (layer == 4) { reach = 0.56; angle = 0.26; face = -1.0; }
	if (layer == 6) { reach = 1.23; angle = -0.46; }
	if (layer == 7) { reach = 1.19; angle = 0.21; }
	if (layer == 8) { reach = 1.19; angle = 0.34; }
	d = spin(angle) * d * vec2(face, 1.0);
	float bank = -reach - d.x + 0.21 * sin(d.y * 4.5 + id) + 0.094 * cos(d.y * 9.3 - id);
	float lower = -d.y - reach * 1.38 - d.x * 0.54 + 0.17 * sin(6.2 * d.x + id);
	float lip = max(bank, lower);
	vec2 spire = d - vec2(-reach + 0.20, -0.14 + 0.44 * cos(id * 3.1));
	spire.x -= 0.56 * min(0.0, spire.y);
	float tip = 0.187 - length(vec2(spire.x, max(0.0, spire.y) * 0.76)) - min(0.0, spire.y) * 0.087;
	vec2 horn = d - vec2(0.19 - 0.54 * reach, -reach + 0.19);
	horn.x += 0.28 * min(0.0, horn.y);
	float tooth = 0.084 - length(vec2(horn.x, max(0.0, horn.y) * 0.55)) - min(0.0, horn.y) * 0.13;
	lip = max(lip, max(tip, tooth));
	if (lip < -0.57) { return empty; }
	vec3 q = vec3(d * vec2(2.44, 1.71), id * 8.7) + offset;
	vec2 curl = vec2(fbm(q), fbm(q + 8.7));
	vec3 advected = q + vec3(curl * 0.57, 0.08 * orbit.x);
	float ledge = fbm(advected * 2.54);
	float folds = fbm(advected * 7.6 + ledge * 1.64);
	float threads = fbm(advected * 17.3 + folds * 2.08 + 0.64 * ledge);
	float edge = lip + 0.25 * curl.y + 0.229 * ledge + 0.093 * folds + 0.045 * threads;
	float wall = smoothstep(-0.066, 0.118, edge);
	float wisps = exp(-abs(edge + 0.04) * 12.0);
	float front = exp(-abs(edge + 0.009) * 53.0);
	float rim = exp(-abs(edge + 0.048 + 0.036 * folds) * 127.0);
	float cord = exp(-abs(folds + 0.55 * threads - 0.15) * 10.0);
	float ash = smoothstep(-0.53, 0.69, ledge + folds * 0.79 + threads * 0.49);
	float side = smoothstep(-0.55, 0.32, -d.x - 0.47 * d.y + 0.55 * ledge);
	float frost = smoothstep(-0.59, 0.59, 0.68 * sin(1.91 * id) + curl.x - 0.27 * d.y + 0.64 * end);
	vec3 shade = mix(vec3(0.027, 0.005, 0.015), vec3(0.004, 0.011, 0.041), frost);
	vec3 red = mix(vec3(0.59, 0.027, 0.004), vec3(1.52, 0.66, 0.188), ash);
	vec3 blue = mix(vec3(0.045, 0.087, 0.353), vec3(0.18, 0.84, 1.27), ash);
	vec3 light = mix(red, blue, frost);
	float cap = exp(-abs(edge) * 3.44);
	vec3 dust = shade * (0.43 + 0.79 * ash) + light * (0.011 + 0.12 * cap * ash * ash + 0.048 * cord * cap);
	float flux = side * (0.43 + 0.77 * ash + 0.56 * cord) * (0.64 + 0.36 * ledge);
	float pulse = 0.67 + 1.17 * echo(length(p) + 0.023 * folds);
	pulse += 0.47 * activity * cord + 0.57 * flare * front;
	vec3 emission = light * (0.72 * front + 0.29 * wisps + 0.174 * rim) * flux * pulse;
	emission += vec3(1.0, 0.67, 0.42) * front * flux * ash * 0.58;
	cut *= 1.0 - smoothstep(4.7, 10.5, dot(d, d));
	float opaque = min(1.0, 0.97 * wall + 0.32 * wisps);
	return vec4(cut * (dust * opaque + emission), 1.0 - opaque * cut);
}

// Sample on stationary, logarithmically spaced depth planes. The innermost
// layers are fourteen times closer together than the outermost ones. Clip
// the first and last intervals to the eye and the nearest opaque surface.
vec4 canyon(vec3 eye, vec3 ray, vec3 offset, vec2 orbit, float layer_z, vec4 star, float spot_light) {
	float transmittance = 1.0;
	vec3 color = vec3(0.0);
	vec3 wind = offset + vec3(orbit * 0.077, orbit.y * 0.038);
	float ray_length = length(ray);
	float first = max(eye.z, -2.56);
	float last = 1.81;
	bool deposited = false;
	float z = -2.56;
	float u = 0.0351129;
	for (int i = 0; i < 144; i++) {
		u *= 1.0461;
		float next = 0.09 * (u - 1.0 / u);
		if (z > last || transmittance < 0.009) { break; }
		if (!deposited && next >= layer_z) {
			color += transmittance * star.rgb;
			transmittance *= star.a;
			deposited = true;
		}
		float lower = max(z, first);
		float upper = min(next, last);
		z = next;
		if (upper <= lower) { continue; }
		float depth = 0.5 * (lower + upper);
		float step_length = (upper - lower) * ray_length;
		vec3 p = eye + ray * (depth - eye.z);
		float distance_to_core = length(p);
		if (distance_to_core < 0.63) {
			color += transmittance * polar_wind(p, wind) * step_length * 23.0;
		}
		// Wind fronts are locked to individual integration planes.
		bool inlet = i >= 8 && i <= 56 && (i - 8) % 8 == 0;
		bool outlet = i >= 100 && i <= 140 && (i - 100) % 8 == 0;
		if (inlet || outlet) {
			int layer = inlet ? (i - 8) / 8 : 7 + (i - 100) / 8;
			vec4 face = escarpment(p, depth - eye.z, wind, orbit, layer);
			color += transmittance * face.rgb;
			transmittance *= face.a;
		}
		float scale = span(p.z);
		float shape = vault(p);
		vec3 q = p * vec3(3.2, 2.25, 3.3) + wind;
		vec3 fold = vec3(lattice_noise(q), lattice_noise(q + 9.3), lattice_noise(q - 6.2));
		vec3 lane = q + fold * 0.64;
		float broad = fbm(lane * 1.93);
		float broken = shape + 0.94 * broad + 0.62 * fold.x;
		float end_fade = smoothstep(-2.53, -1.61, p.z) * (1.0 - smoothstep(0.91, 1.78, p.z));
		float core_light = 1.0 / (0.24 + distance_to_core * distance_to_core * 6.9);
		float fog = max(0.0, 0.36 + broad * 0.67 + fold.z);
		color += vec3(0.059, 0.012, 0.013) * fog * core_light * end_fade * step_length * transmittance;
		if (broken < -0.59 || distance_to_core < 0.108) { continue; }
		float lace = fbm(lane * 7.6 + 1.3 * broad);
		float fibers = fbm(lane * 24.9 + 1.5 * lace + 0.7 * broad);
		float edge = broken + lace * 0.32 + fibers * 0.127 - spot_light * 0.33;
		float haze = smoothstep(-0.28, 0.19, edge);
		float density = smoothstep(-0.116, 0.31, edge);
		float inner_fade = smoothstep(0.11, 0.181, distance_to_core);
		float path = step_length * end_fade * inner_fade / scale;
		float absorb = exp(-(density * 7.2 + haze * 0.54) * path);
		vec3 sun = -p / distance_to_core;
		vec3 probe = p + sun * (scale * 0.34);
		float cover = vault(probe) + 0.84 * lattice_noise(probe * 6.5 + wind) + 0.4 * broad;
		float facing = smoothstep(-0.26, 0.61, edge - cover);
		float lit = exp(-smoothstep(-0.43, 0.52, cover) * 4.2);
		float frost = smoothstep(-0.65, 0.54, fold.y + 0.72 * broad - 0.68 * p.x + 1.04 * p.z);
		float ridge = exp(-abs(lace + 0.43 * fibers + 0.37 * broad - 0.08) * 11.2);
		float veins = smoothstep(-0.43, 0.48, lace + 0.65 * fibers + 0.36 * fold.z);
		float skin = exp(-abs(edge + 0.135) * 19.0);
		float limb = exp(-abs(edge + 0.017) * 6.6);
		vec3 shade = mix(vec3(0.011, 0.002, 0.013), vec3(0.004, 0.008, 0.026), frost);
		vec3 hot = mix(vec3(1.0, 0.12, 0.018), vec3(1.0, 0.59, 0.18), veins);
		vec3 cold = mix(vec3(0.065, 0.086, 0.35), vec3(0.12, 0.82, 1.0), veins);
		vec3 tint = mix(hot, cold, smoothstep(0.27, 0.85, frost));
		float flux = 0.039 + 0.59 * smoothstep(0.47, 1.18, -p.z) + 1.8 * smoothstep(0.31, 1.04, p.z);
		float backscatter = 0.27 + 0.73 * pow(max(0.0, dot(sun, ray) / ray_length), 5.0);
		vec3 dust = shade * (0.6 + veins);
		dust += tint * (0.026 + veins * veins * 0.16 + ridge * 0.08) * (0.13 + facing * lit * flux);
		float light = (0.23 + 0.83 * veins + ridge) * (0.09 + 0.91 * facing) * (0.125 + 0.875 * lit);
		float reflected = 0.42 + 1.72 * echo(distance_to_core + 0.025 * lace);
		reflected += 0.45 * activity * ridge + 0.77 * flare * skin;
		vec3 glow = tint * (0.62 * skin + 0.9 * limb) * light * flux * (reflected + backscatter);
		glow += vec3(1.0, 0.32, 0.067) * core_light * (skin + 0.3 * limb) * light * 0.046;
		color += transmittance * (dust * (1.0 - absorb) + glow * path * 2.34);
		transmittance *= absorb;
	}
	return vec4(color, transmittance);
}

vec4 interior(vec3 eye, vec3 ray, vec3 offset, vec2 orbit, vec3 vista, float spot_light) {
	float exit_light = smoothstep(0.14, 0.79, eye.z);
	vec3 night = vec3(0.006, 0.008, 0.034);
	vec3 sky = mix(night, vista, exit_light);
	float layer_z = 100.0;
	vec4 star = vec4(0.0, 0.0, 0.0, 1.0);
	if (eye.z < 0.25) {
		star = stellar_system(eye, ray, offset, layer_z);
	}
	vec4 gas = canyon(eye, ray, offset, orbit, layer_z, star, spot_light);
	return vec4(gas.rgb + sky * gas.a, gas.a * exit_light);
}
