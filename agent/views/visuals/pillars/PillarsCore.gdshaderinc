#include "res://agent/views/visuals/pillars/PillarsIgnition.gdshaderinc"

// Radiative interior. The rays integrate glowing, dragged-out filaments,
// interleaved with denser material that silhouettes them against the centre.
// Coordinates on a streamline are its direction and logarithmic radius.
vec3 magnetic_flow(vec3 n, float height, float age) {
	float twist = 0.74 * height + 0.39 * age + 0.31 * sin(2.11 * height - age * 0.59);
	n.xy = spin(twist + 0.56 * n.z) * n.xy;
	n.xz = spin(0.44 * sin(2.84 * n.y + 0.71 * age) + 0.27 * height) * n.xz;
	return n;
}

// The ignition front is a thin radiative interface inside the flow. Locate
// the crossing along the ray, then resolve the pieces smaller than a volume
// step on the tangent plane. The stellar material behind it remains visible
// through fissures, especially where the rising plume opens into a vent.
vec4 ignition_front(vec3 eye, vec3 ray, float radius, float age, vec3 offset, out float layer_z) {
	vec4 empty = vec4(0.0, 0.0, 0.0, 1.0);
	layer_z = 10.0;
	float closest = -dot(eye, ray);
	float gap = (length(eye) - radius) / radius;
	if (closest < 0.0 || gap <= 0.0) { return empty; }
	vec3 limb = (eye + ray * closest) / radius;
	float rho = length(limb);
	if (rho > 1.83) { return empty; }
	float t = closest - radius * sqrt(max(0.0, 1.0 - rho * rho));
	layer_z = eye.z + ray.z * t;
	vec3 n = (eye + ray * t) / radius;
	float distance_gate = smoothstep(0.0, 0.27, t / radius) * smoothstep(0.0, 0.097, gap);
	vec3 axis = normalize(vec3(0.29, 0.891, 0.342));
	vec3 d = n;
	d.xy = spin(0.38 * age + 0.6 * n.z) * d.xy;
	d.yz = spin(0.24 * age - 0.36 * n.x) * d.yz;
	vec3 q = d * 2.08 + offset;
	vec3 eddy = vec3(fbm(q), fbm(q + 4.13), fbm(q - 11.42));
	vec3 lane = q + eddy * 0.52 + 0.09 * age * axis;
	float wave = fbm(lane * 1.62);
	float seam = fbm(lane * 4.95 + 0.85 * wave);
	float knot = fbm(q * 18.7 + 0.97 * wave + 1.24 * seam);
	float stria = fbm(q * 57.0 + 1.74 * knot + 1.21 * seam);
	float ground = wave + 0.46 * seam + 0.19 * knot + 0.109 * stria;
	float plume = max(0.0, 0.49 + seam + knot * 0.79 + stria * 0.55);
	float front = rho - 1.0 + 0.16 * ground + 0.071 * eddy.z;
	float rim = exp(-abs(front) * 18.2);
	float ring = exp(-abs(front + 0.047 + 0.051 * knot) * 81.0);
	float jet = 0.42 + 0.97 * plume + smoothstep(0.14, 0.54, ground);
	float vent = length((n.xy - vec2(0.025, -0.103)) * vec2(0.94, 1.32));
	float crack = vent + 0.47 * ground + 0.21 * eddy.y - 0.24;
	crack -= 0.64 * (1.0 - smoothstep(0.0, 1.41, gap));
	float opening = (1.0 - smoothstep(-0.11, 0.076, crack)) * (1.0 - 0.64 * smoothstep(0.41, 1.59, gap));
	float fracture = exp(-abs(crack) * 22.0);
	float surface = 1.0 - smoothstep(-0.12, 0.138, front);
	float filament = exp(-abs(ground - 0.138 - 0.053 * eddy.x) * 31.0);
	float wrack = exp(-abs(seam + 0.44 * knot + 0.19 * stria - 0.032) * 15.0);
	float hot = max(0.0, 0.52 + 1.72 * ground - 0.66 * eddy.x);
	float pulse = 1.21 + 0.17 * sin(age * 3.02 + 5.7 * eddy.z);
	vec3 glass = vec3(0.012, 0.032, 0.112) + vec3(0.086, 0.41, 1.93) * hot * hot;
	vec3 metal = vec3(0.36, 1.31, 2.53) * (0.62 + 0.77 * plume);
	vec3 white = vec3(1.79, 2.49, 3.29);
	vec3 skin = glass * (0.59 + 0.44 * wrack);
	skin += metal * (filament * 1.79 + wrack * 0.64 * hot) * jet;
	skin += white * (hot * hot * hot * 0.81 + plume * plume * filament);
	vec3 light = surface * 0.73 * (skin * (1.0 - opening) + 1.19 * metal * fracture);
	light += (metal * (0.76 * rim + 0.42 * ring) + white * rim * plume * 2.4) * jet * pulse;
	light += vec3(0.091, 0.32, 1.0) * exp(-abs(front) * 6.3) * jet;
	float opacity = surface * (1.0 - opening) * 0.96;
	return vec4(light * distance_gate, 1.0 - opacity * distance_gate);
}

