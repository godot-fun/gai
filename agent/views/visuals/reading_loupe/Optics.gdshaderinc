// A soft pool of light on one typeset line. The source rectangle follows
// the same sampling transform as the glyphs and stays off the curved edge.
vec3 reading_light(vec3 text, vec2 uv, float edge) {
	float energy = (0.82 * smoothstep(0.03, 0.46, thinking) + 0.18 * activity) * (1.0 - tool_light) * (1.0 - guidance);
	if (reading_line.w <= 0.0 || energy < 0.002 || edge > 0.89) {
		return text;
	}
	vec2 line = (uv - reading_line.xy) / reading_line.zw;
	float light = strip(line.y - 0.43, 0.43) * band(line.x, 0.0, 1.0, 0.13);
	float lead = (uv.x - reading_line.x) / reading_line.w * radius_uv.y / radius_uv.x;
	light += 0.44 * strip(line.y - 0.43, 0.31) * strip(lead, 0.29);
	light *= energy * smoothstep(0.68, 0.89, stage) * (1.0 - smoothstep(0.63, 0.89, edge));
	if (light_theme) {
		return text * (1.0 - (1.0 - accent.rgb) * light * 0.13);
	}
	return text + (1.0 - text) * (0.78 * accent.rgb + 0.22 * SILVER) * light * 0.135;
}

// A field-corrected magnifier. The centre has an exactly linear transfer
// function for text selection. Outside that zone the two curved surfaces
// bend the page and disperse the extreme wavelengths.
vec3 transmitted(GlassPath path, vec3 eye, vec2 p, float edge, float nz, float height, vec2 pixel) {
	vec2 page = (hit_page(path, nz, height) - page_calibration.xy) * page_calibration.z;
	float blend = smoothstep(0.51, 1.025, edge) * lift;
	vec2 span = radius_uv / zoom_scale;
	vec2 uv = focus_uv + span * mix(p, page, 0.91 * blend);
	// Near the critical angle a single output pixel can span dozens of
	// text pixels, and may even see the opposite side of the aperture.
	// Integrate that footprint rather than resolving individual glyphs.
	float grazing = smoothstep(0.94, 0.961, edge);
	vec3 filtered = vec3(0.0);
	if (grazing > 0.0) {
		float roll = smoothstep(0.953, 0.998, edge);
		float exit_cosine = max(0.037, -dot(path.outgoing, path.back_normal));
		float footprint = 1.0 + 27.0 * roll / exit_cosine;
		float lod = min(6.7, log2(footprint));
		vec3 reduced = textureLod(ui, uv, lod).rgb;
		float vignette = smoothstep(0.13, 0.85, -path.outgoing.z);
		filtered = reduced * mix(0.36, 1.0, vignette);
		if (grazing >= 1.0) {
			return filtered;
		}
	}
	vec3 color = typeset(uv, pixel);
	if (edge > 0.794) {
		// Field curvature softens type across the perimeter, while the
		// radial and tangential directions have different focal depths.
		vec2 radial = normalize(p);
		float curvature = smoothstep(0.794, 0.999, edge);
		vec2 d = pixel * radial * (0.53 + 1.20 * curvature);
		vec2 t = pixel * vec2(-radial.y, radial.x) * (0.39 + 0.44 * curvature);
		vec3 sagittal = textureLod(ui, uv + d, 0.0).rgb + textureLod(ui, uv - d, 0.0).rgb;
		vec3 tangential = textureLod(ui, uv + t, 0.0).rgb + textureLod(ui, uv - t, 0.0).rgb;
		color = mix(color, 0.29 * sagittal + 0.21 * tangential, 0.68 * curvature);
	}
	color = reading_light(color, uv, edge);
	if (edge > 0.902) {
		// Red and blue have different indices. Restrict colour separation
		// on the page to a fraction of a texel, even at high zoom.
		GlassPath red = enter_glass(path.front, path.normal, eye, IOR - 0.005);
		GlassPath blue = enter_glass(path.front, path.normal, eye, IOR + 0.007);
		vec2 origin = hit_page(path, nz, height);
		vec2 dr = (hit_page(red, nz, height) - origin) * page_calibration.z * span;
		vec2 db = (hit_page(blue, nz, height) - origin) * page_calibration.z * span;
		float strength = smoothstep(0.902, 0.995, edge);
		dr *= strength / max(1.0, length(dr / pixel) / 0.43);
		db *= strength / max(1.0, length(db / pixel) / 0.48);
		color.r = mix(color.r, textureLod(ui, uv + dr, 0.0).r, strength);
		color.b = mix(color.b, textureLod(ui, uv + db, 0.0).b, strength);
	}
	return mix(color, filtered, grazing);
}

