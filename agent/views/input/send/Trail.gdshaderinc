// A pair of tapered pressure arcs clear the wingtips during launch.
vec4 breeze(vec2 trail, float aa) {
	float t = clamp((travel - 0.09) / 0.43, 0.0, 1.0);
	float live = smoothstep(0.0, 0.27, t) * (1.0 - smoothstep(0.50, 1.0, t));
	float ink = 0.0;
	vec2 p = vec2(abs(trail.x), trail.y);
	for (int i = 0; i < 2; i++) {
		float k = float(i);
		float u = clamp(t - 0.044 * k, 0.0, 1.0);
		float sweep = 1.0 - (1.0 - u) * (1.0 - u);
		float height = 0.64 + 1.15 * sweep - 0.42 * k;
		float length_y = (0.46 + 1.08 * sweep) * (1.0 - 0.19 * k);
		float behind = (height - p.y) / length_y;
		float x = 0.77 + (0.93 + 0.51 * k) * sweep - 0.24 * behind * behind + 0.12 * behind;
		float d = abs(p.x - x);
		float shape = smoothstep(-1.0, -0.12, behind) * (1.0 - smoothstep(0.0, 1.0, behind));
		float ray = cover(d - (0.042 - k * 0.013) * shape, aa) * shape;
		ink += (0.85 * ray + 0.37 * exp(-13.0 * d) * shape) * (1.0 - 0.18 * k);
	}
	float strength = clamp(ink * live * smoothstep(1.02, 1.22, length(trail)), 0.0, 1.0);
	vec3 hue = light_theme ? accent.rgb : mix(accent.rgb, vec3(0.90, 1.0, 1.0), strength * 0.77);
	return vec4(hue, 1.0) * strength;
}

// Each point fades in turn, from the button rim to the screen edge. Overlap
// adjacent sections so the receding tail has a soft, feathered end.
float dissolve_at(float y) {
	float along_path = clamp((y - rim) / max(0.01, exit_distance - rim), 0.0, 1.0);
	return clamp(2.0 * dissolve - along_path, 0.0, 1.0);
}

// Different phases and tempos let individual stars pulse as they drift away.
float scintillation(float t, vec3 seed) {
	float phase = fract(7.3 * seed.x + 3.8 * seed.y);
	return 0.5 + 0.5 * sin(TAU * (phase + (2.25 + 1.25 * seed.z) * t));
}

// Follow each strand separately. Bend the sampling grid forward with the
// spreading stars so only four nearby cells need to be evaluated per strand.
vec2 scatter(vec2 p, float head, float aa, float wing) {
	float pitch = clamp((exit_distance - rim) / 68.0, 0.24, 0.46);
	float cell = floor((p.y - rim - 0.24 * abs(p.x)) / pitch);
	vec2 lights = vec2(0.0);
	for (int i = -2; i <= 1; i++) {
		float index = cell + float(i);
		vec3 seed = fract((index + 1.0) * vec3(0.81917, 0.67104, 0.54970) + wing * vec3(0.17, 0.31, 0.23));
		// Keep spawn points evenly spaced but break up parallel rows in the drift.
		seed.y = fract(seed.y + seed.x * seed.z * 17.83);
		float y = rim + (index + 0.18 + 0.64 * seed.x) * pitch;
		float release = dissolve_at(y);
		if (y < rim || y > exit_distance || release <= 0.0 || release >= 1.0) {
			continue;
		}
		float t = clamp((release - 0.08 * seed.z) / (0.82 + 0.10 * seed.x), 0.0, 1.0);
		float life = smoothstep(0.0, 0.15, t) * (1.0 - smoothstep(0.46, 1.0, t));
		float drift = (seed.y * 2.0 - 1.0) * t * (6.7 - 2.4 * t) + wing * 0.29 * sin(TAU * t * (0.65 + 0.55 * seed.x));
		float x = wing * strand_offset(y, head) + drift;
		float forward = 0.24 * abs(drift) + pitch * t * (0.28 + 0.47 * seed.z);
		vec2 q = p - vec2(x, y + forward);
		float pulse = scintillation(t, seed);
		float glint = step(0.63, seed.z) * smoothstep(0.57, 1.0, pulse) * sqrt(life);
		float size = max(1.2 * aa, 0.032 + 0.043 * seed.z) * mix(0.42, 1.0, life) * (0.76 + 0.33 * pulse);
		// Fine distant dust, sharp middle-distance flares and a few sparks
		// that grow out of focus as they approach the viewer.
		float near_lens = smoothstep(0.86, 0.99, seed.y) * smoothstep(0.08, 0.80, t);
		size *= mix(0.69, 1.0, smoothstep(0.0, 0.34, seed.z));
		float core = cover(length(q) - size - 0.15 * near_lens, aa + 0.16 * near_lens);
		core *= 1.0 - 0.71 * near_lens;
		vec2 s = abs(vec2(q.x - q.y, q.x + q.y)) * 0.7071;
		float star = cover(max(s.x, s.y) + 2.65 * min(s.x, s.y) - 0.33 * glint, aa);
		float light = max(core, star * glint * (1.0 - near_lens)) + (0.36 + 0.64 * glint) * exp(-10.0 * length(q));
		lights += (seed.x > 0.67 ? vec2(0.0, 1.0) : vec2(1.0, 0.0)) * light * life * (0.25 + 0.75 * pulse);
	}
	return lights;
}

