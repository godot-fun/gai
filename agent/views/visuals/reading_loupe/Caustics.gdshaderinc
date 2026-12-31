// The raking strip illuminates nine meridians. Intersect the two
// surfaces at each pupil sample once per vertex. The fragment program
// reconstructs the continuous caustic envelope from those shared rays.
varying vec4 fan[9];
varying vec3 flux[3];

vec2 beam_axis() {
	return normalize(-key_axis() - 3.5 * tilt);
}

vec2 land(vec2 xy, vec3 incoming, float nz, float height, float index) {
	vec3 front = vec3(xy, front_center() + sqrt(FRONT_R * FRONT_R - dot(xy, xy)));
	return hit_page(through_glass(front, incoming, index), nz, height);
}

// Local irradiance follows the projected area of a small patch. Limit
// the gain at a fold by the angular size of the source. Integrate both
// sides separately, otherwise opposite orientations cancel at a cusp.
float ray_density(vec2 center, vec2 axis, vec2 tangent, vec3 incoming, float nz, float height) {
	float span = 0.038;
	vec2 p = land(center, incoming, nz, height, IOR);
	vec2 a = land(center - axis * span, incoming, nz, height, IOR);
	vec2 b = land(center + axis * span, incoming, nz, height, IOR);
	vec2 across = land(center + tangent * span, incoming, nz, height, IOR)
		- land(center - tangent * span, incoming, nz, height, IOR);
	vec2 normal = vec2(-across.y, across.x);
	float area = abs(dot(normal, p - a)) + abs(dot(normal, b - p));
	float jacobian = area / (4.0 * span * span);
	return inversesqrt(1.0 + 23.0 * jacobian);
}

// Radius at the fold, marginal ray, spectral spread and second source lip.
vec4 trace_fan(float u, float nz, float height, out float density) {
	vec2 axis = beam_axis();
	float azimuth = 0.57 * u;
	axis = axis * cos(azimuth) + vec2(-axis.y, axis.x) * sin(azimuth);
	vec2 tangent = vec2(-axis.y, axis.x);
	float source = length(normalize(strip_point() - studio_origin(vec3(0.0))).xy);
	float s = clamp(source - 0.069 * u * u + 0.53 * dot(axis, tilt) - 0.018 * u, 0.68, 0.954);
	vec3 incoming = to_lens(vec3(axis * s, -sqrt(1.0 - s * s)), nz);
	float slope = -FRONT_R * incoming.z / length(vec2(dot(incoming.xy, axis), incoming.z));
	float limit = min(0.78, 0.98 * slope);
	float step_r = min(0.20, 0.32 * limit);
	float center_r = min(0.39, limit - step_r);
	// Fit the stationary point of the landing radius in the pupil.
	float left = length(land(axis * (center_r - step_r), incoming, nz, height, IOR));
	float mid = length(land(axis * center_r, incoming, nz, height, IOR));
	float right = length(land(axis * (center_r + step_r), incoming, nz, height, IOR));
	float curve = left + right - 2.0 * mid;
	float pupil = center_r + step_r * clamp(0.5 * (left - right) / max(curve, 0.001), -1.0, 1.0);
	vec2 center = axis * pupil;
	density = ray_density(center, axis, tangent, incoming, nz, height);
	float warm = length(land(center, incoming, nz, height, IOR - 0.005));
	float cool = length(land(center, incoming, nz, height, IOR + 0.007));
	float marginal = length(land(axis * limit, incoming, nz, height, IOR));
	// The envelope of the other lip crosses the main branch as the
	// moving cell changes its distance to the page.
	float crossing = u + 1.8 * dot(tilt, CROSS_LIGHT) - 3.8 * cell_extension();
	float outer = s - 0.041 * (smoothstep(-0.67, 0.56, crossing) - 0.346);
	vec3 line = to_lens(vec3(axis * outer, -sqrt(1.0 - outer * outer)), nz);
	float edge = length(land(center, line, nz, height, IOR));
	return vec4((warm + cool) * 0.5, marginal, abs(warm - cool), edge);
}

