// One formation follows a shallow arc away from the wake. Work out each
// silhouette once per vertex, including the pauses between wingbeats.
const int BIRD_COUNT = 3;
varying flat vec4 birds[BIRD_COUNT]; // Center in disc space, half-span, wing stroke.
varying flat vec3 bird_bank;
varying flat vec3 bird_opacity;

vec4 bird_pose(float i, float t, float span, vec2 normal) {
	float seed = 0.98 + 1.93 * i;
	float progress = clamp(0.025 + 1.19 * dissolve, 0.0, 1.0);
	float spread = clamp(span / 14.0, 0.82, 1.0);
	float rear = i == 0.0 ? 0.0 : (i == 1.0 ? 2.35 : 1.67);
	float offset = i == 0.0 ? 0.0 : (i == 1.0 ? 1.42 : -1.19);
	float y = rim + span * (0.215 + 0.75 * progress) - rear * spread;
	float x = (offset - 2.63 * sin(PI * progress)) * spread + 0.27 * sin(5.6 * t + seed);
	vec2 center = launch_pose.xy + heading * y + normal * x;

	float wing = (0.77 - 0.10 * i) * (1.0 - 0.39 * t) * (0.60 + 0.40 * smoothstep(0.0, 0.18, t));
	float beat = sin(flight_time * (8.8 + 0.23 * i) + seed);
	float glide = smoothstep(-0.45, 0.46, sin(flight_time * 1.53 + seed * 0.43));
	return vec4(center, wing, mix(beat, 0.21, glide));
}

// Two tapered strokes meet at the body, with just a sliver of reflected light.
vec4 flock(vec2 p, float aa) {
	vec4 ink = vec4(0.0);
	for (int i = 0; i < BIRD_COUNT; i++) {
		vec4 bird = birds[i];
		vec2 q = p - bird.xy;
		float wing = bird.z;
		if (bird_opacity[i] <= 0.0 || dot(q, q) > 2.0 * wing * wing) {
			continue;
		}
		q.y = -q.y + bird_bank[i] * q.x + wing * bird.w * 0.034;
		float a = abs(q.x) / wing;
		float curve = a * (1.20 - 1.05 * a + bird.w * (0.42 + 0.27 * a));
		float d = q.y - wing * curve;
		float feather = max(1.23 * aa, 0.145 * wing) * (1.0 - 0.83 * a);
		float edge = max(abs(d) - feather, abs(q.x) - wing);
		edge = min(edge, length(q * vec2(1.34, 0.94)) - 0.16 * wing);
		float body = cover(edge, 1.38 * aa);
		float contour = max(abs(d - 0.70 * feather) - 0.021, abs(q.x) - wing);
		float silver = cover(contour, 1.35 * aa) * smoothstep(0.0, 0.46, a);
		vec3 color = mix(pearl(), light_theme ? lapis() : jade(), 0.245 * float(i));
		color = mix(color, light_theme ? vec3(0.75, 0.42, 0.13) : vec3(1.0, 0.865, 0.54), silver * 0.44);
		ink = over(wash(color, bird_opacity[i] * (body + silver * 0.22)), ink);
	}
	return ink;
}
