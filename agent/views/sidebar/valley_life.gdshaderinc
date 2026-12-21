// The lake's three-minute cycle has six visits, with quiet intervals between them.
// Compute the paths at the corners of the background quad, not at every pixel.
const int BIRD_COUNT = 3;
varying flat vec4 birds[BIRD_COUNT];
varying flat float flock_opacity;

// Position, wing stroke and bank of one bird. Short bursts of flapping give
// way to glides, with the two smaller birds falling a little behind.
vec4 flight(float i, float t, float seconds, float visit, bool lunar) {
	float seed = i * 2.4 + visit * 1.7;
	float spacing = 0.062 + 0.015 * sin(visit * 1.8);
	float x = 0.10 + 1.06 * t - i * spacing + 0.008 * sin(seconds + seed);
	if (mod(visit, 2.0) > 0.5) {
		x = 1.0 - x;
	}
	float beat = sin(seconds * (11.0 + 0.57 * i) + seed);
	float glide = smoothstep(-0.45, 0.38, sin(seconds * 1.7 + seed * 0.32));
	float stroke = mix(beat, 0.16, glide);
	float y = 0.40 + 0.086 * x + 0.044 * sin(6.2 * x - 0.45 + visit * 2.1);
	y += 0.065 * smoothstep(0.68, 0.98, x);
	if (lunar) {
		// Every third crossing skims the bright lower arc, alternating directions.
		// Ease back onto the valley route before reaching either ridge.
		float dx = x - SKY_SOURCE.x;
		float arc = SKY_SOURCE.y - 0.54 * MOON_RADIUS - 0.19 * dx;
		float low = 0.41 - 0.011 * cos(visit * PI) + 0.10 * dx;
		y = mix(mod(visit, 3.0) < 0.5 ? arc : low, y, smoothstep(0.0, 0.40, abs(dx)));
	}
	// Fan out over a full list so one long title cannot hide the whole flock.
	float spread = mix(1.85, 1.0, valley_clearance(rect_size.y - y * span));
	y += (i == 1.0 ? 0.036 : -0.011 * i) * spread * cos(visit * PI);
	y += 0.007 * sin(1.4 * seconds + seed) - 0.0016 * stroke;
	return vec4(x, y, stroke, 0.23 * sin(1.1 * seconds + seed));
}

void vertex() {
	float cycle = phase * 6.0 / TAU;
	float visit = floor(cycle);
	// Stagger the visits but keep both ends of every 30-second slot quiet.
	float delay = 6.5 - 5.0 * cos(visit * 2.4);
	float seconds = 30.0 * fract(cycle) - delay;
	float duration = 11.5 + 1.3 * cos(visit * 1.9 + 1.1);
	float t = clamp(seconds / duration, 0.0, 1.0);
	flock_opacity = smoothstep(0.0, 0.09, t) * (1.0 - smoothstep(0.84, 1.0, t));
	if (flock_opacity > 0.0) {
		// Separate calls keep the daytime path pixel-identical on D3D12.
		for (int i = 0; i < BIRD_COUNT; i++) {
			birds[i] = night ? flight(float(i), t, seconds, visit, true) : flight(float(i), t, seconds, visit, false);
		}
	}
}

// Return the dark silhouette and the thin upper edge that catches moonlight.
vec2 flock(vec2 p, float px, float clear) {
	float ink = 0.0;
	float silver = 0.0;
	float scale = mix(1.20, 1.0, clear);
	for (int i = 0; i < BIRD_COUNT; i++) {
		vec4 bird = birds[i];
		vec2 q = p - bird.xy;
		float wing = scale * max(0.019 - 0.003 * float(i), px * (4.0 - 0.4 * float(i)));
		if (max(abs(q.x), abs(q.y)) > wing + px) {
			continue;
		}
		q.y -= bird.w * q.x;
		float u = abs(q.x) / wing;
		float curve = u * (1.08 - 0.97 * u + bird.z * (0.27 + 0.21 * u));
		float feather = max(0.57 * px * scale, 0.12 * wing) * (1.0 - 0.70 * u);
		float d = q.y - wing * curve;
		float edge = max(abs(d) - feather, abs(q.x) - wing);
		edge = min(edge, length(q * vec2(1.45, 0.84)) - 0.16 * wing);
		float stroke = 0.86 - 0.09 * float(i);
		ink = max(ink, stroke * (1.0 - smoothstep(-0.74 * px, 0.74 * px, edge)));
		if (night) {
			float contour = max(abs(d - feather - 0.30 * px), abs(q.x) - wing);
			silver = max(silver, stroke * smoothstep(0.07, 0.39, u) * (1.0 - smoothstep(0.0, 1.10 * px, contour)));
		}
	}
	return vec2(ink, silver);
}