// A braid of plasma travels on an inclined current sheet. Intersect its
// plane first, then use arclength and transverse distance to map each
// filament. The oblique planes cross in front of and behind the core.
vec3 siphon(vec3 eye, vec3 ray, float stop_at, float age, vec3 offset, float id) {
	float angle = id * 2.439 + 0.51 * sin(id * 11.271) - 0.28 * age;
	vec2 axis = vec2(cos(angle), sin(angle));
	float pitch = sin(1.78 * id + 0.872) * 0.86;
	vec3 normal = normalize(vec3(axis * pitch, 1.0));
	float slope = dot(normal, ray);
	if (slope < 0.037) { return vec3(0.0); }
	float height = 0.49 * sin(id * 11.9) - 0.32 + 0.19 * sin(age * 0.47 + id * 3.11);
	float along = (height - dot(normal, eye)) / slope;
	if (along <= 0.0 || along >= stop_at + 0.31) { return vec3(0.0); }
	vec3 p = eye + ray * along;
	float r = length(p);
	if (r < 0.73 || r > 12.7) { return vec3(0.0); }
	float h = log(r);
	vec2 d = spin(-angle) * p.xy;
	float turn = h * (1.13 + 0.39 * sin(id * 0.84)) + 0.29 * sin(3.79 * h - id + 0.34 * age);
	d = spin(-turn) * d;
	if (d.x <= 0.0) { return vec3(0.0); }
	float crossflow = d.y / r;
	float dense = 0.55 + 0.45 * cos(id * 2.69 + 0.63);
	float pinch = 0.13 + 0.27 * dense + 0.086 * sin(id * 7.391 + h * 3.47 + age * 0.78);
	if (abs(crossflow) > pinch + 0.58) { return vec3(0.0); }
	float travel = h + age * (0.69 + 0.12 * sin(id));
	vec3 q = vec3(h * 4.1, crossflow * 5.1, id * 17.83) + offset;
	float eddy = fbm(q + vec3(age * 0.89, 0.0, age * 0.17));
	float torsion = 0.49 * sin(6.2 * h + 0.83 * age) + 0.51 * sin(4.51 * h - 1.17 * id + 1.29 * age);
	float bend = crossflow + 0.179 * eddy + 0.093 * torsion;
	float u = bend / pinch;
	float rise = 0.31 + 0.24 * sin(0.38 * age + 3.3 * id);
	vec3 spiral = vec3(travel * 2.2, u * 2.9, id * 9.73 + 0.24 * age) + offset;
	float current = fbm(spiral);
	float vein = fbm(vec3(travel * 3.6, u * 16.0 + 2.04 * current, id * 14.2) + offset);
	float hair = fbm(vec3(travel * 6.1, u * 43.0 + 2.9 * current + vein, id + 0.21 * age) + offset);
	float v = u + 0.18 * current + 0.056 * vein + 0.016 * hair;
	float width = exp(-v * v * 1.49);
	float variation = max(0.0, 0.54 + current + 0.83 * vein + 0.52 * hair);
	float curve = sin(travel * 5.61 + 2.35 * eddy + id);
	float rope = exp(-abs(v + rise * curve) * 21.0) + 0.81 * exp(-abs(v - 0.49 * curve) * 40.0);
	float outline = exp(-abs(abs(v) - 0.97 + 0.29 * torsion) * 14.1);
	float fiber = exp(-abs(vein + 0.31 * hair + 0.72 * current) * 9.3);
	float tight = pow(max(0.0, sin(v * 68.0 + current * 5.2 + 0.41 * hair)), 7.0);
	float power = (0.46 + 0.78 * variation) * (0.34 + 0.73 * dense);
	float cool = smoothstep(-0.58, 0.62, 0.95 * sin(4.9 * id + 1.81) + 0.28 * eddy - 0.41 * h);
	vec3 sky = vec3(0.016, 0.207, 1.0) + vec3(0.064, 0.42, 1.3) * variation;
	vec3 fire = vec3(1.29, 0.053, 0.006) + vec3(0.92, 0.46, 0.037) * variation;
	vec3 gold = vec3(1.96, 0.97, 0.27);
	vec3 plasma = mix(fire, sky, cool);
	vec3 filament = mix(gold, vec3(0.72, 2.32, 2.8), cool);
	float light = width * (0.052 + 0.126 * tight + 0.57 * variation * variation + 0.29 * fiber) + outline * 0.27;
	vec3 glow = plasma * light + filament * (rope * 0.83 + (0.19 * tight + fiber * 0.43) * variation * width);
	glow += vec3(1.64, 1.31, 1.05) * rope * variation * variation;
	float envelope = smoothstep(0.73, 1.34, r) * (1.0 - smoothstep(5.74, 12.7, r));
	envelope *= smoothstep(0.0, 0.83, along) * (1.0 - smoothstep(-0.081, 0.31, along - stop_at));
	envelope *= smoothstep(0.037, 0.32, slope) * smoothstep(0.0, 0.38, d.x / r);
	return glow * power * envelope * (0.73 + 0.18 * sin(h * 6.1 + age * 2.42)) / sqrt(0.64 + h);
}

