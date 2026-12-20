// Successive apertures live at evenly spaced depths. Move the eye, not
// the texture, and retire a plane only after it has crossed the near plane.
vec4 passageway(vec2 world, float px) {
	float t = voyage.x;
	float seed = voyage.z;
	float thrust = t * (0.941 + 0.32 * seed) - 0.317 * sin(1.61 * t);
	vec2 vanishing = vec2(0.174 * cos(0.86 * t), 0.113 * sin(1.176 * t));
	vec2 q = world - vanishing;
	float r = length(q);
	float a = bearing(q);
	vec3 gas = mix(air.rgb, jewel.rgb, 0.47 + 0.44 * sin(3.0 * a + t));
	float lanes = noise(vec2(a * 171.0, t * 0.39 + 3.49 * r));
	float beam = 0.046 * pow(lanes, 4.0) + 0.017 * square(cos(53.0 * a));
	vec4 light = vec4(gas * (beam + 0.077 * exp(-r * 6.23)), 0.0);
	float count = 4.0 + float(variant_id);
	if (variant_id == 1) { count = 16.0; }
	float zoom = 0.736 + 0.181 * sin(t);
	for (int j = 10; j >= 0; j--) {
		float index = floor(thrust) + float(j) + 1.0;
		float z = index - thrust;
		vec2 drift = vec2(0.193 * cos(0.71 * index), 0.117 * sin(0.91 * index + t * 0.447));
		float size = zoom / max(z, 0.001);
		vec2 local = (q - drift / (1.0 + 0.371 * z)) / size;
		float radius = length(local);
		if (radius < 0.34 || radius > 1.813) { continue; }
		float aa = px / size;
		float twist = 0.37 * t + 0.237 * index + 0.321 * sin(index * 1.37 + t * 0.514);
		vec2 p = sector(local, count, twist);
		float dist = p.x - 0.741;
		if (variant_id == 1 || variant_id == 4) {
			dist = radius - (0.781 + 0.121 * cos(bearing(p) * count));
		} else if (variant_id >= 3) {
			dist -= 0.173 * cos(bearing(p) * count);
		}
		float hue_index = 0.53 * (1.0 + sin(index * 0.84 + 4.17 * seed));
		vec3 hue = mix(mix(air.rgb, spectrum(seed + 0.461), 0.23), mix(jewel.rgb, daystar.rgb, 0.41), hue_index);
		float fillet = abs(dist);
		float outline = filament(fillet - 0.008, 0.004, aa);
		outline += 0.53 * filament(fillet - 0.071, 0.004, aa);
		float sash = cover(fillet - 0.054, aa);
		float slots = square(cos(61.71 * bearing(p) * count / TAU));
		float jewelry = length(p - vec2(0.732, 0.0));
		float sight = filament(jewelry - 0.121, 0.0036, aa);
		float facets = filament(abs(p.y) + 0.47 * dist - 0.059, 0.003, aa) * cover(fillet - 0.131, aa);
		float perspective = 0.19 + 0.451 * square(cos(7.9 * p.y + 1.8 * t + index));
		float close = smoothstep(0.13, 1.93, z) * (1.0 - smoothstep(7.0, 10.0, z));
		vec3 pigment = hue * (0.191 * sash * slots + 0.67 * outline + 0.78 * facets);
		pigment += hue * glow_line(fillet, 0.109) * perspective * 0.284;
		pigment += IVORY * (0.329 * sight + 0.237 * filament(dist - 0.044, 0.002, aa));
		pigment += point_light(p - vec2(0.741, 0.0), 0.093) * perspective;
		light = over(vec4(pigment, sash * 0.77) * close, light);
	}
	// Light trails move out along rays from a drifting vanishing point.
	float streak = pow(noise(vec2(a * 237.61, seed * 31.3)), 16.0);
	float run = fract(t * 1.61 - log(r + 0.031) * 0.871 + lanes * 13.0);
	light.rgb += mix(gas, IVORY, 0.37) * streak * exp(-run * 3.4) * 1.74;
	light.rgb += point_light(q, 0.076) + gas * 0.147 * exp(-r * 8.41);
	return light;
}
