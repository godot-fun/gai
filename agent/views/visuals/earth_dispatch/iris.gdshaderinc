// The projected limb becomes the bevel of the result lens. All distances
// below are in the current Earth radius, including during the final blink.
float stroke_distance(vec2 p, vec2 start, vec2 end) {
	vec2 edge = end - start;
	float t = clamp(dot(p - start, edge) / max(dot(edge, edge), 0.00001), 0.0, 1.0);
	return length(p - start - edge * t);
}

// Positive is a single continuous check. Negative is two independent
// strokes. A stopped run carries a square shutter even in monochrome.
vec3 result_stroke(vec2 p, float t) {
	float dist;
	vec2 tip;
	float intensity = smoothstep(0.0, 0.083, t);
	if (mark > 0) {
		vec2 a = vec2(-0.476, -0.004);
		vec2 b = vec2(-0.131, 0.337);
		vec2 c = vec2(0.517, -0.335);
		vec2 pivot = mix(a, b, min(1.0, 2.93 * t));
		tip = mix(pivot, c, clamp((t - 0.3413) / 0.6587, 0.0, 1.0));
		dist = min(stroke_distance(p, a, pivot), stroke_distance(p, pivot, tip)) - 0.052;
	} else if (mark < 0) {
		vec2 a = vec2(-0.352);
		vec2 b = vec2(0.352, -0.352);
		tip = mix(a, -a, smoothstep(0.0, 0.62, t));
		dist = stroke_distance(p, a, tip);
		if (t > 0.38) {
			tip = mix(b, -b, smoothstep(0.38, 1.0, t));
			float second = stroke_distance(p, b, tip) + 0.06 * (1.0 - smoothstep(0.38, 0.48, t));
			dist = min(dist, second);
		}
		dist -= 0.049;
	} else {
		tip = vec2(0.302 * t);
		vec2 q = abs(p) - tip;
		dist = length(max(q, vec2(0.0))) + min(0.0, max(q.x, q.y)) - 0.032;
	}
	float core = 1.0 - smoothstep(-0.85, 0.85, dist * radius_px);
	float shine = bell(max(0.0, dist) * 13.1);
	float flame = (1.0 - smoothstep(0.68, 1.0, t)) * bell(length(p - tip) * 5.3);
	return vec3(core, shine, flame) * intensity;
}

vec4 finish_lens(vec4 scene, vec2 p, float r) {
	float seal = smoothstep(0.38, 0.66, finale);
	float land = bell((finale - 0.58) * 14.0);
	float delay = smoothstep(0.525, 0.728, finale);
	float burn = 1.0 - smoothstep(0.0, 0.46, departure);
	float face = 1.0 - smoothstep(-0.86, 0.86, (r - 0.99) * radius_px);
	vec3 glass = light_theme ? vec3(0.962, 0.988, 1.0) : vec3(0.003, 0.016, 0.037);
	glass = mix(glass, outcome_color, 0.045 + 0.11 * r * r);
	float opacity = face * seal * (0.894 - 0.19 * smoothstep(0.37, 0.93, r));
	scene = mix(scene, vec4(glass, 1.0), opacity);
	vec3 hue = mix(beam, outcome_color, smoothstep(0.14, 0.62, finale));
	vec3 white = mix(hue, vec3(1.0), light_theme ? 0.0 : 0.83);
	float curve = (r - 1.0) * radius_px;
	float unit = clamp(radius_px / 93.0, 0.82, 2.38);
	float twist = -2.0 * (0.13 + orbit_clock * PILOT_SPEED + orbit_view.z + 2.92 * orbit_view.w);
	float angle = atan(p.y, p.x);
	float arc = cos(2.0 * angle + twist);
	float arcs = smoothstep(-0.12, 0.61, arc);
	float entry = smoothstep(0.17, 0.53, finale);
	float glint = bell((arc - 1.0) * 82.0);
	vec3 light = hue * (0.16 + 0.47 * arcs + 0.20 * land) * bell(curve / (7.5 * unit)) * entry;
	light += white * hair(curve, (0.96 + arcs) * unit) * entry;
	light += hue * (0.237 + 0.34 * land) * bell((r - 1.0) * 4.9) * entry;
	light += white * glint * seal * (0.73 * bell(curve / (4.9 * unit)) + 0.27 * bell(curve / (12.0 * unit)));
	vec3 glyph = vec3(0.0);
	if (seal > 0.0) {
		float rails = hair((r - 1.169) * radius_px, 1.01 * unit);
		float ring = hair((r - 0.87) * radius_px, 0.87 * unit);
		float steps = abs(fract(72.0 * angle / TAU + 0.5) - 0.5) * TAU * radius_px / 72.0;
		float teeth = hair(steps, 0.94 * unit) * smoothstep(1.06, 1.075, r) * (1.0 - smoothstep(1.11, 1.126, r));
		float sector = smoothstep(0.79, 0.88, cos(4.0 * angle + twist));
		light += hue * seal * ((0.23 + 0.37 * arcs) * ring + (0.29 + 0.43 * sector) * teeth);
		light += white * seal * (0.17 * rails + 0.71 * sector * hair((r - 1.169) * radius_px, unit * 1.93));
		glyph = result_stroke(p, delay);
		light += hue * (0.22 * glyph.y + 0.89 * glyph.z) * burn;
	}
	vec4 ink = expose(light);
	scene.rgb += ink.rgb - scene.rgb * ink.a * (light_theme ? 1.0 : 0.39);
	scene.a += ink.a * (1.0 - scene.a);
	vec3 mark_ink = light_theme ? outcome_color * 0.56 : white;
	scene = mix(scene, vec4(mark_ink, 1.0), glyph.x * burn);
	return scene * (1.0 - smoothstep(0.38, 0.84, departure));
}