// The main element has very low absorption. A mask of the pressure
// ring and an offset footprint account for light missing at the seat.
vec3 transmission_factor(GlassPath path, vec2 p, float rim, float height, float flag) {
	float shoulder = smoothstep(0.917, 1.015, rim);
	float distance_in_glass = length(path.front - path.rear) + shoulder * 1.18;
	vec3 absorption = vec3(0.007, 0.004, 0.004) + vec3(0.048, 0.016, 0.012) * shoulder;
	vec3 transmittance = exp(-absorption * distance_in_glass);
	vec2 footprint = -key_axis() * (0.125 + 0.54 * (height - 0.78)) - 0.37 * tilt;
	float stop = length(p - footprint);
	float loss = smoothstep(0.865, 1.135, stop) * 0.092;
	float gain = strip(stop - 0.66, 0.155) * 0.019;
	float rim_shadow = 0.32 * smoothstep(0.927, 1.018, rim);
	transmittance *= 1.0 + (gain - loss) * aperture - rim_shadow;
	if (light_theme) {
		transmittance *= 1.0 - vec3(0.186, 0.166, 0.144) * flag;
	}
	return transmittance;
}

// Combine transmitted and reflected power. Compress only the added light
// so ink and paper retain their contrast at normal incidence.
vec3 resolve_glass(vec3 color, vec3 transmittance, vec3 reflected, float amount) {
	vec3 through = color * sqrt(max(transmittance, vec3(0.0)));
	vec3 lit = sqrt(through * through + max(reflected, vec3(0.0)));
	vec3 resolved = add_light(through, lit - through);
	return mix(color, resolved, amount);
}

