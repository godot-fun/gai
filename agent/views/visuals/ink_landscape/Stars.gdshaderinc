// Starlight is evaluated along both a sky ray and a refracted water ray.
// Suppress the moon path together with the disc when the cloud arrives.
float eclipse() {
	if (!night || vision != STARS) { return 1.0; }
	return 1.0 - 0.971 * smoothstep(12.1, 19.7, page_time) * (1.0 - smoothstep(31.4, 36.0, page_time));
}

float specks(vec2 q, float scale, float threshold, float soft) {
	vec2 pos = q * scale;
	vec2 cell = floor(pos);
	float mass = grain(cell + 14.7);
	if (mass < threshold) { return 0.0; }
	vec2 center = vec2(grain(cell + 248.7), grain(cell + 38.6));
	float d = length(fract(pos) - 0.11 - 0.78 * center);
	float radius = scale * (0.69 + 0.65 * mass) / clamp(extent.y, 480.0, 1280.0);
	radius *= soft + 0.73 * smoothstep(0.93, 1.0, mass);
	float point = 1.0 - smoothstep(0.0, radius, d);
	float cloud = 1.0 - smoothstep(0.0, min(0.49, 2.27 * radius), d);
	float pulse = 0.683 + 0.312 * sin(6.283185 * center.x + wind * (0.483 + 0.93 * center.y));
	return (point + 0.22 * cloud) * pulse * (0.34 + 0.663 * mass);
}

float meteor(vec2 uv, float softness) {
	float flight = (page_time - 23.39) * 0.683;
	if (flight <= 0.0 || flight >= 1.0) { return 0.0; }
	vec2 scale = vec2(extent.x / extent.y, 1.0);
	vec2 start = vec2(0.821, 0.034) * scale;
	vec2 axis = vec2(-0.418, 0.339) * scale;
	vec2 d = (uv * scale - start) - axis * flight;
	float tail = -dot(d, normalize(axis));
	if (tail < -0.043 || tail > 0.39) { return 0.0; }
	float offset = length(d + normalize(axis) * max(0.0, tail));
	float fade = smoothstep(0.01, 0.11, flight) * (1.0 - smoothstep(0.703, 1.0, flight));
	float taper = 1.0 - smoothstep(0.003, 0.34, abs(tail));
	float radius = max(1.31 / extent.y, 0.00231) * softness;
	float thread = 1.0 - smoothstep(0.0, radius, offset);
	float dust = 1.0 - smoothstep(0.0, radius * (4.0 + abs(tail * 29.0)), offset);
	float tail_light = (thread + 0.27 * dust) * taper * taper;
	return fade * (tail_light + exp(-125.0 * length(d) / softness));
}

vec4 milky_way(vec4 ground, vec2 uv, float strength, bool mirrored) {
	float reveal = 1.0 - eclipse();
	if (reveal <= 0.002 || uv.y > 0.623 || strength < 0.003) { return ground; }
	float aspect = extent.x / extent.y;
	vec2 q = (uv + vec2(0.00076, -0.00027) * page_time) * vec2(aspect, 1.0);
	float drift = 0.073 * sin(4.08 * q.x - 0.263);
	float offset = uv.y - 0.518 + 0.585 * uv.x - drift;
	float weight = reveal * strength * (1.0 - smoothstep(0.397, 0.63, uv.y));
	float eddy = wash_noise(q * 8.47 + 48.6);
	float fleck = noise(q * 167.3);
	float streak = offset + (eddy - 0.43) * 0.193;
	float halo = 1.0 - smoothstep(0.005, 0.251, abs(streak));
	float core = 1.0 - smoothstep(0.006, 0.089, abs(streak + 0.061 * (fleck - 0.5)));
	float crack = 1.0 - smoothstep(0.004, 0.036, abs(streak + 0.016));
	vec3 indigo = mix(vec3(0.171, 0.28, 0.58), vec3(0.32, 0.562, 0.599), eddy);
	vec3 silver = mix(vec3(0.648, 0.805, 0.93), vec3(0.95, 0.755, 0.47), eddy);
	ground = glaze(ground, indigo, weight * (0.15 + 0.56 * halo * eddy));
	ground = glaze(ground, silver, weight * (0.077 * halo + 0.33 * core - 0.207 * crack) * (0.27 + eddy * 0.59 + fleck));
	float speckle = specks(q, 37.1, 0.64, mirrored ? 2.3 : 0.84);
	speckle += specks(q + 2.11, 81.0, 0.49, mirrored ? 1.94 : 0.56) * (0.24 + 0.79 * halo);
	if (halo > 0.05 && !mirrored) {
		speckle += specks(q, 196.8, 0.567, 0.466) * (halo * 0.62 + core * 0.76);
	}
	ground = glaze(ground, mix(silver, vec3(1.0), 0.69), weight * speckle);
	float light = meteor(uv, mirrored ? 6.31 : 1.0);
	return glaze(ground, vec3(1.0, 0.957, 0.811), light * weight * 1.63);
}
