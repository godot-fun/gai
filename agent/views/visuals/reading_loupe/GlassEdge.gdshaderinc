// The rear chamfer and the black seal are seen through the front face.
// Compress the projected section on the low side, opening it on the high side.
vec3 glass_edge(vec3 image, GlassPath path, vec3 eye, vec2 n, float edge, float rim,
		float nz, float aa, float gleam, float tir, vec3 bounce) {
	float width = max(0.0024, aa * 1.3);
	float key = dot(n, key_axis());
	float lateral = dot(n, CROSS_LIGHT);
	float shoulder = smoothstep(0.895, 0.987, rim);
	float seat = strip(rim - 0.974, max(0.008, 1.75 * aa));
	float back = strip(rim - 0.953, max(0.0037, 1.62 * aa));
	float gasket = strip(edge - 0.996, max(0.0045, 1.68 * aa));
	float lip = strip(edge - 0.986, width);
	float edge_mask = smoothstep(0.888, 0.990, edge);

	// A polished cut sees the underside of the retainer and the broad
	// colour of the page. A second cut reflects the narrow back bevel.
	vec3 origin = studio_origin(to_room(path.front, nz));
	vec3 v = -to_room(eye, nz);
	vec3 inner = to_room(normalize(vec3(-0.43 * n, 1.0)), nz);
	vec3 fitting = polish(v, inner, origin, vec3(0.49, 0.54, 0.61), aa * 6.2 + 0.026);
	vec3 tint = mix(vec3(0.44, 0.88, 0.95), vec3(0.78, 0.735, 0.989), smoothstep(-0.6, 0.60, n.x + 2.1 * tilt.y));
	vec3 metal = expose(fitting + 0.11 * bounce + 0.052 * tint);
	float light = 0.11 + 0.89 * smoothstep(0.17, 1.0, key);
	float side = smoothstep(0.64, 1.0, -key);
	float crown = strip(lateral + 0.36 - 2.0 * dot(tilt, CROSS_LIGHT), 0.205);
	float wash = max(light, 0.82 * side);
	image *= 1.0 - (0.56 * seat + 0.115 * shoulder) * (0.85 + 0.15 * key);
	image = mix(image, metal * tint, edge_mask * (0.19 + 0.34 * tir));
	image *= 1.0 - 0.80 * gasket;
	vec3 fire = (0.33 * tint + 0.67 * SILVER) * back * (0.034 + 0.66 * side + 0.49 * metal);
	fire += tint * (0.049 + 0.29 * wash + 0.19 * crown) * tir * edge_mask;
	fire += mix(tint, KEY_RGB, 0.42) * strip(edge - 0.967, 0.010) * (0.049 + 0.18 * light + 0.28 * crown);
	fire += mix(CARD_RGB, SILVER, 0.53) * strip(lateral - 0.39, 0.19) * side * back;
	fire += KEY_RGB * lip * (0.042 + light * 1.29 + 0.79 * gleam);
	fire += tint * (0.19 * metal + 0.093 * light) * shoulder;
	// At registration a moving highlight sweeps over the upper shoulder.
	float finish = returning ? 0.0 : band(stage, 0.835, 0.935, 0.061);
	float sweep = mix(-0.61, 0.58, smoothstep(0.76, 1.0, stage));
	float glint = strip(lateral - sweep, 0.093) * smoothstep(0.58, 0.93, key);
	fire += KEY_RGB * finish * glint * (0.57 * strip(edge - 0.959, 0.041) + 1.30 * lip);
	return add_light(image, fire * (1.0 - 0.21 * resting));
}
