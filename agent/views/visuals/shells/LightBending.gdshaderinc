// Schwarzschild rays are planar. The radial and tangent vectors span
// the plane of this pixel's geodesic. Angles increase from the observer
// towards the light source. The texture is shared by the disk and sky.
uniform sampler2D light_paths : repeat_disable, filter_linear;
const float CRITICAL_IMPACT = 2.59807621135;
const float MAX_IMPACT = 80.0 * CRITICAL_IMPACT;

struct LightRay {
	vec3 radial;
	vec3 tangent;
	float impact;
	float column;
	float start;
	float sweep;
};

float path_column(float impact) {
	float x = impact / CRITICAL_IMPACT - 1.0;
	float extent = x < 0.0 ? 1.0 : 79.0;
	float s = sign(x) * log(1.0 + 1024.0 * abs(x)) / log(1.0 + 1024.0 * extent);
	float width = float(textureSize(light_paths, 0).x);
	return 0.5 + 0.5 * s * (1.0 - 1.0 / width);
}

// A finite observer skips the first part of the ray from infinity.
// Four-point Gauss–Legendre quadrature with u = (2x - x²)/r puts
// more samples near the turning point of tangential rays.
float observer_sweep(float ratio, float inverse_radius) {
	vec4 x = vec4(0.06943184, 0.33000948, 0.66999052, 0.93056816);
	vec4 w = vec4(0.17392742, 0.32607258, 0.32607258, 0.17392742);
	vec4 u = x * (2.0 - x);
	vec4 q = ratio * u;
	vec4 v = inversesqrt(max(vec4(0.00001), 1.0 - q * q * (1.0 - u * inverse_radius)));
	return 2.0 * ratio * dot(w * (1.0 - x), v);
}

LightRay ray_at_impact(vec3 radial, vec3 tangent, float impact) {
	float column = path_column(impact);
	float start = observer_sweep(impact / horizon_path.y, 1.0 / horizon_path.y);
	float sweep = textureLod(light_paths, vec2(column, 0.0), 0.0).r - start;
	return LightRay(radial, tangent, impact, column, start, sweep);
}

LightRay trace_light(vec3 sight) {
	vec3 radial = normalize(eye_position());
	vec3 orthogonal = sight - radial * dot(sight, radial);
	float sine = max(0.000001, length(orthogonal));
	vec3 tangent = orthogonal / sine;
	float distance_to_hole = horizon_path.y;
	float ratio = sine * inversesqrt(1.0 - 1.0 / distance_to_hole);
	float impact = ratio * distance_to_hole;
	return ray_at_impact(radial, tangent, impact);
}

// The row stores q = b/r. Past the horizon or beyond the emitting
// region, these samples naturally fall outside the radial disk mask.
float orbit_radius(LightRay path, float angle) {
	float height = float(textureSize(light_paths, 0).y);
	float row = (1.5 + (height - 2.0) * ((angle + path.start) / (2.0 * TAU))) / height;
	float q = textureLod(light_paths, vec2(path.column, row), 0.0).r;
	return path.impact / max(q, 0.00001);
}

vec3 source_direction(LightRay path) {
	return path.radial * cos(path.sweep) + path.tangent * sin(path.sweep);
}

float escape_fraction(LightRay path, float footprint) {
	return smoothstep(-footprint, footprint, path.impact - CRITICAL_IMPACT);
}
