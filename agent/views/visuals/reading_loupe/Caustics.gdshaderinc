// The softbox spans a fan of incident angles. Find the fold where rays
// from neighbouring points converge on the page, once per meridian per
// quad vertex. This keeps the ray bundle out of the per-pixel hot path.
varying vec4 fan_left;
varying vec4 fan_mid_left;
varying vec4 fan_center;
varying vec4 fan_mid_right;
varying vec4 fan_right;

vec2 beam_axis() {
	// As the glass leans, a different part of the long source clears the lip.
	return normalize(-key_axis() - 3.5 * tilt);
}

float land(vec2 axis, float distance_from_axis, vec3 incoming, float nz, float height, float index) {
	vec3 front = vec3(axis * distance_from_axis,
		front_center() + sqrt(FRONT_R * FRONT_R - distance_from_axis * distance_from_axis));
	return length(hit_page(through_glass(front, incoming, index), nz, height));
}

// x: caustic radius. y: marginal ray at the exit pupil.
// z: spectral separation. w: image of the opposite edge of the strip.
vec4 trace_fan(float u, float nz, float height) {
	vec2 axis = beam_axis();
	float azimuth = 0.57 * u;
	axis = axis * cos(azimuth) + vec2(-axis.y, axis.x) * sin(azimuth);
	float source = length(normalize(strip_point() - studio_origin(vec3(0.0))).xy);
	float s = clamp(source - 0.074 * u * u + 0.53 * dot(axis, tilt) - 0.016 * u, 0.68, 0.954);
	vec3 incoming = to_lens(vec3(axis * s, -sqrt(1.0 - s * s)), nz);
	// At a grazing angle the front cap hides part of its own aperture.
	// Bound the ray fan by the tangent before fitting the fold.
	float tangent = -FRONT_R * incoming.z / length(vec2(dot(incoming.xy, axis), incoming.z));
	float limit = min(0.78, 0.98 * tangent);
	float step_r = min(0.20, 0.32 * limit);
	float center_r = min(0.39, limit - step_r);
	float left = land(axis, center_r - step_r, incoming, nz, height, IOR);
	float mid = land(axis, center_r, incoming, nz, height, IOR);
	float right = land(axis, center_r + step_r, incoming, nz, height, IOR);
	// Local quadratic minimum of landing radius as a function of pupil radius.
	float curvature = left + right - 2.0 * mid;
	float pupil = center_r + step_r * clamp(0.5 * (left - right) / max(curvature, 0.001), -1.0, 1.0);
	float warm = land(axis, pupil, incoming, nz, height, IOR - 0.006);
	float cool = land(axis, pupil, incoming, nz, height, IOR + 0.006);
	float marginal = land(axis, limit, incoming, nz, height, IOR);
	// Project the other side of the finite strip through the same pupil.
	// This branch runs into the fold where the two images merge.
	float outer = s - 0.029 * smoothstep(-0.73, 0.63, u + 1.8 * dot(tilt, CROSS_LIGHT));
	vec3 line = to_lens(vec3(axis * outer, -sqrt(1.0 - outer * outer)), nz);
	float edge = land(axis, pupil, line, nz, height, IOR);
	return vec4((warm + cool) * 0.5, marginal, abs(warm - cool), edge);
}

// Two cubic spans on each side of the central ray. Shared tangents keep
// the moving highlight smooth across the boundaries between samples.
vec4 fan_section(vec4 a, vec4 b, vec4 c, vec4 d, float t) {
	return b + 0.5 * t * ((c - a) + t * ((2.0 * a - 5.0 * b + 4.0 * c - d)
		+ t * (3.0 * (b - c) + d - a)));
}

