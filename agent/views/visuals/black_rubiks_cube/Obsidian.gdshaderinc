// Polished volcanic glass. The colour layers use refracted rays, while
// the two reflected studio strips follow the polished outer surface.
uniform sampler2D flow_map : repeat_enable, filter_linear_mipmap;
varying flat vec2 slab_offset;
varying flat vec2 slab_direction;

// Irregular folds in the glass underneath a polished face. A
// different cut of the same field persists on each tile after a layer turn.
float flow(vec2 p) {
	return texture(flow_map, p).r - 0.5;
}

vec3 inclusions(vec2 p, vec2 through, vec3 ray, float aa, float edge) {
	mat2 orientation = mat2(slab_direction, vec2(-slab_direction.y, slab_direction.x));
	vec2 v = orientation * (p + through * 0.012);
	vec2 deep = orientation * through * 0.071;
	vec2 field = v * vec2(0.088, 0.123) + slab_offset;
	float coarse = flow(field);
	float folds = flow(field * 2.26 + 0.039 * coarse);
	float small = flow(field * 6.3 + 0.022 * folds);
	// One family of folded bands and a diffuse, deeper one. Fine striae
	// vanish in the distance, but the silk sheen survives on small tiles.
	float layer = v.y + 0.315 * coarse + 0.074 * folds + 0.016 * small;
	float vein = flow(vec2(v.x * 0.055, layer * 0.51) + slab_offset);
	float buried = flow(vec2((v.x + deep.x) * 0.12, (layer + deep.y) * 0.35 + 0.086 * coarse));
	float trace = flow(vec2(v.x * 0.14, layer * 2.83) - slab_offset);
	float fine = 1.0 - smoothstep(0.0021, 0.010, aa);
	float lamina = sin((layer + 0.045 * vein) * 383.0 + 1.4 * small);
	float fringe = 0.62 * trace + 0.17 * lamina;
	float thread = smoothstep(0.063, 0.362, vein + 0.32 * folds);
	float cloud = smoothstep(-0.18, 0.42, vein + 0.66 * buried);
	float silk = 0.5 + 0.5 * cos(4.4 * ray.x - 2.2 * ray.y + 2.5 * buried + 4.1 * coarse);
	vec3 ice = vec3(0.54, 0.71, 0.916);
	vec3 gilt = vec3(0.91, 0.59, 0.319);
	vec3 ash = mix(ice, gilt, smoothstep(0.044, 0.36, buried - 0.34 * ray.x - 0.172));
	float sheen = (0.031 * cloud + thread * (0.095 + fine * 0.133 * fringe)) * (0.36 + 0.88 * silk);
	float strata = (0.021 * vein + 0.022 * folds + 0.023 * buried + fine * 0.023 * trace);
	// Silver sheen obsidian. Thin curved layers of inclusions become
	// reflective only at a particular incidence. The inner band lags the
	// face at oblique angles. Keep both bands wider than one fragment.
	float fold = layer + 0.126 * vein + 0.016 * small;
	float inner = layer + deep.y + 0.167 * buried + 0.044 * coarse;
	float glancing = dot(ray.xy, slab_direction) * 0.39 + 0.72 * ray.z;
	float fan = sin(38.0 * fold + 5.2 * coarse + slab_offset.x * TAU);
	float satin = smoothstep(0.43, 1.0, cos(3.2 * glancing - 2.7 * vein + 4.15 * folds));
	float seam = 1.0 - smoothstep(0.014, 0.084 + aa * 2.5, abs(vein - 0.084 + 0.081 * folds));
	float band = smoothstep(0.63, 1.0, cos(21.0 * inner - 3.8 * coarse));
	float silk_line = smoothstep(0.54, 0.99, fan) * smoothstep(-0.11, 0.12, trace + vein);
	float nacre = (0.061 * seam + 0.075 * silk_line + 0.081 * band) * (0.22 + 0.78 * satin);
	nacre *= 1.0 - smoothstep(0.009, 0.029, aa);
	// At the very edge the shallow transmitted path reveals a warm core.
	float translucent = exp(-max(edge - 0.038, 0.0) * 42.0);
	float internal = 0.34 + 0.64 * smoothstep(-0.1, 0.74, ray.y - ray.x * 0.52 + 0.89 * folds);
	return ash * (sheen + strata + nacre) + vec3(0.177, 0.081, 0.035) * translucent * internal;
}

vec3 polished(vec2 p, vec3 eye, vec3 n, vec3 bent, vec3 reflection, vec2 through, float rough, float edge, float aa) {
	vec3 ray = reflect(-eye, bent);
	float cosine = clamp(dot(bent, eye), 0.0, 1.0);
	float grazing = pow(1.0 - cosine, 4.0);
	float grain = (noise_at(floor(p * 997.0)) - 0.5) * (1.0 - smoothstep(0.002, 0.006, aa));
	vec3 mineral = inclusions(p, through, ray, aa, edge);
	float body = 0.048 + 0.011 * rough + 0.012 * n.y + grain * 0.016;
	vec3 glass = vec3(0.71, 0.832, 1.0) * body + mineral;
	float strength = 0.508 + 0.86 * grazing - 0.122 * rough;
	vec3 c = glass * (1.0 - 0.71 * grazing) + reflection * strength;
	return c * (0.68 + 0.32 * smoothstep(0.026, 0.079, edge));
}
