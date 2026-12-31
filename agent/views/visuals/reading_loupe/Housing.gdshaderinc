// Axial teeth share a phase across the crown and the side wall.
// Blur the individual flanks before the tooth pitch reaches two pixels.
vec2 knurl(vec2 n, float aa) {
	float angle = 284.0 * atan(n.x, -n.y);
	vec2 wave = vec2(sin(angle), cos(angle));
	float detail = 1.0 - smoothstep(0.0031, 0.0062, aa);
	float sharpness = 1.0 - smoothstep(0.0010, 0.0031, aa);
	vec2 faces = mix(wave, smoothstep(vec2(-0.69), vec2(0.69), wave) * 2.0 - 1.0, sharpness * 0.45);
	return faces * detail;
}

// Axial knurl cut into the sidewall. Its high and low flanks have
// opposing normals under the horizontal strip, with a recessed oil groove.
vec3 barrel(vec2 n, float depth, float nz, float aa, vec3 bounce) {
	vec2 tangent = vec2(-n.y, n.x);
	vec2 tooth = knurl(n, aa);
	float facet = tooth.y;
	float crown = strip(depth - 0.135, 0.098) + 0.62 * strip(depth - 0.85, 0.087);
	vec3 normal = to_room(normalize(vec3(n - tangent * (0.47 * facet), 0.11 + 0.28 * crown)), nz);
	vec3 position = to_room(vec3(n, -BARREL_DEPTH * depth), nz);
	vec3 origin = studio_origin(position);
	vec3 top = normalize(lamp_point(KEY_PANEL) - origin);
	vec3 lateral = normalize(lamp_point(SIDE_PANEL) - origin);
	float lit = 0.19 + 0.57 * max(0.0, dot(normal, top)) + 0.40 * max(0.0, dot(normal, lateral));
	float cut = 1.0 - 0.74 * strip(depth - 0.64, 0.078);
	vec3 alloy = light_theme ? vec3(0.27, 0.29, 0.31) : vec3(0.056, 0.062, 0.071);
	vec3 steel = alloy * lit + (0.018 + 0.082 * crown) * bounce;
	steel += SILVER * lit * crown * (0.04 + 0.15 * abs(facet));
	return expose(steel * cut * (0.71 + 0.29 * tooth.x) * (1.0 - 0.65 * depth));
}

// A V-groove catches a white highlight on one wall and casts a shadow
// on the other. The infill and the striations move with the focus ring.
vec3 engraving(vec3 face, float t, float angle, float across, float aa, float feather) {
	float pitch = TAU / 120.0;
	float notch = floor(angle / pitch + 0.5);
	float major = 1.0 - step(0.5, mod(notch, 5.0));
	float index_line = 1.0 - step(0.5, mod(notch, 15.0));
	float dx = angle - notch * pitch;
	float height = 0.512 + 0.135 * major + 0.071 * index_line;
	float span = band(t, 0.315, height, feather);
	float gap = abs(dx) - (0.00122 + major * 0.00129 + index_line * 0.00055);
	float width = max(aa * 1.17, 0.0008);
	float ink = (1.0 - smoothstep(-width, width, gap)) * span;
	float wall = strip(gap - width * 0.82, width * 0.92) * span;
	float glint = 0.5 + 0.5 * across * sign(dx);
	face *= 1.0 - 0.62 * wall;
	face += SILVER * (0.29 * wall * glint * glint);
	vec3 enamel = light_theme ? vec3(0.026, 0.033, 0.041) : vec3(0.90, 0.936, 0.962);
	return mix(face, enamel, ink * (0.69 + 0.23 * major + 0.076 * index_line) * (1.0 - 0.12 * resting));
}

