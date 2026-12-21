// Camera-plane projection of a captured orbit, in units of the apparent
// shadow radius. The inner turn slows radially as angular speed increases.
// All passes evaluate the same orbit at different times along the debris train.
uniform vec4 u_fall[3];
uniform vec2 u_center;
uniform vec2 u_size;
uniform float u_shadow = 1.0;
uniform float u_gain;
uniform sampler2D bh_tex : filter_linear, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;

vec2 bearing(float a) {
	return vec2(cos(a), sin(a));
}

float entry(vec2 ray) {
	vec2 span = mix(u_center, u_size - u_center, step(vec2(0.0), ray));
	vec2 dist = span / max(abs(ray), vec2(0.001));
	return clamp(min(dist.x, dist.y) / u_shadow, 3.15, 7.45);
}

vec2 fall_point(vec4 orbit, float age) {
	float start = entry(bearing(orbit.y));
	// The radial fall accelerates until the turn into the photon orbit.
	float flight = age - 0.069 * sin(TAU * clamp(age, 0.0, 1.0));
	float d = (start - 1.0) * (1.0 - flight);
	// Smooth the turn at the limb. The same derivative sets the velocity
	// streaks and every cross-section of the connected plasma ribbons.
	float plunge = age - 1.0;
	float drop = 1.125 * (plunge + sqrt(plunge * plunge + 0.00064));
	float r = max(0.51, 0.93 + 0.5 * (d + sqrt(d * d + 0.044)) - drop);
	float inside = 0.5 * (1.0 - r + sqrt((r - 1.0) * (r - 1.0) + 0.0016));
	float throat = r + inside;
	float curve = (2.22 + 0.65 * abs(orbit.w)) * (1.0 / (throat * throat) - 1.0 / (start * start));
	// A last, strongly foreshortened sweep in front of the silhouette.
	curve += 1.42 * smoothstep(0.63, 1.036, age);
	curve += 5.0 * inside + 2.17 * smoothstep(0.984, 1.159, age);
	float approach = clamp((start - r) / (start - 1.0), 0.0, 1.0);
	float bend = mix(0.24, 0.095, abs(orbit.w));
	curve += bend * sin(PI * approach) * smoothstep(3.0, 5.9, start);
	float angle = orbit.y + sign(orbit.w) * (curve + 0.008 * (start - r));
	return r * bearing(angle);
}

float life(float age) {
	return smoothstep(0.0, 0.11, age) * (1.0 - smoothstep(1.28, 1.44, age));
}

vec3 fire_color(float key, float heat) {
	vec3 ember = mix(vec3(1.0, 0.09, 0.008), vec3(0.019, 0.35, 1.0), smoothstep(0.56, 0.77, abs(key)));
	return mix(ember, vec3(1.0, 0.88, 0.63), smoothstep(0.36, 1.08, heat));
}

// In the apparent shadow only the hot foreground lane can still occult
// falling matter. The solid shadow itself also has alpha one, so alpha
// alone cannot distinguish the two.
float lane_visibility(vec3 radiance, float radius) {
	float lane = smoothstep(0.035, 0.28, max(radiance.r, max(radiance.b, radiance.g)));
	return 1.0 - lane * (1.0 - smoothstep(0.88, 1.065, radius));
}

float at_horizon(float radius) {
	return smoothstep(0.61, 0.92, radius);
}
