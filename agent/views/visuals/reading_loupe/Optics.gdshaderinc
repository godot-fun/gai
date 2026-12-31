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
	vec3 color = reading_light(typeset(uv, pixel), uv, edge);
	if (edge > 0.902) {
		// Red and blue have different indices. Restrict colour separation
		// on the page to a fraction of a texel, even at high zoom.
		GlassPath red = through_glass(path.front, eye, IOR - 0.005);
		GlassPath blue = through_glass(path.front, eye, IOR + 0.007);
		vec2 origin = hit_page(path, nz, height);
		vec2 dr = (hit_page(red, nz, height) - origin) * page_calibration.z * span;
		vec2 db = (hit_page(blue, nz, height) - origin) * page_calibration.z * span;
		float strength = smoothstep(0.902, 0.995, edge);
		dr *= strength / max(1.0, length(dr / pixel) / 0.43);
		db *= strength / max(1.0, length(db / pixel) / 0.48);
		color.r = mix(color.r, textureLod(ui, uv + dr, 0.0).r, strength);
		color.b = mix(color.b, textureLod(ui, uv + db, 0.0).b, strength);
	}
	return color;
}

// The main element has very low absorption. A mask of the pressure
// ring and an offset footprint account for light missing at the seat.
vec3 transmission_factor(GlassPath path, vec2 p, float rim, float height, float flag) {
	float shoulder = smoothstep(0.917, 1.015, rim);
	float distance_in_glass = length(path.front - path.rear) + shoulder * 1.18;
	vec3 absorption = vec3(0.023, 0.013, 0.009) + vec3(0.16, 0.050, 0.026) * shoulder;
	vec3 transmittance = exp(-absorption * distance_in_glass);
	vec2 footprint = -key_axis() * (0.125 + 0.54 * (height - 0.78)) - 0.37 * tilt;
	float stop = length(p - footprint);
	float loss = smoothstep(0.864, 1.134, stop) * 0.11;
	float gain = strip(stop - 0.66, 0.155) * 0.019;
	float rim_shadow = 0.32 * smoothstep(0.927, 1.018, rim);
	transmittance *= 1.0 + (gain - loss) * aperture - rim_shadow;
	if (light_theme) {
		transmittance *= 1.0 - 0.136 * flag;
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

// The diaphragm lies behind the element. Tint and reflect light on the
// surface of the glass after occluding the page with the moving steel.
vec3 glass(vec2 p, vec2 local, vec2 n, float r, float nz, float gleam, float lock, vec2 pixel, float aa) {
	float edge = r / GLASS;
	if (edge < 0.35 && aperture == 1.0) {
		vec2 uv = focus_uv + radius_uv * p / zoom_scale;
		return reading_light(typeset(uv, pixel), uv, edge);
	}
	float height = page_depth();
	vec3 eye = to_lens(normalize(vec3(p, -camera_distance)), nz);
	vec3 front = hit_cap(vec3(local, 0.0), eye, front_center(), FRONT_R, -1.0);
	GlassPath path = through_glass(front, eye, IOR);
	vec3 color = transmitted(path, eye, p, edge, nz, height, pixel);
	if (aperture < 1.0) {
		float travel = (path.rear.z + 0.264) / max(0.1, -path.outgoing.z);
		vec2 diaphragm = path.rear.xy + path.outgoing.xy * travel;
		color = iris(color, diaphragm / (0.894 * GLASS), -to_room(eye, nz), nz, aa / (0.894 * GLASS));
	}
	if (edge < 0.35) {
		return color;
	}
	float fade = smoothstep(0.38, 0.744, edge);
	float quiet = 1.0 - 0.227 * resting;
	float roll = clamp((edge - 0.937) / 0.069, 0.0, 1.0);
	float bevel = roll * roll * (3.0 - 2.0 * roll);
	if (bevel > 0.0) {
		// Intersect the rear surface again from the turned cut. Steep
		// rays can exceed the critical angle and reflect back inside.
		vec3 normal = normalize(mix(path.normal, vec3(n, 0.02), bevel));
		vec3 face = front + eye * (0.023 * roll * roll);
		path = enter_glass(face, normal, eye, IOR);
	}

	float ci = clamp(-dot(eye, path.normal), 0.0, 1.0);
	float cb = clamp(-dot(path.inside, path.back_normal), 0.0, 1.0);
	// Average the transmitted cosine across the pixel footprint at
	// the critical angle. Its square root has a vertical tangent there.
	float k = 1.0 - IOR * IOR * (1.0 - cb * cb);
	float dk = aa * 263.0 * roll * (1.0 - roll);
	float ct = max(0.0, -dot(path.outgoing, path.back_normal));
	if (dk > 0.001) {
		float hi = max(0.0, k + dk);
		float lo = max(0.0, k - dk);
		ct = (hi * sqrt(hi) - lo * sqrt(lo)) / (3.0 * dk);
	}
	float reflect_front = front_fresnel(ci);
	float reflect_back = dielectric(cb, ct, 1.0 / IOR);
	float tir = 1.0 - smoothstep(-dk, 0.105 + dk, k);
	vec3 ray = to_room(reflect(eye, path.normal), nz);
	vec3 hit = studio_hit(ray, studio_origin(to_room(path.front, nz)));
	float blur = aa * (0.68 + 214.0 * roll * (1.0 - roll)) + 0.0025 * motion;
	vec4 source = studio(hit, blur);
	vec3 primary = film_response(ci, 0.0) * reflect_front;
	vec3 secondary = mix(film_response(cb, 1.0), vec3(1.0), tir) * reflect_back;
	vec3 echo = rear_image(path, nz);
	float rim = length(plane(p, nz, EDGE_DEPTH)) / GLASS;
	vec3 clear = transmission_factor(path, p, rim, height, source.a);
	vec3 transmittance = (1.0 - primary) * (1.0 - secondary) * clear;
	vec3 back = secondary * (1.0 - primary) * mix(0.54, 1.0, tir);
	vec3 radiance = source.rgb * primary + echo * back;
	float ink = smoothstep(0.11, 0.64, visual_peak(abs(color - paper.rgb)));
	float clarity = 1.0 - 0.55 * ink * aperture * (1.0 - smoothstep(0.82, 0.965, edge));
	vec3 image = resolve_glass(color, transmittance, radiance * quiet * clarity * (1.0 + 0.19 * lock), fade);
	if (edge > 0.81) {
		image = glass_edge(image, path, eye, n, edge, rim, nz, aa, gleam, tir, page_bounce(p));
	}
	return image;
}