vec3 magnetic_braids(vec3 eye, vec3 ray, float radius, float age, vec3 offset) {
	vec3 origin = eye / radius;
	float gate = smoothstep(0.64, 1.64, -origin.z);
	if (gate <= 0.0) { return vec3(0.0); }
	float hit = sphere_distance(origin, ray, 0.98);
	vec3 ligaments = vec3(0.0);
	for (int j = 0; j < 10; j++) {
		ligaments += siphon(origin, ray, hit, age, offset, float(j));
	}
	return gate * ligaments;
}

// A single pressure front runs against the infall, overtaking the camera.
// Its bright tangencies and fractured surface move out through the edges of
// the frame before the observer passes through the ignition front itself.
vec3 pressure_front(vec3 eye, vec3 ray, vec3 offset) {
	float age = core_time + 7.31;
	if (age <= 0.0 || age >= 3.21) { return vec3(0.0); }
	float r = 0.0327 + age * (0.028 + age * 0.0089);
	vec3 p = eye / r;
	float closest = -dot(p, ray);
	if (closest < 0.46) { return vec3(0.0); }
	vec3 n = p + ray * closest;
	float rho = length(n);
	if (rho < 0.39 || rho > 1.67) { return vec3(0.0); }
	vec3 q = n * 3.8 + offset;
	vec3 curl = vec3(fbm(q), fbm(q - 4.08), fbm(q + 2.34));
	vec3 fold = q + 0.78 * curl + vec3(age * 0.124, age * 0.241, 0.0);
	float roll = fbm(fold * 1.71);
	float crest = fbm(q * 5.81 + 1.72 * roll + curl);
	float grain = fbm(q * 26.7 + 1.3 * crest + roll);
	float d = rho - 1.025 + 0.103 * curl.x + 0.124 * roll + 0.066 * crest + 0.021 * grain;
	float mass = smoothstep(0.39, 0.76, rho) * (1.0 - smoothstep(1.36, 1.67, rho));
	float brightness = smoothstep(0.0, 0.52, age) * (1.0 - smoothstep(2.11, 3.21, age));
	float petals = 0.29 + smoothstep(-0.53, 0.64, n.y + 0.41 * n.x + 0.86 * roll);
	float flux = max(0.0, 0.49 + 0.91 * curl.y + 0.79 * roll + 0.66 * crest + 0.49 * grain);
	float luminous = exp(-abs(d) * 18.6);
	float rim = exp(-abs(d + 0.051 * crest) * 109.0);
	float trail = exp(-abs(d + 0.139 + 0.087 * roll) * 56.0);
	float glow = luminous * (0.43 + flux * 0.9) + rim + 0.34 * trail;
	vec3 tint = mix(vec3(0.027, 0.23, 1.0), vec3(0.23, 1.2, 1.37), min(flux, 1.0));
	vec3 light = tint * glow + vec3(1.17, 1.27, 1.11) * rim * flux;
	return light * brightness * petals * (flux + 0.19) * mass * smoothstep(0.46, 1.0, closest) * 0.57;
}

