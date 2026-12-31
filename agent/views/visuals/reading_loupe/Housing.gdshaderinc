// Axial teeth share a phase across the crown and the side wall.
// Blur the individual flanks before the tooth pitch reaches two pixels.
vec2 knurl(vec2 n, float aa) {
	float angle = 284.0 * atan(n.x, -n.y);
	vec2 wave = vec2(sin(angle), cos(angle));
	float detail = 1.0 - smoothstep(0.0031, 0.0062, aa);
	float sharpness = 1.0 - smoothstep(0.0010, 0.0031, aa);
	float crest = smoothstep(-0.88, 0.88, wave.x) * 2.0 - 1.0;
	float flank = smoothstep(0.24, 0.80, abs(wave.y)) * sign(wave.y);
	return mix(wave, vec2(crest, flank), 0.85 * sharpness) * detail;
}

// Axial knurl cut into the sidewall. Its high and low flanks have
// opposing normals under the horizontal strip, with a recessed oil groove.
vec3 barrel(vec2 n, float depth, float nz, float aa, vec3 bounce) {
	vec2 tangent = vec2(-n.y, n.x);
	vec2 tooth = knurl(n, aa);
	float facet = tooth.y;
	float crown = strip(depth - 0.135, 0.098) + 0.62 * strip(depth - 0.85, 0.087);
	vec3 normal = to_room(normalize(vec3(n - tangent * (0.56 * facet), 0.108 + 0.37 * crown)), nz);
	vec3 position = to_room(vec3(n, -BARREL_DEPTH * depth), nz);
	vec3 origin = case_origin(position);
	vec3 top = normalize(lamp_point(KEY_PANEL) - origin);
	vec3 lateral = normalize(lamp_point(SIDE_PANEL) - origin);
	float lit = 0.19 + 0.57 * max(0.0, dot(normal, top)) + 0.40 * max(0.0, dot(normal, lateral));
	float cut = 1.0 - 0.75 * strip(depth - 0.69, 0.057);
	float cavity = 1.0 - smoothstep(-0.88, -0.28, tooth.x);
	vec3 alloy = light_theme ? vec3(0.27, 0.29, 0.31) : vec3(0.056, 0.062, 0.071);
	vec3 steel = alloy * lit + (0.018 + 0.082 * crown) * bounce;
	steel += SILVER * lit * crown * (0.04 + 0.15 * abs(facet));
	float axial = strip(abs(tooth.x) - 0.92, 0.13) * max(tooth.x, 0.0);
	steel += SILVER * (0.013 + 0.19 * lit) * axial * (0.17 + 0.83 * crown);
	return expose(steel * cut * (0.83 - 0.62 * cavity + 0.15 * tooth.x) * (1.0 - 0.57 * depth));
}

// Three lathe cuts meet at tiny radiused corners. Blend the flux from
// both sides over a pixel to preserve a hairline on a small display.
vec3 diamond(vec2 n, vec3 v, vec3 origin, float nz, float t, float aa, float feather, vec3 bounce, float key) {
	vec2 tangent = vec2(-n.y, n.x);
	float angle = atan(n.x, -n.y);
	float polish_error = 0.0023 * sin(angle * 6.0) + 0.0012 * sin(angle * 15.0);
	vec3 alloy = light_theme ? vec3(0.70, 0.73, 0.75) : vec3(0.61, 0.65, 0.69);
	float fillet = smoothstep(0.758, 0.789, t);
	float slope = 0.295 + 1.65 * (t - 0.772) - 0.118 * (1.0 - fillet) + polish_error;
	vec3 normal = to_room(normalize(vec3(n * slope, 1.0)), nz);
	vec3 main = polish(v, normal, origin, alloy, 0.005 + 0.91 * feather);
	float crown = 0.182 + 1.26 * (t - 0.87) + polish_error;
	vec3 bright = to_room(normalize(vec3(crown * n, 1.0)), nz);
	vec3 line = polish(v, bright, origin, alloy, 0.011 + 0.65 * feather);
	vec2 tooth = knurl(n, aa);
	float cut = smoothstep(0.923 - feather, 0.923 + feather, t);
	float shoulder = 0.56 + 1.08 * (t - 0.92);
	vec2 flank = n * shoulder - tangent * (0.224 * tooth.y * cut);
	vec3 side = to_room(normalize(vec3(flank, 1.0)), nz);
	vec3 bevel = polish(v, side, origin, alloy, 0.027 + 0.78 * feather);
	float edge = strip(t - 0.891, max(0.011, feather));
	float face = band(t, 0.847, 0.886, max(0.005, feather));
	vec3 metal = mix(main, bevel, smoothstep(0.854 - feather, 0.878 + feather, t));
	metal = mix(metal, line, face);
	metal += (0.016 + 0.013 * key) * SILVER + 0.039 * bounce;
	metal *= 1.0 - 0.70 * strip(t - 0.848, max(0.0078, 0.73 * feather));
	metal += edge * ((0.17 + 0.073 * key) * SILVER + 0.48 * bevel);
	float cavity = 1.0 - smoothstep(-0.94, -0.18, tooth.x);
	float flank_light = 0.61 + 0.18 * tooth.x - 0.31 * cavity + 0.24 * tooth.y * dot(tangent, key_axis());
	metal *= mix(1.0, max(0.053, flank_light), cut);
	return expose(metal);
}