// The diaphragm is behind the glass. Start on the moving optical plane
// and turn the entrance normal before tracing either print or reflections.
vec3 glass(vec2 p, vec2 n, float r, float nz, float gleam, float lock, vec2 pixel, float aa) {
	float field = r / GLASS;
	if (field < 0.35 && aperture == 1.0) {
		vec2 uv = focus_uv + radius_uv * p / zoom_scale;
		return reading_light(typeset(uv, pixel), uv, field);
	}
	float rise = cell_extension();
	float height = page_depth();
	vec3 eye = to_lens(normalize(vec3(p, -camera_distance)), nz);
	vec2 base = plane(p, nz, -rise);
	vec3 front = hit_cap(vec3(base, 0.0), eye, front_center(), FRONT_R, -1.0);
	float edge = length(front.xy) / GLASS;
	float roll = clamp((edge - 0.953) / 0.049, 0.0, 1.0);
	vec3 normal = (front - vec3(0.0, 0.0, front_center())) / FRONT_R;
	if (roll > 0.0) {
		float bevel = roll * roll * (3.0 - 2.0 * roll);
		normal = normalize(mix(normal, vec3(n, 0.064), bevel));
		front += eye * (0.019 * roll * roll);
	}
	GlassPath path = enter_glass(front, normal, eye, IOR);
	bool side = length(path.rear.xy) > CELL_R;
	if (side) {
		path.rear = cylinder_hit(front, path.inside);
		path.back_normal = vec3(-path.rear.xy / CELL_R, 0.0);
		path.outgoing = refract(path.inside, path.back_normal, IOR);
	}
	float ci = clamp(-dot(eye, normal), 0.0, 1.0);
	float cb = clamp(-dot(path.inside, path.back_normal), 0.0, 1.0);
	float ct = clamp(-dot(path.outgoing, path.back_normal), 0.0, 1.0);
	vec3 bounce = field > 0.37 ? page_bounce(p) : vec3(0.0);
	vec3 color = vec3(0.0);
	if (side && ct > 0.0) {
		color = expose(retainer(path.rear, path.outgoing, nz, aa * 2.0, bounce));
	} else if (ct > 0.0) {
		color = transmitted(path, eye, p, edge, nz, height, pixel);
		if (aperture < 1.0) {
			float travel = (path.rear.z + 0.264 + rise) / max(0.1, -path.outgoing.z);
			vec2 diaphragm = (path.rear.xy + path.outgoing.xy * travel) / (0.894 * GLASS);
			// At the turned shoulder the image of a blade is much smaller
			// than a pixel. Its pivot and tip disappear under the retainer.
			float occlusion = max(smoothstep(0.946, 0.967, edge), smoothstep(1.01, 1.083, length(diaphragm)));
			float coverage = 1.0 - smoothstep(0.965, 1.0, aperture);
			vec3 leaves = iris(color, diaphragm, -to_room(eye, nz), nz, aa / (0.894 * GLASS));
			vec3 seat = mix(color, color * 0.21 + SILVER * 0.043, coverage);
			color = mix(leaves, seat, occlusion);
		}
	}
	if (field <= 0.38) {
		return color;
	}
	float fade = smoothstep(0.38, 0.71, field);
	// Integrate the transmitted cosine over one pixel at the critical angle.
	float k = 1.0 - IOR * IOR * (1.0 - cb * cb);
	float dk = aa * 312.0 * roll * (1.0 - roll);
	if (dk > 0.001) {
		float hi = max(0.0, k + dk);
		float lo = max(0.0, k - dk);
		ct = (hi * sqrt(hi) - lo * sqrt(lo)) / (3.0 * dk);
	}
	float tir = 1.0 - smoothstep(-dk, 0.08 + dk, k);
	// The deposited stack tapers slightly across the curved shoulder.
	// Use the optical coordinates, so this variation stays on the glass.
	float thickness = 1.0 - (0.002 + 0.022 * front.x) * smoothstep(0.61, 1.0, edge)
		+ 0.004 * sin(front.x * 7.0 + 2.6 * front.y) * sin(4.6 * front.y);
	vec3 primary = coating(ci, thickness);
	vec3 secondary = side ? vec3(dielectric(cb, ct, 1.0 / IOR)) : coating(ct, 0.998 * thickness);
	vec3 ray = to_room(reflect(eye, path.normal), nz);
	float blur = aa * (0.76 + 195.0 * roll * (1.0 - roll)) + 0.0025 * motion;
	vec4 source = studio(ray, studio_origin(to_room(path.front, nz)), blur);
	vec3 echo = rear_image(path, nz, aa, bounce);
	float rim = length(plane(p, nz, EDGE_DEPTH - rise)) / GLASS;
	vec3 clear = transmission_factor(path, p, rim, height, source.a);
	vec3 through = (1.0 - primary) * clear;
	vec3 radiance = source.rgb * primary + echo * through * secondary * (0.58 + 0.42 * tir);
	float ink = smoothstep(0.12, 0.69, visual_peak(abs(color - paper.rgb)));
	float clarity = 1.0 - 0.39 * ink * aperture * (1.0 - smoothstep(0.81, 0.97, edge));
	float quiet = 1.0 - 0.195 * resting;
	vec3 image = resolve_glass(color, through * (1.0 - secondary), radiance * quiet * clarity * (1.0 + 0.11 * lock), fade);
	if (field > 0.81) {
		vec3 residual = mix(primary, secondary, 0.31);
		vec3 hue = residual / max(0.001, visual_peak(residual));
		image = glass_edge(image, path, eye, n, edge, rim, nz, aa, gleam, tir, bounce, hue);
	}
	return image;
}
