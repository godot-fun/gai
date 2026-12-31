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
	return normalize(-KEY_LIGHT - 3.5 * tilt);
}

float land(vec2 axis, float distance_from_axis, vec3 incoming, float nz, float height, float index) {
	vec3 front = vec3(axis * distance_from_axis,
		front_center() + sqrt(FRONT_R * FRONT_R - distance_from_axis * distance_from_axis));
	return length(hit_page(through_glass(front, incoming, index), nz, height));
}

// x: caustic radius. y: marginal ray at the exit pupil.
// z: separation of opposite spectral ends. w: width of the ray bundle.
vec4 trace_fan(float u, float nz, float height) {
	vec2 axis = beam_axis();
	float azimuth = 0.57 * u;
	axis = axis * cos(azimuth) + vec2(-axis.y, axis.x) * sin(azimuth);
	float s = clamp(0.899 - 0.074 * u * u + 0.53 * dot(axis, tilt) - 0.016 * u, 0.68, 0.954);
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
	return vec4((warm + cool) * 0.5, marginal, abs(warm - cool), max(left, right) - min(mid, min(left, right)));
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
vec4 focused_light(vec2 n, float r, float aa, float lock) {
	vec2 axis = beam_axis();
	float along = dot(n, axis);
	if (along < 0.84 || aperture < 0.002) {
		return vec4(0.0);
	}
	float u = atan(dot(n, vec2(-axis.y, axis.x)), along) / 0.57;
	vec4 ray = caustic_profile(u);
	float separation = max(0.0, ray.y - ray.x);
	float tail = min(0.085, separation);
	float density = 1.0 / (1.0 + 14.0 * max(ray.w, 0.0) + 3.0 * separation);
	float waist = strip(u + 0.105, 0.29);
	float extent = 1.0 - smoothstep(0.54, 1.0, abs(u));
	float sharp = clamp(0.51 * density + 0.54 * waist + 0.28 * lock - 0.32 * suspension, 0.0, 1.0);
	float d = r - ray.x;
	float width = max(1.25 * aa, mix(0.017, 0.0043, sharp));
	float red = strip(d - ray.z * 0.60, width);
	float blue = strip(d + ray.z * 0.60, width);
	float core = strip(d, width * 0.81);
	float soft = strip(d, width * 3.4);
	// A second pool of unfocused light gathers between the fold and the
	// marginal ray. The source narrows as the diaphragm closes.
	// A fold has a steep inner boundary and a one-sided falloff on
	// the illuminated side. Round the singularity by the source width.
	float spread = smoothstep(-0.22 * width, 1.15 * width, d) * inversesqrt(1.0 + max(d, 0.0) / width);
	float pool = strip(d - 0.32 * tail, 0.020 + tail * 0.54);
	pool *= 0.52 + 1.83 * spread;
	float secondary = strip(d - separation, max(1.35 * aa, 0.78 * width)) * smoothstep(0.002, 0.038, separation);
	float glow = strip(d, 0.064);
	float beam = 0.57 * core + 0.24 * (red + blue) + 0.15 * soft + 0.18 * pool
		+ 0.090 * glow + 0.52 * secondary * strip(u - 0.215, 0.34);
	float strength = (0.36 + 0.40 * waist + 0.36 * density + lock * 0.30) * (1.0 - 0.36 * resting);
	float gate = aperture * smoothstep(0.0, 0.6, aperture - 0.15 * abs(u)) * extent;
	vec3 ice = vec3(0.14, 0.81, 1.0);
	vec3 warm = vec3(1.0, 0.75, 0.39);
	if (light_theme) {
		ice = vec3(0.40, 0.67, 0.98);
		warm = vec3(1.0, 0.81, 0.49);
	}
	// The relative irradiance of the two wavelength samples determines
	// the fringe. Broader spots lose saturation as the colours overlap.
	float tint = 0.38 + 0.51 * (red - blue) + 0.26 * clamp(d / width, -1.0, 1.0);
	vec3 spectrum = mix(ice, warm, clamp(tint + 0.14 * u, 0.0, 1.0));
	spectrum = mix(spectrum, vec3(0.70, 0.77, 1.0), secondary * 0.59);
	vec3 color = mix(spectrum, vec3(1.0, 0.996, 0.975), core * (0.26 + 0.71 * waist));
	return vec4(color, min(0.995, beam * strength * gate));
}

// Contact, penumbra and caustic all move with the height of the same
// housing. Use a low-frequency field to protect lines of type without
// punching a glyph-sized hole through the entire highlight.
vec4 ground(vec2 p, vec2 n, float r, float rear, float aa, vec2 uv, float lock) {
	float height = page_depth();
	float local_gap = height - BARREL_DEPTH - dot(tilt, n);
	float air = clamp((local_gap - 0.39) * 4.7, 0.0, 1.0);
	vec2 cast = -KEY_LIGHT * (0.044 + 0.086 * air) - tilt * 0.21;
	float distance_to_edge = max(0.0, length(p - cast) - 1.0);
	float contact = strip(rear - 1.0, 0.021 + 0.023 * air);
	float penumbra = strip(distance_to_edge, 0.076 + 0.063 * air);
	float shadow = (0.56 - 0.31 * air) * contact + (0.46 - 0.17 * air) * penumbra;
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
	vec4 light = focused_light(n, r, aa, lock);
	light.a *= (1.0 - 0.94 * protection) * (1.0 - smoothstep(1.29, 1.39, r));
	shadow *= (light_theme ? 0.43 : 1.0) * (1.0 - 0.94 * protection);
	shadow *= 1.0 - smoothstep(1.28, 1.405, r);
	vec3 shade = light_theme ? vec3(0.10, 0.16, 0.26) : vec3(0.004, 0.009, 0.019);
	float alpha = shadow * (1.0 - light.a) + light.a;
	return vec4((shade * shadow * (1.0 - light.a) + light.rgb * light.a) / max(0.0001, alpha), alpha);
}