vec4 fusion_field(vec3 eye, vec3 ray, vec3 offset, float age, float spot_light) {
	vec4 sum = vec4(0.0, 0.0, 0.0, 1.0);
	// Fixed sinh distribution from -0.149 to +0.149. The innermost
	// intervals are 23 times finer than those at the two outer limits.
	float z = -0.149;
	float u = 0.0221367978;
	float end_z = mix(0.059, 0.149, smoothstep(-0.013, 0.038, eye.z));
	float inv_z = 1.0 / ray.z;
	float pulse = 0.5 + 0.5 * sin(2.77 * age);
	float radius = 0.0338 + pulse * 0.0027;
	float layer_z;
	vec4 skin = ignition_front(eye, ray, radius, age, offset, layer_z);
	vec4 collision = ignition_wave(eye, ray, offset);
	bool approaching = true;
	vec3 drift = offset + vec3(0.04, -0.09, 0.14) * age;
	for (int i = 0; i < 96; i++) {
		float lower = max(z, eye.z);
		u *= 1.0826218177;
		z = 0.0033 * (u - 1.0 / u);
		if (lower >= z) { continue; }
		if (z >= layer_z) {
			sum.rgb += sum.a * skin.rgb;
			sum.a *= skin.a;
			layer_z = 10.0;
		}
		if (sum.a < 0.004 || lower >= end_z) { break; }
		if (approaching && z >= -0.0206) {
			sum.rgb += sum.a * collision.rgb;
			sum.a *= collision.a;
			approaching = false;
		}
		float step_length = (z - lower) * inv_z;
		vec3 p = eye + ray * ((0.5 * (lower + z) - eye.z) * inv_z);
		float r = max(0.00018, length(p));
		vec3 n = p / r;
		float f = r / radius;
		if (f > 6.4) { continue; }
		float h = log(f + 0.021);
		float path = step_length / r;
		path *= 1.0 - smoothstep(end_z - 0.024, end_z, z);
		float veil = 1.0 - smoothstep(3.3, 6.4, f);
		vec3 field = magnetic_flow(n, h, age);
		vec3 q = field * 3.33 + drift + h * vec3(0.18, -0.32, 0.417);
		vec3 roll = vec3(lattice_noise(q), lattice_noise(q + 7.3), lattice_noise(q - 11.81));
		vec3 tube = q + roll * 0.72;
		float cloud = lattice_noise(tube * 2.17) + 0.47 * lattice_noise(tube * 4.61);
		float arc = field.y + 0.26 * sin(5.03 * field.x + age * 0.71) + 0.36 * roll.z + 0.173 * cloud;
		float polar = field.x * field.z - 0.13 + 0.21 * roll.x + 0.093 * cloud;
		float cord = exp(-abs(arc) * 17.0) + 0.49 * exp(-abs(polar) * 29.0);
		float b = lattice_noise(tube * 9.01 + cloud * 1.83);
		float detail = lattice_noise(tube * 24.1 + 0.92 * b + cloud * 0.89);
		float current = max(0.0, 0.53 + cloud * 1.21 + 0.68 * b + detail * 0.52);
		float structure = exp(-abs(cloud + 0.37 * b + 0.25 * detail - 0.06) * 14.0);
		float sheet = smoothstep(-0.08, 0.45, cloud + 0.76 * roll.y - 0.52 * b - spot_light * 0.29);
		float edge = f - 1.0 + 0.21 * roll.z + 0.15 * cloud + 0.067 * b;
		float wall = exp(-abs(edge) * 6.46);
		float fissure = exp(-abs(edge) * 28.0);
		float inside = 1.0 - smoothstep(0.77, 1.16, f);
		float thickness = veil * (sheet * 0.49 + cord * 0.37) + 1.21 * wall;
		float transmission = exp(-max(0.0, thickness) * path);
		float charge = mix(0.11, 1.36, smoothstep(-0.28, 0.45, 0.83 * cloud + 0.68 * b + 0.58 * detail));
		float cold = smoothstep(-0.46, 0.66, field.y * 0.86 + field.z * 0.49 + 0.62 * roll.x);
		vec3 gold = mix(vec3(0.83, 0.039, 0.009), vec3(2.38, 1.31, 0.22), current * 0.66);
		vec3 ice = vec3(0.064, 0.49, 1.64) + vec3(0.46, 1.34, 1.92) * charge * charge;
		vec3 ropes = mix(gold, ice, cold);
		float force = (0.20 + 0.43 * current) * (1.0 + activity * 0.41 + flare * 0.73 + echo(r * 14.1));
		float jet = cord * (0.41 + 2.17 * structure + current * current);
		vec3 light = ropes * (jet * 0.44 + sheet * 0.031) * force * veil;
		vec3 fusion = mix(vec3(0.071, 0.21, 0.91), vec3(0.87, 2.54, 3.24), charge * 0.71);
		light += fusion * 0.087 * ((1.04 + 2.36 * structure + charge * charge * 1.83) * wall + fissure * 6.74);
		light += vec3(2.91, 1.88, 0.42) * current * current * wall * 0.031 * (0.67 + 0.44 * pulse);
		float pinch = exp(-abs(arc + 0.27 * b) * 31.0);
		float energy = 0.17 + charge * 0.87 + structure * 0.47;
		light += inside * 0.047 * (ice * 1.87 * pinch + gold * jet * 1.49) * energy;
		light += vec3(1.41, 1.77, 2.16) * exp(-f * 63.0) * 0.92;
		sum.rgb += sum.a * light * path;
		sum.a *= transmission;
	}
	sum.rgb += magnetic_braids(eye, ray, radius, age, offset);
	sum.rgb += pressure_front(eye, ray, offset);
	return sum;
}
