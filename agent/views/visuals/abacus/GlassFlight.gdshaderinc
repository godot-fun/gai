// Motion of the rigid pieces, measured in units of the optical sensor.
// Shape, release time, pressure and spin are all evaluated analytically,
// so scrubbing and variable-rate playback follow the same trajectories.
vec2 direction(float angle) {
	return vec2(cos(angle), sin(angle));
}

// Rotation about an arbitrary split axis, followed by a spin in the
// image plane. The displacement and its earlier sample share the axis.
mat3 tumble(vec3 axis, vec2 angle) {
	float c = cos(angle.x);
	vec3 v = axis * sin(angle.x);
	mat3 skew = mat3(vec3(0.0, v.z, -v.y), vec3(-v.z, 0.0, v.x), vec3(v.y, -v.x, 0.0));
	mat3 spin = c * mat3(1.0) + skew + (1.0 - c) * outerProduct(axis, axis);
	vec2 x = direction(angle.y);
	return mat3(vec3(x, 0.0), vec3(-x.y, x.x, 0.0), vec3(0.0, 0.0, 1.0)) * spin;
}

// A second cleavage plane runs inside the thick seams. The recoil
// sweeps these slivers back behind the aperture. A pressure cone around
// each oncoming head turns them edge-on and drives them past the eye.
vec3 wake_pose(vec2 anchor, vec3 salts, float seed, float span, float t, float dt, out mat3 attitude) {
	bool lead = span < 2.0;
	float hand = (lead ? 1.0 : -1.0) * beat.z;
	float time = t - (lead ? 0.798 : 2.291);
	float late = fract(seed * 59.18);
	float wait = time + 0.142 - 0.744 * late;
	float pass = clamp((wait + 0.448) / 0.683, 0.0, 1.0);
	float lift = 1.0 - exp(-max(dt, 0.0) * 7.8);
	float fast = smoothstep(-0.93, -0.374, wait);
	float angle = salts.y * TAU + hand * (0.18 * t + 0.89 * pass);
	bool macro = fract(span) > 0.046;
	float radius = macro ? 0.186 + 0.283 * salts.z : 0.074 + 0.537 * salts.z;
	vec2 arc = direction(angle) * min(aspect, vec2(1.36)) * radius;
	vec2 path = anchor + (0.21 * direction(seed * 712.8) - 0.18 * anchor) * lift;
	vec2 target = arc * (0.993 - 0.39 * pass);
	target += vec2(0.08 * hand * (pass - 0.48), -0.112 * (1.0 - pass));
	float z = mix(-lift * (0.51 + 0.26 * seed), -0.51, fast) + 1.49 * pow(pass, 1.43);
	float flip = (hand * lift + 0.39 * t + 1.35 * pass) * (2.1 + salts.x * 3.54);
	vec2 rotation = vec2(flip * sign(seed - 0.5), hand * (angle + 0.65 * pass));
	attitude = tumble(normalize(vec3(direction(5.17 * seed), 0.23)), rotation);
	return vec3(mix(path, target, fast), z);
}

// Most of the plate escapes in a cone. Some of the glass is caught in
// the return current, suspended just behind the shattered plane. The
// dragons overtake those pieces in two waves, first horn, then shoulder.
vec3 release_pose(vec2 anchor, vec3 salts, float seed, float span, float t, float dt, out mat3 attitude) {
	if (span < -1.0) {
		// Powder and sharp cones leave the contact itself, long before
		// the rest of the glass lifts. One short ballistic arc per chip.
		float age = max(0.0, dt);
		float q = 1.0 - exp(-8.68 * age);
		vec2 offset = direction(192.3 * seed) * (0.045 + 0.163 * salts.x) * q;
		offset.y += (0.51 + 1.21 * salts.y) * age * age;
		vec3 axis = normalize(vec3(direction(seed * 11.36), 0.47));
		attitude = tumble(axis, vec2(53.6 * age + 8.71 * salts.y, age * (22.4 - 46.87 * seed)));
		return vec3(anchor + offset, age * (0.23 + 2.39 * seed));
	}
	if (span >= 1.0) { return wake_pose(anchor, salts, seed, span, t, dt, attitude); }
	bool chip = span < 0.0;
	float radius = length(anchor);
	vec2 ray = radius > 0.00005 ? anchor / radius : direction(6.283 * salts.y);
	vec2 tangent = vec2(-ray.y, ray.x);
	float air = 1.0 - exp(-6.41 * max(0.0, dt));
	float chase = max(0.0, t - 0.228);
	float distance_flown = 0.294 * air + 0.24 * chase;
	float speed = -1.23 + 3.19 * seed + 2.67 * pow(seed, 6.0);
	float flutter = 1.0 - 0.52 * smoothstep(0.013, 0.164, abs(span));
	float spin = (salts.x - 0.5) * 2.0;
	float group = fract(seed * 402.061);
	vec2 fling = ray * (0.13 + 0.76 * salts.y + 0.24 * seed);
	fling += tangent * (spin * (chip ? 0.86 : 0.49));
	fling *= 1.0 + 0.25 * (1.0 - smoothstep(0.11, 0.46, radius));
	if (chip) {
		fling += direction(salts.z * 28.1) * 0.758;
		speed += 0.43 * spin;
	}
	vec3 movement = vec3(fling, speed) * distance_flown;
	movement.y += (0.046 + 0.077 * salts.y) * chase * chase;
	float phase = distance_flown * (7.8 + 13.4 * salts.z) * flutter;
	vec2 angle = vec2(phase * sign(spin), spin * phase * 0.41);
	if (group < (chip ? 0.66 : 0.39)) {
		// The captured layer recoils into depth. Keep the edges opening
		// in the first few frames before the flow turns toward the axis.
		bool first = fract(seed * 33.837) > 0.51;
		float center_time = first ? 0.838 : 2.296;
		float hand = first ? beat.z : -beat.z;
		float local_time = t - center_time;
		float sweep = smoothstep(-0.52, -0.048, local_time);
		float slip = max(0.0, local_time + 0.28 - 0.48 * salts.z - 0.14 * radius);
		float kick = 1.0 - exp(-slip * 3.23);
		float breath = smoothstep(0.038, 0.61, dt);
		float winding = ((0.087 * spin + 0.13 * chase) * breath + 0.32 * sweep + kick * (0.41 + spin * 0.34)) * hand;
		vec2 u = direction(winding);
		vec2 drift = (anchor + 0.159 * fling * air) * (1.0 - 0.25 * breath - 0.17 * sweep);
		vec2 arc = u * drift.x + vec2(-u.y, u.x) * drift.y;
		arc += air * vec2(0.057 * cos(seed * 82.7 + t), 0.092 * sin(seed * 29.4 + t));
		arc += (fling + tangent * hand * 0.23) * (kick * 0.37 + 0.52 * slip);
		arc.y += 0.071 * chase + 0.32 * slip * slip;
		float z = (seed * 0.47 - 0.431) * air + (0.36 * seed - 0.14) * sweep;
		z += kick * (0.47 + 0.44 * seed) + slip * 0.43;
		movement = vec3(arc - anchor, z);
		float toss = (air * 2.13 + chase * 1.56 + kick * 3.67) * (0.6 + salts.y) * flutter;
		angle = vec2(toss * sign(spin), winding + spin * toss * 0.34);
	}
	if (chip) { angle *= 1.46; }
	vec3 axis = normalize(vec3(direction(salts.y * 28.1), 0.58 * spin));
	attitude = tumble(axis, angle);
	return vec3(anchor, 0.0) + movement;
}