float intensity_at(int index) {
	return flux[index / 3][index % 3];
}

vec4 caustic_profile(float u, out float density) {
	float k = clamp(u * 4.0 + 4.0, 0.0, 8.0);
	int i = min(int(k), 7);
	float t = k - float(i);
	vec4 a = fan[max(i - 1, 0)];
	vec4 b = fan[i];
	vec4 c = fan[i + 1];
	vec4 d = fan[min(i + 2, 8)];
	density = mix(intensity_at(i), intensity_at(i + 1), smoothstep(0.0, 1.0, t));
	return b + 0.5 * t * ((c - a) + t * ((2.0 * a - 5.0 * b + 4.0 * c - d)
		+ t * (3.0 * (b - c) + d - a)));
}

// RGB is the color of the light hitting the surface. Alpha is its coverage.
vec4 focused_light(vec2 n, float r, float aa, float lock, out float loss) {
	vec2 axis = beam_axis();
	float along = dot(n, axis);
	loss = 0.0;
	if (along < 0.84 || aperture < 0.002) {
		return vec4(0.0);
	}
	float u = atan(dot(n, vec2(-axis.y, axis.x)), along) / 0.57;
	float density;
	vec4 ray = caustic_profile(u, density);
	float separation = max(0.0, ray.y - ray.x);
	float split = ray.x - ray.w;
	float lateral = dot(tilt, CROSS_LIGHT);
	float center = -0.13 - 1.55 * lateral - 0.056 * suspension + 1.67 * cell_extension();
	float waist = strip(u - center, 0.149);
	float extent = 1.0 - smoothstep(0.30, 0.985, abs(u));
	float sharp = clamp(0.63 * density + 0.62 * waist + 0.21 * lock - 0.21 * suspension, 0.0, 1.0);
	float d = r - ray.x;
	float width = max(1.4 * aa, mix(0.016, 0.0034, sharp));
	float red = strip(d - ray.z * 0.52, width);
	float blue = strip(d + ray.z * 0.52, width);
	float core = strip(d, width * 0.94);
	float soft = strip(d, width * 3.2);
	// A sharp, nearly white cusp opens into a diffuse one-sided fan.
	float spread = smoothstep(-0.32 * width, 1.25 * width, d) * inversesqrt(1.0 + max(d, 0.0) / width);
	float tail = min(0.075, separation);
	float pool = strip(d - 0.32 * tail, 0.018 + tail * 0.66) * (0.38 + 2.65 * spread);
	float thin = max(aa * 1.28, 0.0037 + 0.0024 * suspension);
	float fork = strip(d + split, thin + 0.10 * abs(split)) * strip(u - 0.105 + lateral, 0.329);
	float marginal = strip(d - separation, thin + 0.002) * smoothstep(0.003, 0.035, separation);
	marginal *= strip(u + 0.28 + lateral * 1.56, 0.29);
	float scallop = strip(u - center - 0.31, 0.135);
	float envelope = (0.49 + 0.55 * waist - 0.28 * scallop) * (0.28 + 1.07 * density);
	float beam = (0.75 * core + 0.112 * (red + blue) + 0.12 * soft + 0.18 * pool) * envelope;
	beam += 0.048 * strip(d, 0.071) + 0.61 * fork + 0.39 * marginal;
	float strength = (0.51 + 0.29 * waist + 0.382 * density + 0.19 * lock) * (1.0 - 0.23 * resting);
	float gate = aperture * smoothstep(0.0, 0.57, aperture - 0.16 * abs(u)) * extent;
	loss = gate * strip(d + 0.029, 0.055 + 0.44 * abs(split));
	float purity = smoothstep(0.32, 1.97, ray.z / width);
	float hue = clamp(0.48 + 0.47 * (red - blue) + 0.36 * clamp(d / width, -1.0, 1.0), 0.0, 1.0);
	vec3 cold = mix(RIM_RGB, vec3(0.21, 0.80, 1.0), purity);
	vec3 warm = mix(CARD_RGB, vec3(1.0, 0.71, 0.35), purity);
	vec3 spectrum = mix(cold, warm, hue);
	spectrum = mix(spectrum, KEY_RGB, 0.74 * fork);
	spectrum = mix(spectrum, CARD_RGB, 0.77 * marginal);
	vec3 light = mix(spectrum, vec3(1.0, 0.992, 0.965), core * (0.54 + 0.436 * waist));
	// Use a highlight shoulder so detail survives an overlap of branches.
	float energy = beam * strength;
	float peak = max(0.0, energy - 0.69);
	return vec4(light, (energy - peak + peak / (1.0 + peak / 0.31)) * gate);
}

