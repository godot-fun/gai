// The crown, ground edge, and rear chamfer are at different depths.
// Keep the polished seat visible through the shoulder without painting
// a coloured line over it. All colour comes from the studio and coatings.
vec3 glass_edge(vec3 image, GlassPath path, vec3 eye, vec2 n, float edge, float rim,
		float nz, float aa, float gleam, float tir, vec3 bounce, vec3 tint) {
	float key = dot(n, key_axis());
	float lateral = dot(n, CROSS_LIGHT);
	float edge_mask = smoothstep(0.889, 0.992, edge);
	float back = strip(rim - 0.963, max(0.0031, 1.39 * aa));
	float ring = strip(rim - 0.973, max(0.0065, 1.33 * aa));
	float lip = strip(edge - 0.991, max(0.0021, aa * 1.29));
	float gasket = smoothstep(0.991 - aa, 1.004 + aa, edge);
	vec3 origin = studio_origin(to_room(path.front, nz));
	vec3 view_dir = -to_room(eye, nz);
	vec3 inward = to_room(normalize(vec3(-0.43 * n, 1.0)), nz);
	vec3 reflected = polish(view_dir, inward, origin, vec3(0.56, 0.59, 0.64), aa * 4.45 + 0.018);
	vec3 fitting = expose(reflected + 0.08 * bounce);
	float sun = smoothstep(0.31, 1.0, key);
	float card = smoothstep(0.62, 0.995, -key);
	float weight = 0.19 + 0.76 * max(sun, card);
	float zenith = strip(lateral + 0.26 - 1.68 * dot(tilt, CROSS_LIGHT), 0.24) * sun;
	float base = strip(lateral - 0.21 - dot(tilt, CROSS_LIGHT), 0.32) * card;
	float wall_depth = rim - edge;
	float bevel = strip(edge - 0.969, 0.0077 + aa + abs(wall_depth) * 0.26);
	float depth = strip(rim - 0.957, 0.026 + 1.35 * aa);
	float skylight = 0.16 * weight + 0.16 * zenith + 0.092 * base;
	vec3 interior = mix(RIM_RGB, KEY_RGB, 0.67 * card) * mix(tint, SILVER, 0.58);
	vec3 sky = mix(interior, vec3(0.61, 0.89, 0.97), 0.42 * sun);
	image *= 1.0 - 0.32 * strip(rim - 0.932, 0.025) * (1.0 - sun);
	image = mix(image, sky * (fitting * 0.55 + 0.37), bevel * (0.21 + 0.23 * sun));
	image += depth * (0.013 + 0.28 * skylight) * interior;
	// The weak colour in an individual return becomes more pronounced
	// after two reflections. Vary it with the local angle at both faces.
	vec3 twice = tint * tint;
	vec3 veil = mix(vec3(1.0), twice, 0.30);
	image *= 1.0 - (0.66 - 0.23 * card) * ring;
	image = mix(image, fitting * veil, edge_mask * (0.087 + 0.32 * tir));
	vec3 fire = (0.036 + 0.236 * card + 0.32 * fitting) * back * veil;
	fire += KEY_RGB * lip * (0.045 + 0.49 * sun + 0.35 * gleam);
	fire += veil * (0.035 + 0.096 * weight) * tir * edge_mask;
	fire += (0.038 + 0.24 * sun + 0.14 * zenith + 0.16 * base) * veil * strip(edge - 0.948, 0.0022 + aa);
	fire += sky * (skylight * (0.98 * bevel + 0.32 * depth) + 0.22 * zenith * ring);
	// A narrow internal image of the diffuser rail under the crown.
	float window = strip(lateral - 1.87 * dot(tilt, CROSS_LIGHT), 0.55);
	float hook = strip(lateral + 0.38 - 2.8 * dot(tilt, CROSS_LIGHT), 0.113);
	float inner = strip(edge - 0.954 + 0.37 * wall_depth, max(0.0024, aa * 1.39));
	fire += mix(twice, tint, 0.36) * (0.065 + 0.114 * window) * depth * (0.28 + 0.56 * weight);
	fire += mix(veil, KEY_RGB, 0.34) * sun * (0.19 * window + 0.51 * hook) * inner;
	float finish = returning ? 0.0 : band(stage, 0.835, 0.935, 0.061);
	float sweep = mix(-0.61, 0.58, smoothstep(0.76, 1.0, stage));
	float glint = strip(lateral - sweep, 0.075) * smoothstep(0.64, 0.95, key);
	fire += KEY_RGB * finish * glint * (0.32 * strip(edge - 0.95, 0.033) + 1.12 * lip);
	return add_light(image, fire * (1.0 - 0.22 * resting)) * (1.0 - 0.90 * gasket);
}
