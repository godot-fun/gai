// Apparent center (xy), radius, and fraction above the horizon (w).
// Metering is exposure (x) and the transition from dawn to daylight (y).
uniform vec4 solar_disc;
uniform vec2 metering;
uniform vec2 optical_center;

vec3 sun_color() {
	return mix(vec3(1.0, 0.33, 0.063), vec3(1.0, 0.892, 0.695), metering.y);
}

float sunlight_amount() {
	return solar_disc.w * (light_theme ? 0.13 : 1.0);
}

// Optical bloom and diffraction are visible on both sides of the horizon.
// Only the disc itself is occulted by the planet.
vec3 solar_glare(vec2 p) {
	vec2 d = p - solar_disc.xy;
	float r = length(d);
	if (r > 0.76 || solar_disc.w <= 0.0) {
		return vec3(0.0);
	}
	float pixel = 0.77 / radius_px;
	float disc = 1.0 - smoothstep(solar_disc.z - pixel, solar_disc.z + pixel, r);
	float mask = smoothstep(-pixel, pixel, length(p) - 1.0);
	float angle = atan(d.y, d.x);
	float blades = pow(abs(cos(angle * 5.0 + 0.24)), 83.0);
	float star = (0.49 + 0.49 * sin(angle * 3.0 + 1.5)) * blades;
	float halo = 1.0 / (1.0 + 970.0 * r * r);
	vec3 warm = sun_color();
	vec3 light = warm * (1.92 * halo + 0.24 * exp(-r * 7.0));
	light += mix(warm, vec3(1.0), 0.39) * (0.66 * star + 0.26 * blades) * exp(-4.86 * r);
	light += warm * (0.75 * bell(d.y * 266.0) + 0.17 * bell(d.y * 56.0)) * bell(d.x * 2.91);
	light += mix(beam, vec3(1.0), 0.44) * bell(r * 12.4) * 0.28 * metering.y;
	light += warm * 0.29 * bell(r * 6.2) * (1.0 - metering.y);
	light *= sunlight_amount() * (1.0 - smoothstep(0.53, 0.76, r));
	light += mix(warm, vec3(1.0), 0.60) * disc * mask * (light_theme ? 0.15 : 2.3);
	return light;
}

// Low-frequency veiling glare and the long, slightly dispersed streak are
// drawn on the wider field to keep the lens free of rectangular cut-offs.
vec3 outer_glare(vec2 p) {
	vec2 d = p - solar_disc.xy;
	float r = length(d);
	float angle = atan(d.y, d.x);
	float spokes = 0.5 + 0.5 * sin(angle * 47.0 + 2.1 * sin(angle * 11.0));
	float veil = exp(-2.95 * r) * smoothstep(0.97, 1.19, length(p));
	vec3 warm = sun_color();
	vec3 glass = mix(cold, beam, 0.32);
	vec3 glow = mix(warm, glass, 0.19 + 0.76 * metering.y) * veil * (0.49 + 0.092 * spokes);
	float width = max(0.0032, 0.8 / radius_px);
	float ray = bell(d.y / width) + 0.18 * bell(d.y * 51.0);
	glow += mix(glass, vec3(1.0), 0.59) * ray * (0.54 * exp(-2.21 * abs(d.x)));
	glow += glass * bell((d.y + 0.009) * 228.0) * (0.18 * bell((d.x - 0.26) * 1.79));
	return glow * sunlight_amount() * metering.x;
}

// Coated-element ghosts move along the line through the optical center.
// Small, dispersed caustics are most visible as the lens opens at sunrise.
vec3 lens_reflection(vec2 p) {
	vec2 axis = solar_disc.xy - optical_center;
	vec2 uv = p - optical_center;
	float iris = length(uv + 0.72 * axis);
	float red = length(uv + 0.48 * axis);
	float highlight = sunlight_amount() * smoothstep(0.13, 0.58, length(axis));
	vec3 color = mix(beam, cold, 0.46) * (0.081 * bell(iris * 8.6) + 0.046 * bell((iris - 0.088) * 128.0));
	color += vec3(1.0, 0.45, 0.21) * (0.054 * bell(red * 17.0) + 0.067 * bell((red - 0.04) * 121.0));
	float ghost = length(uv + 0.91 * axis);
	color += vec3(0.45, 0.87, 0.76) * (0.086 * bell(ghost * 48.0) + 0.025 * bell((ghost - 0.025) * 183.0));
	if (flyby) {
		color += beam * (0.14 * bell(length(uv + 0.78 * axis) * 85.0) + 0.056 * bell(length(uv + 1.18 * axis) * 11.0));
	}
	return color * highlight * (flyby ? 1.0 : 0.51);
}
