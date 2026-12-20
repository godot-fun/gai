// The envelope is lit on an ellipsoid. Longitudinal seams and a gilded
// equator rotate under the stationary web of suspension cables.
vec4 dirigible(vec2 p, float seed, float aa) {
	vec2 q = (p - vec2(0.084, 0.849)) / vec2(0.763, 0.342);
	float r = length(q);
	float z = sqrt(max(0.0, 1.0 - dot(q, q)));
	float t = voyage.x;
	float bank = 0.121 * sin(1.11 * t + seed * 9.8);
	float phi = atan(q.y, z + 0.0001) + bank;
	float theta = asin(clamp(q.x, -1.0, 1.0));
	vec3 normal = normalize(vec3(q.x * 0.49, q.y, z * 0.94) + 0.0001);
	float diffuse = max(0.0, dot(normal, normalize(vec3(1.23, 0.95, 0.581))));
	float rib = sin(phi * 9.0);
	float net = repeat_center(theta, 4.07);
	float seam = filament(rib, 0.068, aa * 21.3);
	float steel = filament(net, 0.028, aa * 6.1);
	float mask = cover(r - 1.0, aa * 2.1);
	vec3 gold = flame_color(0.83);
	float woven = noise(vec2(77.1 * theta, 11.2 * phi));
	float red = 0.5 + 0.5 * cos(floor(phi * 2.86) * PI);
	vec3 enamel = mix(air.rgb, jewel.rgb, smoothstep(0.17, 0.96, seed));
	if (variant_id == 0 || variant_id == 4) {
		enamel = mix(vec3(0.89, 0.126, 0.026), daystar.rgb, 0.42 * red);
	}
	vec3 silk = mix(nightside.rgb, enamel, 0.3 + 0.51 * diffuse) * (0.54 + 0.27 * red);
	vec3 albedo = mix(silk, daystar.rgb, 0.61 * pow(diffuse, 3.0));
	float sheen = 0.62 + 0.23 * square(rib) + 0.21 * woven;
	vec3 body = albedo * (0.094 + 0.643 * diffuse) * sheen;
	if (echo_kind == CABIN) {
		vec2 sky = vec2(theta * 0.593, -phi * 0.468);
		body = mix(body, body * 0.21 + recall(sky) * 0.394, echo_weight * smoothstep(0.036, 0.497, z));
	}
	body += gold * (0.21 * seam + 0.286 * steel + 0.084 * square(cos(theta * 9.1)));
	float trim = abs(q.y) - 0.183 * (0.53 + 0.47 * z);
	float fuselage = cover(trim, aa);
	float portholes = filament(length(vec2(repeat_center(q.x, 11.0) * 0.31, 2.63 * q.y)) - 0.069, 0.043, aa * 4.7);
	vec3 band = nightside.rgb * 0.104 + gold * (0.17 + 0.71 * portholes);
	body = mix(body, band, fuselage);
	body += gold * (0.48 * filament(trim, 0.023, aa * 2.1) + 0.59 * filament(r - 0.973, 0.016, aa * 2.1));
	vec3 color = body * mask;
	color += mix(air.rgb, daystar.rgb, 0.62) * 0.33 * glow_line(r - 1.0, 0.061);
	// Tail vanes and a three-bladed rotor projecting out of the gondola.
	float fin_y = abs(p.y - 0.849);
	float fin = max(abs(p.x + 0.553 + fin_y * 0.53) - 0.194 + 0.28 * fin_y, fin_y - 0.391);
	fin = max(fin, 0.079 - fin_y);
	float rudder = cover(fin, aa);
	color += (enamel * (0.073 + 0.24 * square(cos(fin_y * 26.71))) + gold * 0.41 * filament(fin, 0.009, aa)) * rudder * (1.0 - mask);
	mask = max(mask, rudder);
	// Eight cables, with highlights sliding as they sway.
	for (int i = 0; i < 8; i++) {
		float j = float(i);
		vec2 a = vec2(-0.496 + 0.151 * j, 0.83);
		vec2 b = vec2(-0.271 + 0.086 * j, 0.367);
		float d = segment(p, a, b);
		color += gold * 0.31 * filament(d, 0.0036, aa);
	}
	vec2 car = p - vec2(0.074, 0.286);
	float window = box_distance(vec2(repeat_center(car.x, 12.6) / 12.6, car.y - 0.041), vec2(0.021, 0.041));
	float cabin = box_distance(car, vec2(0.319, 0.074)) - 0.051;
	float light = cover(window, aa) * cover(abs(car.x) - 0.314, aa);
	float trim_light = filament(abs(car.y + 0.011) - 0.097, 0.006, aa);
	vec3 glass = nightside.rgb * 0.076 + gold * (0.66 * light + 0.37 * filament(cabin, 0.012, aa));
	float slats = filament(repeat_center(car.x, 12.6), 0.054, aa * 12.6);
	glass += gold * (0.31 * trim_light + 0.063 * slats + 0.34 * filament(window, 0.0041, aa));
	glass += enamel * 0.16 * exp(-abs(car.y + 0.054) * 36.0);
	color = mix(color, glass, cover(cabin, aa));
	mask = max(mask, cover(cabin, aa));
	color += streetlight(car - vec2(0.326, 0.023), aa) * 1.47;
	vec2 prop = (p - vec2(-0.424, 0.28)) * vec2(3.84, 1.0);
	float spin = atan(prop.y, prop.x + 0.0001) - 12.4 * t;
	float rotor = abs(sin(spin * 1.5)) * length(prop);
	float edge = length(prop) - 0.186;
	color += gold * (0.68 * filament(rotor, 0.021, aa) * cover(edge, aa) + 0.19 * filament(edge, 0.006, aa));
	color += air.rgb * 0.34 * filament(segment(car, vec2(-0.46, 0.0), vec2(-0.341, 0.0)), 0.009, aa);
	color += daystar.rgb * 0.91 * glow_line(length(q - vec2(0.986, 0.0)), 0.047);
	return vec4(color, mask);
}
