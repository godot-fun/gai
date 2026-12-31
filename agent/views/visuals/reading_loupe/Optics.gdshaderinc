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
	if (edge > 0.888) {
		GlassPath red = through_glass(path.front, eye, IOR - 0.006);
		vec2 delta = (hit_page(red, nz, height) - hit_page(path, nz, height)) * page_calibration.z * span;
		// Cap lateral color on small type at high DPI.
		delta /= max(1.0, length(delta / pixel) / 0.92);
		float strength = smoothstep(0.872, 1.01, edge);
		color.r = mix(color.r, textureLod(ui, uv + delta, 0.0).r, strength);
		color.b = mix(color.b, textureLod(ui, uv - delta, 0.0).b, strength);
	}
	return color;
}

vec3 shoulder_reflection(vec3 source, vec3 outgoing, float ci, float bevel, float aa) {
	// The steep, polished shoulder catches the side of the softbox. Its
	// reflection contracts to a fine highlight as it passes the turned lip.
	float key = dot(outgoing.xy, KEY_LIGHT) / max(0.15, length(outgoing.xy));
	float arc = smoothstep(0.11, 0.94, key);
	float side = 1.0 - smoothstep(-0.94, -0.20, key);
	// Integrate a wider lobe where a single pixel spans many reflected
	// directions. Preserve the area of the highlights on small lenses.
	float widen = 1.0 + 18.0 * aa;
	float horizon = strip(outgoing.z - 0.099, 0.15 * widen);
	float strip_box = strip(outgoing.z + 0.46, 0.17 * widen) / widen;
	float crown = strip(outgoing.z + 0.72, 0.086 * widen) / widen;
	vec3 equator = vec3(0.043, 0.11, 0.25);
	equator += vec3(0.38, 0.87, 1.0) * (0.74 * arc + 0.38 * horizon);
	equator += vec3(0.83, 0.98, 1.0) * (4.8 * strip_box + 3.2 * crown) * (0.11 + 0.89 * arc);
	equator += vec3(0.65, 0.52, 1.0) * (0.95 * side + 1.85 * horizon * side);
	vec3 light = mix(source, equator, smoothstep(0.015, 0.22, bevel));
	vec3 coating = film_response(ci, 0.0);
	return light * mix(coating, vec3(1.0), smoothstep(0.91, 3.8, visual_peak(light)));
}

vec3 glass_transmission(GlassPath path, vec2 p, float rim, float shoulder, float height, float flag, float aa) {
	// Beer-Lambert transmission. The centre is almost colorless. The
	// narrow view through the side of the element traverses more material.
	float thickness = length(path.front - path.rear) + 2.4 * shoulder;
	vec3 absorption = light_theme ? vec3(0.086, 0.050, 0.008) : vec3(0.11, 0.04, 0.012);
	vec3 transmission = exp(-absorption * thickness) * (1.0 - 0.27 * shoulder);
	float seat = strip(rim - 0.961, max(0.009, aa * 1.3));
	transmission *= 1.0 - 0.34 * seat;
	// The barrel occludes the key on the near side. Rays emerge through
	// the bottom of the glass onto a slightly offset, brighter patch.
	vec2 footprint = -KEY_LIGHT * (0.15 + 0.6 * (height - 0.78)) - 0.37 * tilt;
	float stop = length(p - footprint);
	float loss = smoothstep(0.76, 1.10, stop);
	float gain = strip(stop - 0.63, 0.19);
	transmission *= 1.0 + (0.052 * gain - 0.135 * loss) * aperture;
	if (light_theme) {
		transmission *= 1.0 - 0.17 * flag;
	}
	return transmission;
}

