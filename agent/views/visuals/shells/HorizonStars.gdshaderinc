#include "LightBending.gdshaderinc"

// Resolve a far star with an extended blue atmosphere. As the
// camera crosses its line of sight, multiple images stretch into
// arcs. Both images use one fixed direction in the celestial sphere.
vec3 background_sun(vec3 direction, vec3 origin, float size, vec3 tint) {
	float r = length(direction - normalize(origin)) / size;
	float limb = 1.0 - smoothstep(0.68, 1.1, r);
	float outer = 0.49 * exp(-0.33 * r) + 0.078 * exp(-0.081 * r);
	return tint * (outer + 1.16 * limb) + vec3(0.79, 0.93, 1.0) * exp(-r * r * 0.26);
}

vec3 resolved_suns(vec3 sky) {
	vec3 stars = background_sun(sky, vec3(-0.11, -0.177, -1.0), 0.0087, vec3(0.24, 0.58, 1.48));
	// A compact group of distant stars moves past the edge of the
	// shadow during the low orbit. The same map produces their echoes.
	stars += background_sun(sky, vec3(0.257, -0.038, -0.966), 0.0047, vec3(1.31, 0.64, 0.23));
	stars += background_sun(sky, vec3(0.606, -0.057, -0.792), 0.0073, vec3(0.26, 0.58, 1.38));
	stars += background_sun(sky, vec3(0.616, -0.036, -0.782), 0.0026, vec3(0.45, 0.87, 1.16));
	stars += background_sun(sky, vec3(0.965, -0.068, -0.251), 0.0061, vec3(1.21, 0.61, 0.18));
	stars += background_sun(sky, vec3(0.926, -0.096, 0.365), 0.0091, vec3(0.24, 0.79, 1.47));
	stars += background_sun(sky, vec3(-0.86243, -0.488, -0.04915), 0.0126, vec3(0.18, 1.01, 1.23));
	return stars;
}

vec3 bent_starlight(vec3 sight, float focal) {
	LightRay path = trace_light(sight);
	float pixel = horizon_path.y / render_size.y;
	float visible = escape_fraction(path, 0.71 * pixel);
	vec3 sky = mix(source_direction(path), sight, smoothstep(0.65 * MAX_IMPACT, MAX_IMPACT, path.impact));
	vec3 dx = dFdx(sky);
	vec3 dy = dFdy(sky);
	if (visible <= 0.0) {
		return vec3(0.0);
	}
	// A star is magnified along the arc, but compressed across it.
	// Filter along the larger derivative of the optical map.
	vec3 axis = dot(dx, dx) > dot(dy, dy) ? dx : dy;
	float scale = length(axis) * render_size.y * focal;
	float blur = smoothstep(0.0, 0.18, path.impact - CRITICAL_IMPACT);
	vec3 stars = stellar_sky(sky, focal);
	if (scale > 1.08) {
		vec3 a = stellar_sky(normalize(sky - 0.33 * axis), focal);
		vec3 b = stellar_sky(normalize(sky + 0.33 * axis), focal);
		stars = mix(stars, (a + b) * 0.5, 0.62 * smoothstep(1.08, 1.9, scale));
	}
	stars *= (0.039 + 1.67 * blur) * (1.0 - smoothstep(5.0, 32.0, scale));
	return (stars + resolved_suns(sky)) * visible;
}