// Contact, penumbra and caustic all move with the height of the same
// housing. Use a low-frequency field to protect lines of type without
// punching a glyph-sized hole through the entire highlight.
vec4 ground(vec2 p, vec2 n, float r, float rear, float aa, vec2 uv, float lock) {
	float height = barrel_height();
	float local_gap = height - BARREL_DEPTH - dot(tilt, n);
	float air = smoothstep(0.42, 0.76, local_gap);
	// Project the case separately for the softbox and the strip light.
	// A low edge has a tighter shadow and greater ambient occlusion.
	vec2 key = -key_axis();
	vec2 side = normalize(studio_origin(vec3(0.0)).xy - lamp_point(SIDE_PANEL).xy);
	vec2 pivot = p + tilt * BARREL_DEPTH;
	float penumbra = max(0.0, length(pivot - key * (0.079 + 0.067 * air)) - 0.978);
	float fill = abs(length(pivot - side * (0.047 + 0.08 * air)) - 1.0);
	float shadow = strip(penumbra, 0.066 + 0.082 * air) * (0.38 - 0.18 * air);
	shadow += strip(fill, 0.029 + 0.075 * air) * (0.104 - 0.051 * air);
	float contact = strip(rear - 1.0, 0.012 + 0.027 * air);
	shadow += (0.49 - 0.31 * air) * contact + 0.105 * strip(rear - 1.0, 0.10 + 0.09 * air);
	vec4 page = protected_ui(uv);
	vec3 average = textureLod(ui, uv, 3.1).rgb;
	float contrast = visual_peak(abs(average - paper.rgb));
	float ink = smoothstep(0.036, 0.35, visual_peak(abs(page.rgb - average)));
	// The dark side of a white stroke (or the light side of a dark
	// stroke) is still paper. Keep the caustic visible up to that boundary.
	float foreground = visual_peak(abs(page.rgb - paper.rgb));
	ink *= 0.16 + 0.84 * smoothstep(-0.05, 0.085, foreground - contrast);
	float occupied = smoothstep(0.065, 0.42, contrast);
	float protection = max(ink, 0.47 * occupied + 0.14 * page.a);
	float loss;
	vec4 light = focused_light(n, r, aa, lock, loss);
	float mask = (1.0 - 0.94 * protection) * (1.0 - smoothstep(1.29, 1.398, r));
	shadow = (shadow * (light_theme ? 0.396 : 0.94) + 0.115 * loss) * mask;
	shadow = clamp(shadow, 0.0, 1.0);
	light.a *= mask;
	// Tint reflected illumination by the local diffuse surface without
	// feeding letters into the image. Preserve the background under alpha.
	vec3 shade = light_theme ? vec3(0.132, 0.168, 0.212) : vec3(0.006, 0.010, 0.015);
	vec3 tint = average / max(0.10, visual_peak(average));
	vec3 tint_light = light.rgb * mix(vec3(1.0), tint, 0.154);
	vec3 unlit = mix(page.rgb, shade, shadow);
	vec3 reflected = unlit + (1.0 - unlit) * tint_light;
	// On bright surfaces keep the spectral shoulders of the penumbra.
	reflected *= 1.0 - 0.33 * (1.0 - tint_light) * unlit;
	float alpha = shadow * (1.0 - light.a) + light.a;
	return vec4((shade * shadow * (1.0 - light.a) + reflected * light.a) / max(0.0001, alpha), alpha);
}
