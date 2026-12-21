// The first hot spot lies between the distorted surfaces. It is
// carried inward with the two cores over the first fraction of a turn.
vec3 contact_light(vec3 ray, vec2 screen, float focal) {
	float t = binary_orbit.x;
	if (t < -0.45 || t >= 29.7) {
		return vec3(0.0);
	}
	float age = max(t, 0.0);
	vec3 eye = eye_position() / stellar_radii.x;
	vec3 collision = orbital_axis(binary_orbit.z) * (-0.1512 * (1.0 - smoothstep(0.0, 0.39, t)));
	vec3 point = camera_space(collision - eye);
	vec2 delta = screen - (camera_path.yz - point.xy * (focal / point.z)) * vec2(1.0, -1.0);
	float r = length(delta);
	float height = length(cross(eye - collision, ray));
	float rise = smoothstep(-0.042, 0.135, t);
	float burn = rise * exp(-2.43 * max(0.0, t - 0.23));
	float peak = gaussian((t - 0.155) / 0.137) * rise;
	float precursor = pulse_window(t, vec4(-0.45, -0.01, 0.0, 0.13));
	float wind = rise * exp(-age * 0.18);
	vec3 light = vec3(0.0);
	// White at the point of contact, gold at the tangential shock.
	float w = 0.041 + 0.72 * smoothstep(-0.01, 0.29, t);
	float hot = 5.3 * gaussian(height / w) + 1.17 * exp(-height / (2.1 * w));
	light += vec3(1.36, 1.09, 0.78) * (burn + 0.096 * precursor) * hot;
	light += vec3(0.46, 0.59, 1.0) * exp(-r * 4.7) * (peak * 1.16 + burn * 0.68);
	// Lens response with narrow diffraction spikes and a broad, soft flare.
	vec2 p = spin(delta, -0.021);
	float bar = exp(-abs(p.y) * 211.0 - abs(p.x) * 1.89) + 0.23 * exp(-abs(p.y) * 39.0 - abs(p.x) * 0.91);
	float shard = 0.0;
	for (int i = 0; i < 5; i++) {
		float j = float(i);
		vec2 q = spin(p, 0.53 + 2.39996 * j);
		shard += exp(-abs(q.y) * (260.0 + 83.0 * j) - abs(q.x) * (5.2 + j * 2.0));
	}
	light += vec3(0.72, 0.81, 1.0) * (bar * (0.98 * peak + 1.23 * burn + 0.18 * wind) + shard * (0.61 * burn + 0.13 * wind));
	// Long after the sharp flash the central source cools and contracts.
	float size = mix(0.049, 0.006, smoothstep(0.06, 4.4, age));
	float ember = 2.86 * gaussian(r / size) + 0.81 * exp(-r / (size * 2.76));
	vec3 tint = mix(vec3(0.35, 0.68, 1.0), vec3(1.0, 0.45, 0.19), smoothstep(3.8, 13.0, age));
	light += tint * ember * wind;
	light += stellar_point(delta * 0.41) * rise * (1.0 + 1.04 * wind);
	return (1.0 - exp(-light)) * remnant_visibility();
}