// The inner collet advances with the cell. A pair of opposing spanner
// slots and a soft black gasket sit below the tilted retaining bevel.
vec3 collet(vec2 p, vec3 v, float nz, float theta, float t, float feather, vec3 bounce, float key) {
	float height = 0.046 - 0.41 * cell_extension();
	vec2 at = plane(p, nz, height);
	float track = (length(at) - GLASS) / (1.0 - GLASS);
	vec2 radial = normalize(at);
	vec3 origin = case_origin(to_room(vec3(at, -height), nz));
	float slope = -0.402 + 1.69 * (track - 0.136);
	vec3 normal = to_room(normalize(vec3(radial * slope, 1.0)), nz);
	vec3 metal = polish(v, normal, origin, SILVER * 0.67, 0.019 + 0.80 * feather);
	float inset = mix(track, t, 0.34);
	float rubber = strip(inset - 0.034, max(0.025, feather));
	float bezel = band(inset, 0.083, 0.187, feather);
	float seat = strip(inset - 0.211, max(feather, 0.012));
	vec3 well = (light_theme ? 0.034 : 0.0044) * SILVER + 0.024 * bounce;
	vec3 ring = well + (metal + SILVER * 0.057) * bezel;
	ring += 0.109 * SILVER * strip(inset - 0.073, max(0.0085, feather)) * (1.0 + 0.73 * key);
	ring *= (1.0 - 0.72 * rubber) * (1.0 - 0.81 * seat);
	float slot = abs(sin(atan(radial.x, -radial.y) - 1.034)) / (1.0 - GLASS);
	float drive = max(slot - 0.048, abs(inset - 0.135) - 0.057);
	ring *= 0.08 + 0.92 * smoothstep(-feather, feather, drive);
	ring += 0.204 * SILVER * strip(drive, max(0.010, feather)) * (0.75 - 0.60 * key);
	if (tool_light > 0.0) {
		float motor = mod(theta - phase + PI * 0.5, TAU) - PI;
		float marks = strip(motor, 0.062) + 0.66 * strip(motor + 0.21, 0.051) + 0.41 * strip(motor + 0.39, 0.039);
		ring += accent.rgb * (tool_light * marks * 1.93 * bezel);
	}
	return expose(ring);
}

// The retaining ring, radial dial, and diamond-cut outer bevel occupy
// distinct depth bands within the existing width of the bezel.
vec3 housing(vec2 p, vec2 n, float r, float nz, float aa, float gleam, vec3 bounce) {
	float t = (r - GLASS) / (1.0 - GLASS);
	float feather = aa / (1.0 - GLASS);
	float theta = atan(n.x, -n.y);
	vec3 v = normalize(vec3(-p, camera_distance));
	vec3 origin = case_origin(to_room(vec3(r * n, 0.0), nz));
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
		vec2 light = vec2(dot(tangent, sun), dot(to_room(vec3(radial, 0.0), nz), sun));
		float angle = atan(radial.x, -radial.y) - dial_turn;
		float position = (length(dial) - GLASS) / (1.0 - GLASS);
		float seal = max(strip(t - inner, 0.071) * (0.38 - 0.17 * key), strip(t - outer, 0.063) * (0.41 + 0.21 * key));
		vec3 face = turned_dial(v, radial, nz, position, angle, feather, origin, bounce, seal);
		float under_pin = 1.0 - smoothstep(0.025, 0.047, abs(theta));
		vec3 scale = engraving(face, position, angle, light, aa, feather);
		face = mix(scale, face, under_pin);
		if (fascia > 0.0) {
			face = cartouche(face, theta, t, fascia, aa, feather, light);
		}
		if (abs(theta) < 0.042) {
			face = witness(face, theta, t, feather, v, origin, nz);
		}
		color = mix(color, face, band(t, inner, outer, feather));
	}
	if (t > outer - feather) {
		vec3 cut = diamond(n, v, origin, nz, t, aa, feather, bounce, key);
		color = mix(color, cut, smoothstep(outer - feather, outer + feather, t));
	}
	if (t < inner + feather) {
		vec3 ring = collet(p, v, nz, theta, t, feather, bounce, key);
		color = mix(ring, color, smoothstep(inner - feather, inner + feather, t));
	}
	vec3 lips = SILVER * (strip(t - inner, feather) + strip(t - outer, feather));
	float light = 0.077 + 0.128 * gleam + 0.063 * key;
	return add_light(color, lips * light);
}
