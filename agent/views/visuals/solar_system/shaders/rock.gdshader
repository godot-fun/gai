shader_type spatial;
render_mode unshaded, shadows_disabled;

uniform sampler2D field : repeat_enable, filter_linear_mipmap;
uniform bool ice = false;
uniform vec3 host;
uniform float host_radius;
uniform float seconds;
uniform float approach = 1.0;

varying vec3 stone;
varying vec3 seed;
varying float penumbra;
varying float cavity;

void vertex() {
	seed = INSTANCE_CUSTOM.rgb;
	stone = NORMAL;
	vec3 p = stone * (3.1 + 2.4 * seed.x) + seed * 13.0;
	float facets = sin(p.x + 0.7 * p.z) * cos(p.y - 0.5 * p.x) * sin(p.z + 0.9 * p.y);
	float rough = sin(dot(p, vec3(2.0, -1.8, 1.3))) * cos(dot(p, vec3(0.35, 2.4, 2.1)));
	float relief = 0.19 * facets + 0.096 * rough + 0.060 * sin(p.x + 3.3 * p.y);
	VERTEX *= 0.90 + relief;
	cavity = smoothstep(-0.18, 0.08, relief);
	float phase = seconds * (0.085 + 0.39 * seed.z) + TAU * seed.y;
	mat2 spin = mat2(vec2(cos(phase), sin(phase)), vec2(-sin(phase), cos(phase)));
	VERTEX.xz = spin * VERTEX.xz;
	NORMAL.xz = spin * NORMAL.xz;
	vec3 center = MODEL_MATRIX[3].xyz;
	float radius = length(MODEL_MATRIX[0].xyz);
	// Keep the lens clear of fragments if a session stops in the middle of the gap.
	float range = distance(CAMERA_POSITION_WORLD, center);
	float resolve = ice ? 1.0 - smoothstep(0.28, 1.58, range) : 1.0 - smoothstep(6.5, 12.5, range);
	VERTEX *= approach * resolve * smoothstep(radius * 1.25 + 0.004, radius * 1.75 + 0.016, range);
	penumbra = 1.0;
	if (ice) {
		vec3 offset = center - host;
		vec3 sunlight = normalize(-center);
		float clearance = length(offset + sunlight * max(0.0, -dot(sunlight, offset)));
		penumbra = smoothstep(host_radius * 0.83, host_radius * 1.12, clearance);
	}
}

float granite(vec3 p, vec3 weight) {
	return dot(weight, vec3(texture(field, p.yz).r, texture(field, p.xz).r, texture(field, p.xy).r));
}

void fragment() {
	vec3 p = normalize(stone);
	vec3 weights = p * p;
	float ridges = granite(p * 0.53 + seed, weights);
	float grit = granite(p * 2.94 + seed + 0.21 * ridges, weights);
	float flecks = granite(p * 10.5 + seed, weights);
	float crust = 0.53 * ridges + 0.33 * grit + 0.17 * flecks;
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 face = normalize(cross(dx, dy));
	if (dot(face, VIEW) < 0.0) {
		face = -face;
	}
	vec3 n = normalize(mix(normalize(NORMAL), face, ice ? 0.64 : 0.48));
	// Perturb fine detail on the actual face, never the silhouette.
	vec2 slope = vec2(dFdx(crust), dFdy(crust));
	vec3 tangent = normalize(dx) * slope.x + normalize(dy) * slope.y;
	n = normalize(n - tangent * (ice ? 1.12 : 1.83));
	vec3 sun = normalize(VIEW_MATRIX[3].xyz - VERTEX);
	float day = max(0.0, dot(n, sun));
	float edge = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 3.0);
	vec3 mineral = mix(vec3(0.34, 0.36, 0.41), vec3(0.67, 0.55, 0.45), seed.x);
	vec3 ambient = vec3(0.11, 0.14, 0.21);
	vec3 sunlight = vec3(1.39, 1.16, 0.98);
	float occlusion = 0.58 + 0.42 * cavity;
	float relief = smoothstep(0.135, 0.83, crust);
	float spec = pow(max(dot(n, normalize(sun + VIEW)), 0.0), ice ? 27.0 : 10.0);
	if (ice) {
		mineral = mix(vec3(0.26, 0.44, 0.62), vec3(0.80, 0.84, 0.87), seed.y);
		sunlight = vec3(1.07, 1.00, 0.91);
		// A cool diffuse core, a little transmitted light, and warm Saturn-shine.
		ambient += vec3(0.12, 0.13, 0.16) + vec3(0.080, 0.058, 0.038) * max(0.0, -dot(n, sun));
		ambient += vec3(0.065, 0.22, 0.34) * edge;
	}
	vec3 lit = mineral * (ambient + sunlight * penumbra * pow(day, 0.68));
	lit *= (0.29 + 1.18 * relief) * occlusion;
	lit += penumbra * (spec * (ice ? 0.83 : 0.08) + edge * (0.04 + 0.21 * day)) * sunlight;
	// Keep texture in sunward ice even when flying directly along the light.
	vec3 hot = max(lit - 0.61, vec3(0.0));
	ALBEDO = min(lit, vec3(0.61)) + 0.39 * (1.0 - exp(-hot / 0.39));
}