vec3 edge_glints(vec2 n, float edge, float rim, float shoulder, float gleam, float aa) {
	// The eye can see a narrow cross section between two offset rims.
	// A shadow at the seat and two fine highlights give it actual depth.
	float sky = dot(n, KEY_LIGHT);
	float lateral = dot(n, CROSS_LIGHT);
	float lip = strip(edge - 0.985, max(0.0035, aa * 1.26));
	float rear = strip(rim - 0.931, max(0.005, aa * 1.55));
	float fire = strip(lateral + 0.34 - dot(CROSS_LIGHT, tilt) * 2.0, 0.225);
	float wet = 0.63 * smoothstep(0.19, 0.97, sky) + 0.19 * fire;
	float seam = strip(rim - 0.914, 0.019);
	vec3 sky_tint = mix(vec3(0.26, 0.97, 0.98), vec3(0.60, 0.55, 1.0), smoothstep(-0.73, 0.68, n.x + 1.8 * tilt.y));
	vec3 edge_light = SILVER * lip * (0.062 + wet + 0.40 * gleam);
	edge_light += (0.52 * sky_tint + 0.48 * SILVER) * rear * (0.021 + 0.37 * max(-sky, 0.0) + 0.19 * fire);
	edge_light += sky_tint * (0.12 * seam + 0.17 * shoulder + 0.13 * strip(edge - 0.923, 0.11)) * (0.25 + 0.75 * abs(sky));
	edge_light += mix(sky_tint, SILVER, 0.61) * strip(edge - 0.952, 0.012) * (0.26 + 0.46 * fire) * wet;
	edge_light += mix(GOLD, SILVER, 0.37) * strip(lateral - 0.45, 0.20) * smoothstep(0.42, 0.91, -sky) * rear;
	// The last bit of travel brings the polished shoulder into the key.
	// Pick it out once at lock and let it settle before reading starts.
	float finish = returning ? 0.0 : band(stage, 0.835, 0.935, 0.061);
	float sweep = mix(-0.61, 0.58, smoothstep(0.76, 1.0, stage));
	float glint = strip(lateral - sweep, 0.108) * smoothstep(0.64, 0.95, sky);
	float gloss = strip(edge - 0.953, 0.044) + 0.37 * strip(edge - 0.963, 0.117);
	edge_light += SILVER * glint * gloss * finish * 0.52;
	return edge_light;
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
		color = iris(color, diaphragm / (0.894 * GLASS), aa / (0.894 * GLASS));
	}
	if (edge < 0.35) {
		return color;
	}
	float fade = smoothstep(0.35, 0.72, edge);
	float quiet = 1.0 - 0.36 * resting;
	// A polished rolled lip transitions from the spherical cap to the cut
	// edge. Compute the local normal, including the grazing incidence there.
	float roll = clamp((edge - 0.930) / 0.074, 0.0, 1.0);
	float bevel = roll * roll * (3.0 - 2.0 * roll);
	vec3 normal = normalize(mix(path.normal, vec3(n, 0.055), bevel));
	float ci = clamp(-dot(eye, normal), 0.0, 1.0);
	float cb = clamp(-dot(path.inside, path.back_normal), 0.0, 1.0);
	float ct = clamp(-dot(path.outgoing, path.back_normal), 0.0, 1.0);
	float reflect_front = front_fresnel(ci);
	float reflect_back = dielectric(cb, ct, 1.0 / IOR);
	vec3 outgoing = to_room(reflect(eye, normal), nz);
	vec2 q = studio_direction(outgoing, to_room(front, nz), height);
	// The slope of the rounded edge magnifies the reflected footprint.
	// Filter before shading to prevent single-pixel sparks in motion.
	float blur = aa * (0.8 + 220.0 * roll * (1.0 - roll)) + 0.003 * motion;
	vec4 source = studio(q, blur);
	vec3 light = shoulder_reflection(source.rgb, outgoing, ci, bevel, aa);
	vec3 echo = rear_image(path, nz, height, cb);
	float rim = length(plane(p, nz, EDGE_DEPTH)) / GLASS;
	float shoulder = smoothstep(0.872, 1.004, rim);
	vec3 transmission = glass_transmission(path, p, rim, shoulder, height, source.a, aa);
	// Integrate transmitted and reflected power in approximate linear light.
	float f = reflect_front * (light_theme ? 1.0 : 0.96);
	float b = reflect_back * (1.0 - f) * (1.0 - f) * 0.40;
	vec3 lit = color * color * transmission * (1.0 - f - b);
	// Keep dark ink distinct under a bright panel. A quick lift in the
	// specular response coincides with the final click of the mechanism.
	float ink = smoothstep(0.14, 0.74, visual_peak(abs(color - paper.rgb)));
	float clarity = 1.0 - 0.43 * ink * aperture * (1.0 - smoothstep(0.76, 0.94, edge));
	lit += (light * f + echo * b) * quiet * clarity * (1.0 + 0.26 * lock);
	vec3 result = mix(color, sqrt(max(lit, vec3(0.0))), fade);
	vec3 sparkle = edge_glints(n, edge, rim, shoulder, gleam, aa);
	return result + (1.0 - result) * sparkle * quiet;
}
