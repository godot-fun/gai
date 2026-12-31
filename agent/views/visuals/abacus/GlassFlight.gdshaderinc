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

// The pressure front releases each island at its own radius. The
// centre opens first. Small chips spin and scatter wider than the slabs.
vec3 release_pose(vec2 anchor, vec3 salts, float seed, float span, float t, float dt, out mat3 attitude) {
	bool chip = span < 0.0;
	float radius = length(anchor);
	vec2 ray = radius > 0.00005 ? anchor / radius : direction(6.283 * salts.y);
	vec2 tangent = vec2(-ray.y, ray.x);
	float air = 1.0 - exp(-6.41 * max(0.0, dt));
	float coast = max(0.0, t - 0.228);
	float distance_flown = 0.294 * air + 0.33 * coast;
	float speed = -0.32 + 2.04 * seed + 2.67 * pow(seed, 6.0);
	float flutter = 1.0 - 0.52 * smoothstep(0.013, 0.164, abs(span));
	float spin = (salts.x - 0.5) * 2.0;
	vec2 fling = ray * (0.27 + 0.73 * salts.y + 0.24 * seed);
	fling += tangent * (0.12 * beat.z + spin * (chip ? 0.86 : 0.43));
	fling *= 1.0 + 0.25 * (1.0 - smoothstep(0.11, 0.46, radius));
	if (chip) {
		fling += direction(salts.z * 28.1) * 0.758;
		speed += 0.43 * spin;
	}
	vec3 movement = vec3(fling, speed) * distance_flown;
	movement.y += (0.046 + 0.077 * salts.y) * coast * coast;
	float phase = distance_flown * (7.8 + 13.4 * salts.z) * flutter;
	vec2 angle = vec2(phase * sign(spin), spin * phase * 0.41);
	if (chip) { angle *= 1.46; }
	vec3 axis = normalize(vec3(direction(salts.y * 28.1), 0.58 * spin));
	attitude = tumble(axis, angle);
	return vec3(anchor, 0.0) + movement;
}

vec2 image_point(vec3 world) {
	return world.xy * optics.x / max(0.057, optics.x - world.z);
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