// The plate and enamel witness remain fixed as the graduated dial turns.
vec3 fittings(vec3 face, float theta, float t, float fascia, float aa, float feather, float key) {
	float plate = PI - abs(theta);
	float edge = abs(t - 0.495);
	vec3 base = light_theme ? vec3(0.935, 0.941, 0.95) : vec3(0.034, 0.043, 0.052);
	base *= 1.0 - 0.45 * smoothstep(0.164, 0.306, edge);
	base += SILVER * (0.27 + 0.09 * key) * strip(edge - 0.284, feather);
	face = mix(face, base, fascia);
	vec2 offset = vec2(plate - 0.117, (t - 0.50) * (1.0 - GLASS));
	float pin = length(offset);
	float sun = (offset.y + offset.x * sign(theta)) / max(aa, pin);
	vec3 stud = mix(vec3(0.057, 0.070, 0.083), SILVER, clamp(0.49 + 0.47 * sun, 0.0, 1.0));
	stud *= 1.0 - 0.61 * strip(pin, max(aa, 0.0026));
	stud += SILVER * 0.32 * strip(pin - 0.0063, aa);
	face = mix(face, stud, scale_opacity * (1.0 - smoothstep(0.008 - aa, 0.008 + aa, pin)));

	// A bevel and a thin, dark seat surround the translucent enamel.
	// Measure the two sloping edges normal to the sides of the triangle.
	float slopes = (17.5 * abs(theta) - (t - 0.355)) * 0.561;
	float datum = max(slopes, t - 0.693);
	float wall = smoothstep(0.0, 1.0, 0.48 - 0.36 * clamp(194.0 * theta, -1.0, 1.0) + (t - 0.5) * 0.94);
	vec3 setting = mix(vec3(0.115, 0.132, 0.148), SILVER, wall);
	face *= 1.0 - 0.78 * (1.0 - smoothstep(0.047 - feather, 0.064 + feather, datum));
	face = mix(face, setting, 1.0 - smoothstep(0.036 - feather, 0.036 + feather, datum));
	vec3 enamel = mix(accent.rgb, SILVER, 0.053) * (light_theme ? 0.76 : 0.95);
	enamel *= 0.95 + 0.10 * (0.48 - t) - 0.33 * strip(datum, 0.040);
	enamel = add_light(enamel, KEY_RGB * (0.34 * strip(t + 1.11 * theta - 0.645, 0.036)));
	return mix(face, enamel, 1.0 - smoothstep(-feather, feather, datum));
}

