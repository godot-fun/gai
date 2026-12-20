// Reflections read the current frame, including sparks, lights, passing
// animals and architecture. A shallow camera compresses distant wavelets.
vec3 lake_color(vec2 p, float depth, float px) {
	float speed = subject == TUNDRA ? 0.23 : (subject == BEACON ? 1.78 : 0.91);
	float t = voyage.x * speed;
	float d = max(0.0, depth);
	float distance = log(1.0 + 11.0 * d);
	vec2 wave = vec2(p.x / (0.033 + 0.187 * d), distance * 48.0);
	float swell = turbulence(wave * vec2(0.45, 0.076) - t * vec2(0.26, 0.51));
	float ripples = noise(wave * vec2(1.25, 1.37) + vec2(0.0, -3.55 * t) + 2.47 * swell);
	float splinters = noise(wave * vec2(3.7, 4.68) + vec2(t * 0.41, -6.7 * t) + 2.3 * ripples);
	float slope = mix(swell, ripples, 0.6) + 0.13 * splinters - 0.56;
	float bend = min(1.0, d * 66.0) * (0.011 + d * 0.61) * speed;
	vec2 q = vec2(p.x, shoreline() - d * 1.37);
	q += vec2(0.47 * (swell - 0.5), 1.67 * slope) * bend;
	vec2 sample_pos = clamp(vec2(0.5) + q / extent, vec2(0.0), vec2(1.0));
	vec3 reflection = textureLod(strands, sample_pos, 0.34 + 2.1 * d).rgb * 2.44;
	reflection += textureLod(strands, sample_pos, 2.8).rgb * 0.89;
	reflection += textureLod(strands, sample_pos, 5.1).rgb * 0.46;
	float flecks = smoothstep(0.113, 0.368, slope);
	float glitter = square(flecks) * smoothstep(0.34, 0.83, splinters);
	float highlights = exp(-abs(q.x - sun_position().x) / (0.037 + 0.43 * d));
	float shine = 0.041 + 2.8 * glitter;
	float horizon = exp(-abs(depth) / max(0.002, px));
	vec3 sea = reflection * (0.47 + ripples * 0.4 + flecks * 1.36);
	sea += air.rgb * (0.068 * flecks + 0.028 * swell) + nightside.rgb * 0.064;
	sea += daystar.rgb * (shine * highlights + 0.17 * horizon * (swell + highlights));
	if (subject == STAG) {
		vec2 hoof = vec2((0.022 + 0.061 * track()) * mirror_x(), shoreline());
		float age_ring = max(0.0, voyage.y - 0.668);
		float r = length((p - hoof) * vec2(1.0, 3.7));
		float wavefront = r - 0.744 * age_ring;
		float ring = exp(-abs(wavefront) * 97.0) + 0.41 * exp(-abs(wavefront + 0.046) * 133.0);
		sea += daystar.rgb * ring * sin(PI * clamp(age_ring * 3.18, 0.0, 1.0)) * 0.61;
	}
	sea *= 0.37 + 0.63 * exp(-d * 4.53);
	if (echo_kind == UNDERCURRENT) {
		sea = beneath(sea, p, d, slope, t);
	}
	return sea;
}