vec2 image_point(vec3 world) {
	return world.xy * optics.x / max(0.057, optics.x - world.z);
}

// Resolve the bow waves in the projected plane of the two moving
// muzzles. All corners share the same response, including the bevels.
// Returning the displacement in camera space preserves the original
// perspective of glass between the heads, and of slivers very close by.
vec3 bow_wave(vec2 point, vec2 origin, float hand, float reach, float pulse) {
	vec2 d = point - origin;
	float r2 = dot(d, d);
	vec2 outward = d * inversesqrt(0.00194 + r2);
	float flow = pulse * (1.0 - smoothstep(0.0, reach * reach, r2));
	vec2 swirl = vec2(-outward.y, outward.x) * hand;
	return vec3((outward + 0.47 * swirl) * flow, flow);
}

vec2 part_glass(inout vec3 pos, inout mat3 spin, float t, float seed) {
	if (t < 0.134 || t > 2.86 || pos.z > 0.638) { return vec2(0.0); }
	float together = smoothstep(0.134, 0.434, t) * (1.0 - smoothstep(0.462, 0.713, t));
	float first = smoothstep(0.426, 0.792, t) * (1.0 - smoothstep(0.967, 1.37, t));
	float reply = smoothstep(1.91, 2.28, t) * (1.0 - smoothstep(2.431, 2.86, t));
	if (first + reply + together < 0.0001) { return vec2(0.0); }
	float gust = smoothstep(-0.672, 0.023, pos.z) * (1.0 - smoothstep(0.262, 0.638, pos.z));
	vec2 p = image_point(pos);
	vec3 a = bow_wave(p, snouts.xy, beat.z, 0.34 + 0.174 * first, first + 0.85 * together);
	vec3 b = bow_wave(p, snouts.zw, -beat.z, 0.34 + 0.174 * reply, reply + 0.85 * together);
	vec3 force = (a + b) * gust;
	float impulse = 0.112 + 0.063 * seed;
	float dz = impulse * force.z * (0.56 + 0.442 * seed);
	pos.z += dz;
	pos.xy += impulse * force.xy * (1.0 - pos.z / optics.x) - p * (dz / optics.x);
	vec3 hinge = normalize(vec3(-force.y, force.x, 0.117));
	spin = tumble(hinge, force.z * vec2(0.69 + 0.67 * seed, (0.81 - seed) * beat.z)) * spin;
	return gust * vec2(a.z, b.z);
}

float defocus_radius(float z) {
	float focus_z = mix(0.16, 0.101, smoothstep(0.115, 0.49, beat.x));
	float coc = 0.00021 + 0.0019 * abs(z - focus_z);
	return coc + 0.0077 * pow(smoothstep(0.213, 0.671, z), 2.0);
}

// Re-use the two bevel strips as swept edges in the motion pass. The
// tangent of a tilted edge changes after the perspective divide. Pad
// in that projected basis so the shutter reaches beyond the silhouette
// even when a sliver crosses the entire filter in a single exposure.
vec2 swept_edge(vec3 p, vec3 tangent, vec2 uv, vec2 motion, float pad) {
	vec2 u = tangent.xy + p.xy * (tangent.z / max(0.041, optics.x - p.z));
	u /= max(0.00001, length(u));
	vec2 v = vec2(-u.y, u.x);
	float side = uv.y * 2.0 - 1.0;
	float end = fract(uv.x) < 0.06 ? -1.0 : 1.0;
	return v * side * (pad + 0.5 * abs(dot(v, motion))) + u * end * (pad + 0.5 * abs(dot(u, motion)));
}