// The retaining ring, radial dial, and diamond-cut outer bevel occupy
// distinct depth bands within the existing width of the bezel.
vec3 housing(vec2 p, vec2 n, float r, float nz, float aa, float gleam, vec3 bounce) {
	float t = (r - GLASS) / (1.0 - GLASS);
	float feather = aa / (1.0 - GLASS);
	float theta = atan(n.x, -n.y);
	vec3 v = normalize(vec3(-p, camera_distance));
	vec3 origin = studio_origin(to_room(vec3(r * n, 0.0), nz));
	vec3 sun = normalize(lamp_point(KEY_PANEL) - origin);
	float key = dot(n, key_axis());
	float fascia = scale_opacity * (1.0 - smoothstep(0.128, 0.145, PI - abs(theta)));
	float inner = mix(0.255, 0.181, fascia);
	float outer = mix(0.760, 0.81, fascia);
	vec3 color = vec3(0.017, 0.021, 0.026);
	if (t > inner - feather && t < outer + feather) {
		// The dial sits below the lips. Project it at its own depth so
		// the ticks and the fixed witness have a small, physical parallax.
		vec2 dial = plane(p, nz, 0.024);
		vec2 radial = normalize(dial);
		vec3 tangent = to_room(vec3(-radial.y, radial.x, 0.0), nz);
		float angle = atan(radial.x, -radial.y) - dial_turn;
		float position = (length(dial) - GLASS) / (1.0 - GLASS);
		float grain = lathe(position, angle, feather);
		float slope = 0.133 * (position - 0.505) + 0.062 * grain;
		vec3 normal = to_room(normalize(vec3(radial * slope, 1.0)), nz);
		vec2 roughness = vec2(0.025, 0.324) * (1.0 + 0.185 * grain);
		vec3 spec = brushed_power(v, tangent, normal, origin, roughness);
		vec3 titanium = light_theme ? vec3(0.366, 0.398, 0.424) : vec3(0.007, 0.011, 0.017);
		titanium += (light_theme ? 0.54 : 0.343) * spec + bounce * 0.025;
		float seal = max(strip(t - inner, 0.071) * (0.38 - 0.17 * key), strip(t - outer, 0.063) * (0.41 + 0.21 * key));
		vec3 face = expose(titanium * (1.0 + (light_theme ? 0.335 : 0.46) * grain) * (1.0 - seal));
		float under_pin = 1.0 - smoothstep(0.025, 0.047, abs(theta));
		vec3 scale = engraving(face, position, angle, dot(tangent, sun), aa, feather);
		face = mix(scale, face, under_pin);
		face = fittings(face, theta, t, fascia, aa, feather, key);
		color = mix(color, face, band(t, inner, outer, feather));
	}
	if (min(t - inner, outer - t) < feather) {
		bool outside = t > 0.5;
		float slope = outside ? 0.341 + 1.23 * (t - 0.808) : -0.392 + 1.17 * (t - 0.148);
		vec3 normal = to_room(normalize(vec3(slope * n, 1.0)), nz);
		vec3 alloy = light_theme ? vec3(0.73, 0.75, 0.77) : vec3(0.61, 0.65, 0.70);
		vec3 mirror = polish(v, normal, origin, alloy, 0.005 + 0.86 * feather);
		float rim = strip(t - 0.132, max(feather, 0.040));
		if (outside) {
			float edge = strip(t - 0.906, max(feather, 0.035));
			vec2 tooth = knurl(n, aa);
			float cut = smoothstep(0.922 - feather, 0.922 + feather, t);
			vec2 across = vec2(-n.y, n.x);
			vec2 flank = n * 0.604 - across * (0.206 * tooth.y * cut);
			vec3 shoulder = to_room(normalize(vec3(flank, 1.0)), nz);
			vec3 bevel = polish(v, shoulder, origin, alloy, 0.033 + feather);
			mirror = mix(mirror, bevel, smoothstep(0.881 - feather, 0.881 + feather, t));
			mirror += (0.027 + 0.020 * key) * SILVER + 0.041 * bounce;
			// A hairline relief at the crossover between the two facets.
			mirror *= 1.0 - 0.54 * strip(t - 0.866, max(0.009, 0.72 * feather));
			mirror += edge * ((0.119 + 0.08 * key) * SILVER + 0.79 * mirror);
			float flank_light = 0.42 + 0.34 * tooth.x + 0.20 * tooth.y * dot(across, key_axis());
			mirror *= mix(1.0, flank_light, cut);
			color = mix(color, expose(mirror), smoothstep(outer - feather, outer + feather, t));
		} else {
			// Gasket, recessed retaining ring and its inward-facing cut.
			vec3 well = (light_theme ? 0.046 : 0.006) * SILVER + 0.032 * bounce;
			float bezel = band(t, 0.077, 0.185, feather);
			mirror = well + (mirror + SILVER * 0.064) * bezel;
			mirror += (SILVER + KEY_RGB * key * 0.61) * strip(t - 0.045, feather) * 0.12;
			mirror *= 1.0 - 0.76 * strip(t - 0.022, max(feather, 0.019));
			if (tool_light > 0.0) {
				float motor = mod(theta - phase + PI * 0.5, TAU) - PI;
				float marks = strip(motor, 0.062) + 0.66 * strip(motor + 0.21, 0.051) + 0.41 * strip(motor + 0.39, 0.039);
				mirror += accent.rgb * (tool_light * marks * 1.93 * rim);
			}
			color = mix(color, expose(mirror), 1.0 - smoothstep(inner - feather, inner + feather, t));
		}
	}
	vec3 lips = SILVER * (strip(t - inner, feather) + strip(t - outer, feather));
	return add_light(color, lips * (0.085 + 0.13 * gleam + 0.082 * key));
}