// One local cell per spark, with a second, finer layer between the large stars.
float stardust(vec2 p, float head, float span, float lane, float aa) {
	float pitch = 2.88 / lane;
	float index = floor(p.y / pitch);
	float seed = fract((index + lane) * 0.618034);
	float y = (index + 0.49 + 0.29 * (seed - 0.5)) * pitch;
	float age = (head - y) / span;
	float life = smoothstep(0.0, 0.20, age) * (1.0 - 0.67 * smoothstep(0.24, 0.96, age));
	// Sample at the spark's center so it drifts and fades as one piece.
	float release = dissolve_at(y);
	life *= 1.0 - smoothstep(0.16 + 0.20 * seed, 0.88 + 0.12 * seed, release);
	float drift = 0.29 + 0.78 * fract(seed * 3.7) + 0.78 * age + 0.10 * after_exit + 0.56 * release;
	drift *= sign(seed - 0.5);
	vec2 q = abs(p - vec2(drift, y));
	float d = lane > 1.0 ? length(q) : star_distance(q);
	float size = (0.21 + seed * 0.16) * life / lane;
	return life * (cover(d - size, aa * 1.5) + 0.29 * exp(-7.0 * length(q)));
}

// The disturbance only bends the sampling grid for loose particles. The
// undissolved ribbon and the star on its way to the pilot stay on course.
vec2 stir_dust(vec2 point) {
	vec2 side_axis = vec2(-heading.y, heading.x);
	vec2 cursor = stir.xy - launch_pose.xy;
	vec2 offset = point - vec2(dot(cursor, side_axis), dot(cursor, heading));
	vec2 speed = vec2(dot(stir.zw, side_axis), dot(stir.zw, heading));
	float influence = 1.0 - smoothstep(0.25, 3.8, length(offset));
	vec2 drag = mix(offset * 0.22, -offset * 0.44, length(speed)) - speed * 1.12;
	return point + drag * influence * smoothstep(0.0, 0.06, dissolve);
}