vec4 caustic_profile(float u) {
	if (u < -0.5) {
		return fan_section(2.0 * fan_left - fan_mid_left, fan_left, fan_mid_left, fan_center, 2.0 * u + 2.0);
	}
	if (u < 0.0) {
		return fan_section(fan_left, fan_mid_left, fan_center, fan_mid_right, 2.0 * u + 1.0);
	}
	if (u < 0.5) {
		return fan_section(fan_mid_left, fan_center, fan_mid_right, fan_right, 2.0 * u);
	}
	return fan_section(fan_center, fan_mid_right, fan_right, 2.0 * fan_right - fan_mid_right, 2.0 * u - 1.0);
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
	vec4 ray = caustic_profile(u);
	float separation = max(0.0, ray.y - ray.x);
	float split = max(0.0, ray.x - ray.w);
	float density = 1.0 / (1.0 + 6.5 * separation + 5.0 * split);
	float lateral = dot(tilt, CROSS_LIGHT);
	float center = -0.106 - 1.56 * lateral - 0.062 * suspension;
	float waist = strip(u - center, 0.215);
	float extent = 1.0 - smoothstep(0.41, 0.995, abs(u));
	float sharp = clamp(0.50 * density + 0.63 * waist + 0.31 * lock - 0.23 * suspension, 0.0, 1.0);
	float d = r - ray.x;
	float width = max(1.22 * aa, mix(0.014, 0.00385, sharp));
	float red = strip(d - ray.z * 0.58, width);
	float blue = strip(d + ray.z * 0.58, width);
	float core = strip(d, width * 0.85);
	float soft = strip(d, width * 3.4);

	// One-sided falloff into the pool of light behind the fold.
	float spread = smoothstep(-0.22 * width, 1.15 * width, d) * inversesqrt(1.0 + max(d, 0.0) / width);
	float tail = min(0.08, separation);
	float pool = strip(d - 0.32 * tail, 0.018 + tail * 0.57) * (0.48 + 2.23 * spread);
	float thin = max(aa * 1.32, 0.0044 + 0.0026 * suspension);
	float fork = strip(d + split, thin) * smoothstep(0.001, 0.012, split) * strip(u - 0.135 + lateral, 0.364);
	float marginal = strip(d - separation, thin + 0.003) * smoothstep(0.004, 0.047, separation);
	marginal *= strip(u + 0.25 + lateral * 1.83, 0.275);
	float banding = 0.59 + 0.41 * waist - 0.20 * strip(u - center - 0.43, 0.13);
	float beam = (0.62 * core + 0.19 * (red + blue) + 0.16 * soft + 0.145 * pool) * banding;
	beam += 0.078 * strip(d, 0.068) + 0.44 * fork + 0.28 * marginal;
	float strength = (0.41 + 0.36 * waist + 0.416 * density + lock * 0.21) * (1.0 - 0.27 * resting);
	float gate = aperture * smoothstep(0.0, 0.6, aperture - 0.15 * abs(u)) * extent;
	// The paper just inside the fold receives less light than its neighbour.
	loss = gate * strip(d + 0.024, 0.054 + 0.35 * split);

	// White core with spectral colour only at a resolved wavelength split.
	float purity = smoothstep(0.22, 1.94, ray.z / width);
	float hue = clamp(0.46 + 0.47 * (red - blue) + 0.31 * clamp(d / width, -1.0, 1.0), 0.0, 1.0);
	vec3 cold = mix(RIM_RGB, vec3(0.17, 0.82, 1.0), purity);
	vec3 warm = mix(CARD_RGB, vec3(1.0, 0.725, 0.31), purity);
	vec3 spectrum = mix(cold, warm, hue);
	spectrum = mix(spectrum, KEY_RGB, 0.58 * fork);
	spectrum = mix(spectrum, CARD_RGB, 0.77 * marginal);
	vec3 light = mix(spectrum, vec3(1.0, 0.992, 0.965), core * (0.34 + 0.64 * waist));
	return vec4(light, min(0.996, beam * strength * gate));
}

// Contact, penumbra and caustic all move with the height of the same
// housing. Use a low-frequency field to protect lines of type without
// punching a glyph-sized hole through the entire highlight.
vec4 ground(vec2 p, vec2 n, float r, float rear, float aa, vec2 uv, float lock) {
	float height = page_depth();
	float local_gap = height - BARREL_DEPTH - dot(tilt, n);
	float air = clamp((local_gap - 0.39) * 4.7, 0.0, 1.0);
	vec2 cast = -key_axis() * (0.044 + 0.086 * air) - tilt * 0.21;
	float distance_to_edge = max(0.0, length(p - cast) - 1.0);
	float contact = strip(rear - 1.0, 0.021 + 0.023 * air);
	float penumbra = strip(distance_to_edge, 0.076 + 0.063 * air);
	float ambient = strip(rear - 1.0, 0.165 + 0.038 * air);
	float shadow = (0.63 - 0.40 * air) * contact + (0.40 - 0.19 * air) * penumbra + 0.095 * ambient;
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
