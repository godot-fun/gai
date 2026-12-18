// Short, exponentially stratified view path. Integrate to sea level or
// the tangent. The far part of a grazing ray is attenuated by the near air.
const float SKY_RADIUS = 1.104;
const int AIR_STEPS = 8;

vec4 atmosphere(vec3 ray, float impact, float cover) {
	if (impact >= SKY_RADIUS * SKY_RADIUS) {
		return vec4(0.0);
	}
	float front = sqrt(SKY_RADIUS * SKY_RADIUS - impact);
	float back = sqrt(max(0.0, 1.0 - impact));
	float step_length = (front - back) / float(AIR_STEPS);
	vec3 step_ray = ray * step_length;
	vec3 pos = shell_hit(ray, impact, SKY_RADIUS) + 0.5 * step_ray;
	vec3 scatter = vec3(0.0);
	float transmittance = 1.0;
	vec3 blue = mix(cold, vec3(0.042, 0.25, 1.0), 0.44);
	vec3 cyan = mix(beam, vec3(0.32, 0.77, 1.0), 0.40);
	float cosine = dot(ray, key_light);
	float rayleigh_phase = 0.75 * (1.0 + cosine * cosine);
	float mie_phase = 0.26 / pow(1.36 - 1.2 * cosine, 1.5);
	for (int i = 0; i < AIR_STEPS; i++) {
		float r2 = dot(pos, pos);
		float height = max(0.0, sqrt(r2) - 1.0);
		float rayleigh = 3.08 * exp(-height * 60.0);
		float aerosol = 7.64 * exp(-height * 229.0);
		float mu = dot(pos, key_light);
		float horizon = mu + sqrt(max(0.0, r2 - 1.0));
		float daylight = smoothstep(-0.076, 0.33, horizon);
		float sunlight = smoothstep(-0.10, 0.79, mu);
		float air_mass = exp(-height * 71.0) / sqrt(0.028 + mu * mu);
		float sunset = smoothstep(-0.12, 0.12, horizon) * (1.0 - smoothstep(0.01, 0.32, mu));
		vec3 sky = mix(blue, cyan, sunlight * 0.65);
		vec3 extinction = exp(-vec3(0.038, 0.135, 0.37) * air_mass);
		vec3 haze = mix(blue, vec3(1.0, 0.97, 0.87) * extinction, 0.28 + 0.72 * sunlight);
		vec3 source = sky * (rayleigh * rayleigh_phase) + haze * (aerosol * mie_phase);
		source *= 0.16 + daylight * (0.43 + 0.78 * sunlight);
		source += vec3(1.0, 0.38, 0.089) * sunset * (0.26 * aerosol + 0.045 * rayleigh);
		scatter += source * (step_length * transmittance);
		transmittance *= exp(-(rayleigh + aerosol) * step_length);
		pos += step_ray;
	}
	scatter *= 1.0 + transmittance * (1.0 - cover);
	return vec4(scatter, 1.0 - transmittance);
}

// The lowest, densest band catches the first rays well before the
// solar disc clears the horizon. Keep it at least one pixel wide.
vec3 airglow(vec2 p, float r) {
	vec2 axis = normalize(solar_disc.xy);
	float alignment = dot(p / max(r, 0.001), axis);
	float lit = smoothstep(-0.04, 0.96, alignment);
	float arc = bell((1.0 - alignment) * 15.0);
	float distance_to_sun = length(p - axis);
	float rim = exp(-abs(1.0 - r) * 49.0);
	float edge = bell((1.002 - r) * min(radius_px, 285.0));
	float daylight = metering.y;
	float gain = 0.34 + 0.66 * daylight;
	vec3 blue = mix(cold, beam, 0.23 + 0.51 * lit);
	vec3 silver = mix(beam, vec3(1.0), 0.66);
	vec3 sunset = mix(vec3(1.0, 0.225, 0.033), sun_color(), 0.24);
	vec3 light = blue * (0.31 + 0.74 * lit) * rim * gain;
	light += mix(blue, silver, 0.80 * lit) * (0.32 + 0.59 * lit) * edge * gain;
	light += arc * mix(sunset, silver, daylight) * (rim * 0.96 + edge * 0.94);
	light += mix(sunset, silver, daylight) * bell(distance_to_sun * 7.1) * (0.19 + 0.31 * solar_disc.w);
	light += cold * exp(-abs(r - 0.982) * 13.0) * (0.087 + 0.037 * lit) * gain;
	light += blue * exp(-abs(1.024 - r) * 24.8) * lit * (0.119 + 0.203 * daylight);
	light += sunset * arc * bell((r - 1.013) * 48.0) * (0.24 - 0.22 * daylight);
	return light * (1.0 - smoothstep(1.075, 1.21, r));
}

// A linear toe preserves faint city lights. An exponential shoulder
// rolls the bright clouds, ocean and solar corona off into display white.
vec3 film_response(vec3 light) {
	vec3 c = max(vec3(0.0), light * metering.x);
	vec3 above = max(vec3(0.0), c - 0.42);
	return min(c, vec3(0.42)) + 0.58 * (1.0 - exp(-above / 0.58));
}