// Two wingtip streams open out, twist around one another and disperse into stars.
vec4 wake(vec2 p, float head, float aa) {
	vec4 vapor = vec4(0.0);
	float behind = head - p.y;
	if (behind > -1.0 && abs(p.x) < (dissolve > 0.0 ? TRAIL_HALF_WIDTH : 3.0) && p.y > rim - 0.15) {
		// Both strands meet the rim. Distance softens their light but never
		// erases the start of a long flight, even on very wide windows.
		float span = exit_distance + EXIT_MARGIN;
		float age = behind / span;
		float from_rim = p.y - rim;
		float fade = smoothstep(0.0, 0.27, behind) * (1.0 - 0.42 * smoothstep(0.04, 0.93, age));
		fade *= 1.0 - smoothstep(0.0, 0.365, dissolve_at(p.y));
		float twist = strand_offset(p.y, head);
		vec2 d = abs(vec2(p.x - twist, p.x + twist));
		// The depth is a quarter turn out of phase with the silhouette.
		// Brighten and broaden the nearer fold as the ribbons trade places.
		float z = sin(strand_phase(p.y, head));
		vec2 front = 0.5 + 0.5 * vec2(z, -z);
		vec2 width = (0.027 + front * front * 0.066) * fade;
		vec2 rays = vec2(cover(d.x - width.x, aa), cover(d.y - width.y, aa));
		vec2 sheen = 0.5 + 0.5 * cos(vec2(0.0, 2.6) + p.y * 1.38 - 5.0 * (travel + after_exit));
		vec2 glow = exp(-d * (6.0 - 2.8 * front)) * (0.24 + 0.33 * front);
		vec2 ribbons = (rays * 0.74 + glow) * fade * (0.61 + front * 0.34 + 0.31 * sheen * sheen);
		ribbons *= 1.0 - rays.yx * (1.0 - front) * 0.55;
		vec3 ice = mix(accent.rgb, vec3(0.59, 0.47, 1.0), 0.82);
		vec3 blue = mix(accent.rgb, vec3(0.34, 0.72, 1.0), 0.54);
		vec3 hue = mix(accent.rgb, blue, smoothstep(0.10, 0.81, age));
		vec3 color = hue * ribbons.x + ice * ribbons.y;
		color += vec3(dot(rays * fade, 0.12 + 0.25 * front + 0.21 * sheen));
		float stars = stardust(p, head, span, 1.0, aa);
		float dust = stardust(p, head, span, 2.57, aa);
		if (dissolve > 0.0) {
			vec2 loose = stir_dust(p);
			vec2 shed = scatter(loose, head, aa, 1.0) + scatter(loose, head, aa, -1.0);
			stars += shed.x;
			dust += shed.y;
		}
		color += mix(hue, vec3(1.0), 0.75) * stars + vec3(1.0, 0.76, 0.39) * dust;
		float intensity = ribbons.x + ribbons.y + stars + dust;
		if (light_theme) {
			// Keep overlapping sparks legible against the light surface.
			color = mix(color, (hue * (ribbons.x + stars) + ice * ribbons.y + vec3(0.96, 0.48, 0.10) * dust) * 0.74, 0.82);
			color /= max(1.0, intensity);
		}
		// Start the wake at the rim so it never shines across the pilot's eyes.
		vapor = vec4(color, min(1.0, intensity)) * smoothstep(-0.15, 0.08, from_rim);
	}
	// A momentary lens star marks takeoff and another skims the edge as the nose exits.
	float along = travel < 0.5 ? 1.24 : exit_distance;
	float flash = travel < 0.5 ? 1.0 - smoothstep(0.0, 0.15, abs(travel - 0.25))
			: smoothstep(0.93, 1.0, travel) * (1.0 - smoothstep(0.0, 0.36, after_exit));
	vec2 delta = abs(p - vec2(0.0, along));
	if (flash > 0.0 && delta.y < 2.0) {
		float crosslight = exp(-delta.x * 1.12 - delta.y * 17.0) + exp(-delta.x * 15.0 - delta.y * 1.98);
		float flare = min(1.0, crosslight + 0.58 * exp(-2.6 * length(delta))) * flash;
		vec3 light = light_theme ? accent.rgb : mix(accent.rgb, vec3(1.0), 0.62);
		vapor = vapor * (1.0 - flare) + vec4(light, 1.0) * flare;
	}
	return vapor;
}
