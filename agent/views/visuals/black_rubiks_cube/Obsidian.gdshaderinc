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

// A few thousandths of a radian of local slope in the final polish.
// This field stays with the tile, independent of the deeper folded bands.
vec2 polish_slope(vec2 p, float edge, float rough) {
	vec2 point = p * 0.149 + slab_offset;
	vec2 wave = vec2(flow(point), flow(point.yx + vec2(0.336, 0.47)));
	vec2 close = vec2(flow(point * 3.25), flow(point.yx * 3.25 - 0.29));
	return (wave + 0.17 * close) * (0.0062 + 0.009 * rough) * smoothstep(0.031, 0.124, edge);
}

// Light travels twice through the stone to reach a buried inclusion and
// return to the eye. A short path near the chamfer admits an amber rim.
vec3 transmission(float path, float thin) {
	vec3 smoke = mix(vec3(13.1, 10.9, 8.6), vec3(6.1, 13.7, 25.4), thin);
	return exp(-smoke * path);
}

vec3 inclusions(vec2 p, vec2 through, vec2 half_plane, vec3 ray, float aa, float edge) {
	mat2 orientation = mat2(slab_direction, vec2(-slab_direction.y, slab_direction.x));
	vec2 v = orientation * (p + through * 0.012);
	vec2 deep = orientation * through * (0.046 + slab_offset.y * 0.016);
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
	vec2 light = orientation * half_plane;
	float glancing = 0.71 * light.y + 0.21 * light.x + 0.53 * ray.z;
	float fan = sin(38.0 * fold + 5.2 * coarse + slab_offset.x * TAU);
	float satin = smoothstep(0.43, 1.0, cos(3.2 * glancing - 2.7 * vein + 4.15 * folds));
	float seam = 1.0 - smoothstep(0.014, 0.084 + aa * 2.5, abs(vein - 0.084 + 0.081 * folds));
	float band = smoothstep(0.63, 1.0, cos(21.0 * inner - 3.8 * coarse));
	float silk_line = smoothstep(0.54, 0.99, fan) * smoothstep(-0.11, 0.12, trace + vein);
	float nacre = (0.054 * seam + 0.067 * silk_line + 0.084 * band) * (0.22 + 0.78 * satin);
	nacre *= 1.0 - smoothstep(0.009, 0.029, aa);
	// Two layers of fine aligned inclusions just below the polish. The
	// deeper sheet is seen through a longer refracted path. As the light
	// crosses a fold only a narrow fan of its fibres returns the key.
	float pitch = 0.42 * light.y - 0.18 * light.x;
	float shallow = 5.7 * (layer + 0.07 * vein) + 1.36 * coarse + 0.48 * small;
	float below = 5.5 * inner + 1.57 * buried + 0.64 * folds;
	float facing = 0.58 * cos(shallow) + pitch + 0.46 * vein;
	float flank = 0.54 * cos(below) + pitch - 0.12 + 0.28 * folds;
	float haze = exp(-15.0 * facing * facing) * (0.35 + 0.65 * cloud);
	float lamella = exp(-97.0 * flank * flank) * (0.21 + 0.79 * thread);
	float threads = max(0.0, 0.6 + trace * 1.07 + 0.28 * lamina);
	float shallow_rim = 1.0 - smoothstep(0.008, 0.035 + aa * 4.0, abs(facing - 0.051 - 0.026 * small));
	float light_path = smoothstep(0.026, 0.091, edge) * (1.0 - smoothstep(0.008, 0.026, aa));
	vec3 silver = mix(vec3(0.43, 0.584, 0.81), vec3(0.765, 0.859, 0.942), satin);
	vec3 layers = silver * (0.075 * haze + 0.069 * shallow_rim * threads * fine);
	layers += mix(silver, gilt, smoothstep(0.02, 0.48, buried + pitch)) * lamella * (0.071 + 0.061 * fine * threads);
	float thin = exp(-max(edge - 0.038, 0.0) * 36.0);
	float secant = sqrt(1.0 + dot(through, through));
	vec3 skin = transmission(0.021 * secant, thin);
	vec3 depth = transmission((0.061 + 0.019 * folds) * secant, thin);
	// The dark gaps between flow bands survive the silver sheen.
	// Irregular, very fine splits in the folded sheet catch light only
	// for a small range of angles and disappear below a pixel in width.
	float fracture = inner + 0.008 * small + 0.016 * folds;
	float q = abs(fract(3.62 * fracture + slab_offset.y + 0.5) - 0.5);
	float seam_width = 0.009 + 4.53 * aa;
	float cut = exp(-q * q / (seam_width * seam_width)) * (0.009 / seam_width);
	float flash = smoothstep(0.012, 0.38, trace + folds) * exp(-38.0 * flank * flank);
	float fleck = 0.48 + 0.52 * smoothstep(-0.113, 0.17, small + 0.25 * lamina);
	vec3 bands = ash * (0.69 * sheen + 0.98 * strata + 0.59 * nacre) * skin;
	bands += (layers * 1.61 + silver * cut * flash * 0.68 * fleck * fine) * light_path * depth;
	float internal = 0.22 + 0.66 * smoothstep(-0.1, 0.74, ray.y - ray.x * 0.52 + 0.89 * folds);
	return bands + vec3(0.187, 0.103, 0.064) * thin * internal * skin;
}

vec3 polished(vec2 p, vec3 eye, vec3 n, vec3 bent, vec3 reflection, vec2 through, float rough, float edge, float aa) {
	vec3 ray = reflect(-eye, bent);
	float cosine = clamp(dot(bent, eye), 0.0, 1.0);
	float fresnel = 0.0413 + 0.9587 * pow(1.0 - cosine, 5.0);
	float grain = (noise_at(floor(p * 997.0)) - 0.5) * (1.0 - smoothstep(0.002, 0.006, aa));
	vec3 h = normalize(eye + normalize(vec3(vec2(-0.64, 0.72) - light_shift, 0.45)));
	vec2 half_plane = vec2(dot(h, tangent_x), dot(h, tangent_y));
	vec3 mineral = inclusions(p, through, half_plane, ray, aa, edge);
	float body = 0.049 + 0.008 * rough + 0.011 * n.y + grain * 0.011;
	vec3 glass = vec3(0.72, 0.854, 1.0) * body + mineral;
	// Compression of the reflected studio exposure leaves the absorption
	// colour intact in the toe, even in the narrow black-flag returns.
	float strength = (0.411 + 0.658 * sqrt(fresnel)) * (1.0 - 0.146 * rough);
	vec3 c = glass * (1.0 - 0.77 * fresnel) * (1.0 - 0.45 * reflection.b) + reflection * strength;
	return c * (0.68 + 0.32 * smoothstep(0.026, 0.079, edge));
}
