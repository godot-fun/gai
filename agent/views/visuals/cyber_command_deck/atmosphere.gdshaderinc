// Integrate a thin, exponentially stratified atmosphere along the actual
// view ray. The planet blocks the far segment, and also shadows samples
// that lie below the sun's local horizon. Heights are exaggerated for HUD scale.
const float SKY_RADIUS = 1.113;
const int STEPS = 7;

vec4 atmosphere(vec3 ray, float impact_squared) {
	if (impact_squared >= SKY_RADIUS * SKY_RADIUS) {
		return vec4(0.0);
	}
	float half_path = sqrt(SKY_RADIUS * SKY_RADIUS - impact_squared);
	float front = -eye * ray.z - half_path;
	float back = -eye * ray.z + half_path;
	if (impact_squared < 1.0) {
		back -= half_path + sqrt(1.0 - impact_squared);
	}
	float step_length = (back - front) / float(STEPS);
	vec3 delta = ray * step_length;
	vec3 sample_pos = vec3(0.0, 0.0, eye) + ray * (front + 0.5 * step_length);
	vec3 scatter = vec3(0.0);
	float transmittance = 1.0;
	vec3 blue = mix(cold, beam, 0.12);
	vec3 day = mix(cold, beam, 0.63);
	vec3 twilight = mix(signal_color, vec3(1.0), 0.25);
	for (int i = 0; i < STEPS; i++) {
		float r2 = dot(sample_pos, sample_pos);
		float altitude = max(0.0, sqrt(r2) - 1.0);
		float rayleigh = exp2(-altitude * 55.0);
		float aerosol = exp2(-altitude * 148.0);
		float mu = dot(sample_pos, key_light);
		float horizon = mu + sqrt(max(0.0, r2 - 1.0));
		float lit = smoothstep(-0.085, 0.23, horizon);
		float direct = smoothstep(-0.06, 0.82, mu);
		float haze = (2.19 * rayleigh + 3.5 * aerosol) * step_length;
		vec3 fill = mix(blue * 0.28, mix(blue, day, direct), lit);
		float dusk = bell((horizon - 0.035) * 10.3);
		fill += twilight * (0.42 * dusk * aerosol);
		fill += mix(day, vec3(1.0), 0.58) * (direct * direct * aerosol * 1.41);
		scatter += fill * haze * transmittance;
		transmittance *= exp(-haze);
		sample_pos += delta;
	}
	return vec4(scatter, 1.0 - transmittance);
}

// Shoulder for very bright pixels, shared by the ocean glint and the
// thin solar limb so detail survives compositing to the SDR desktop.
vec3 film_response(vec3 light) {
	vec3 c = max(vec3(0.0), light);
	return min(vec3(1.0), c * (1.27 + 0.29 * c) / (1.0 + 0.83 * c));
}
