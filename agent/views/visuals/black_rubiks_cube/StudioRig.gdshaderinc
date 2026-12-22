// The camera translates and shifts its gate, with a fixed world basis.
// Every finish intersects the same finite reflectors. Distances are in
// cubie pitches, so highlights slide across a seam at the same speed.
uniform vec2 light_shift;
uniform vec4 seating_card;

vec2 panel_uv(vec3 p, vec3 ray, vec3 center, vec3 along) {
	vec3 n = normalize(center);
	vec3 u = cross(along, n);
	u *= inversesqrt(max(0.0001, dot(u, u)));
	vec3 v = cross(n, u);
	float facing = dot(ray, n);
	float t = dot(center - p, n) / max(0.001, facing);
	vec3 hit = p + t * ray - center;
	return facing > 0.001 && t > 0.0 ? vec2(dot(hit, u), dot(hit, v)) : vec2(100.0);
}

// A diffuser, the silver fold on its leading edge and the dark flag in
// front of it. Widen and attenuate the tiny fold on brushed work or a
// corner whose footprint spans several degrees of reflected direction.
vec3 silk_panel(vec2 uv, float penumbra) {
	float x = uv.x;
	float end = 1.0 - smoothstep(3.24, 4.65, abs(uv.y));
	float face = smoothstep(-penumbra, penumbra, x + 0.08);
	float ramp = face * (1.0 - smoothstep(0.015, 1.41, x));
	float fold = 1.0 - smoothstep(0.015, 0.065 + penumbra, abs(x - 0.046));
	float trim = 1.0 - smoothstep(0.002, 0.024 + penumbra, abs(x + 0.154));
	float flag = smoothstep(-0.94, -0.34, x) * (1.0 - smoothstep(-0.12, 0.013 + penumbra, x));
	float sharpness = 0.073 / (0.073 + penumbra);
	return end * vec3(ramp, (1.22 * fold + 0.46 * trim) * sharpness, flag);
}

vec3 studio_return(vec3 ray, vec3 p, float blur, vec3 base) {
	vec3 cold = vec3(0.739, 0.853, 1.0);
	vec3 white = vec3(0.95, 0.983, 1.0);
	vec3 honey = vec3(1.0, 0.64, 0.35);
	float edge = 0.035 + 0.22 * blur * blur + 0.064 * blur;
	vec3 shift = vec3(light_shift * 4.2, 0.0);
	vec2 right_uv = panel_uv(p, ray, vec3(5.32, -3.11, -0.48) - shift, vec3(0.19, 1.0, 0.71));
	vec2 left_uv = panel_uv(p, ray, vec3(-5.18, 1.72, -1.86) - shift, vec3(-0.17, 1.0, 0.23));
	vec3 east = silk_panel(right_uv, edge);
	vec3 west = silk_panel(left_uv * vec2(-1.08, 0.84), edge * 1.29);
	// Warm spill is confined to the foot of the strip. The shoulder
	// sees the white silk with a softer blue return behind the fold.
	float warm = 1.0 - smoothstep(-2.4, -0.34, left_uv.y);
	vec3 bank = mix(cold, honey, 0.91 * warm);
	vec3 fill = 0.49 * cold * east.x + 0.42 * bank * west.x;
	fill += 0.87 * white * east.y + 0.74 * mix(white, honey, warm) * west.y;
	float block = max(east.z, west.z);
	if (seating_card.w > 0.0) {
		// This smaller reflector crosses the aligned flats as the key
		// settles. Surfaces facing away from the card cannot see it.
		vec2 uv = panel_uv(p, ray, seating_card.xyz, vec3(0.59, 1.0, -0.23));
		vec3 silk = silk_panel(uv * vec2(1.32, 1.25), edge);
		block = max(block, silk.z * seating_card.w);
		fill += seating_card.w * (silk.x * cold * 0.38 + silk.y * vec3(0.98, 0.927, 0.841) * 0.82);
	}
	return base * (1.0 - 0.73 * block) + fill;
}
