// The same coarse pools and fine grain as the ink in the sidebar.
float hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise_ink(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}

float pigment(vec2 p) {
	return 0.55 * noise_ink(p) + 0.30 * noise_ink(p * 2.63 + 9.5) + 0.15 * noise_ink(p * 6.71);
}

vec4 wash(vec3 color, float alpha) {
	return vec4(color, 1.0) * clamp(alpha, 0.0, 1.0);
}

vec4 over(vec4 top, vec4 bottom) {
	return top + bottom * (1.0 - top.a);
}

// On light paper the bright ridges become strokes of darker pigment.
vec3 azure() {
	return mix(mineral.rgb, accent.rgb, 0.32);
}

vec3 lapis() {
	return mix(azure(), vec3(0.14, 0.28, 0.35), 0.52) * (light_theme ? 0.62 : 1.0);
}

vec3 pearl() {
	return light_theme ? mix(lapis(), vec3(0.10, 0.33, 0.37), 0.41) : mix(azure(), vec3(0.90, 0.99, 1.0), 0.82);
}

vec3 jade() {
	return light_theme ? mix(azure(), lapis(), 0.49) : mix(azure(), vec3(0.60, 0.97, 0.92), 0.52);
}

// Two short arcs peel off the wingtips as the folds spring open.
vec4 breeze(vec2 p, float aa) {
	float t = (travel - 0.09) / 0.43;
	float v = (p.y - 1.0) / 1.28;
	float width = 0.06 * (1.0 - smoothstep(0.15, 0.95, v));
	float d = abs(abs(p.x) - (0.93 + 0.73 * t) - (0.11 + 0.32 * v - 0.63 * v * v));
	float lift = smoothstep(0.0, 0.28, t) * (1.0 - smoothstep(0.4, 1.0, t));
	float taper = smoothstep(-0.14, 0.25, v) * (1.0 - smoothstep(0.36, 1.0, v));
	return wash(jade(), 0.49 * cover(d - width, aa) * lift * taper);
}

// The still-wet stroke moves with the plane. The diluted ink drifts across
// the screen in shallow, horizontal layers, like mist across the lake.
vec4 wake(vec2 p, vec2 point, float aa) {
	float h = p.y - rim;
	float behind = departure.x - p.y;
	float span = max(0.04, exit_distance - rim);
	float u = clamp(h / span, 0.0, 1.0);
	// The first 64% of the fade carries the front from the button to the edge.
	float t = clamp((dissolve - 0.64 * u) / 0.36, 0.0, 1.0);
	if (t >= 1.0 || abs(p.x) >= ink_width) {
		return vec4(0.0);
	}
	// Let the mist spill past both ends, feathering around the glass disc.
	float spread = smoothstep(0.0, 0.40, t);
	float ends = smoothstep(-1.64 * spread, 0.54 + spread, h);
	ends *= smoothstep(0.05 - 1.49 * spread, 0.86 + spread, behind);
	ends *= smoothstep(1.0, 1.27, length(point)) * smoothstep(0.0, 2.5, span);
	if (ends <= 0.0) {
		return vec4(0.0);
	}
	aa /= ink_scale;
	float release = smoothstep(0.0, 1.0, t);
	float pull = smoothstep(0.0, 2.6, behind) * smoothstep(0.0, 0.23, u);
	float bank = (0.36 + 0.74 * pull) * (0.68 + 0.32 * sin(PI * u));
	float offset = 0.53 * sin(7.63 * u - 0.46 * flight_time + 0.21) + 0.21 * sin(13.8 * u - 0.30 * flight_time);
	vec2 normal = vec2(-heading.y, heading.x);
	// A passing cursor only displaces released ink. The spine, plane and birds
	// stay on their own paths even if the mouse crosses them during launch.
	float gust = spread * (1.0 - smoothstep(0.25, 3.6, distance(point, stir.xy)));
	vec2 wind = stir.zw * gust * ink_scale;
	float x = (p.x - dot(wind, normal)) / ink_scale - offset * pull;
	x += release * (1.15 + 0.46 * sin(4.6 * u + flight_time * 0.81));
	float n = pigment(vec2(x * 1.18 + 11.0, h * 0.27 - 0.36 * flight_time));
	float sheet = x + (n - 0.5) * (0.47 * bank + 0.98 * release);
	float wide = bank * (0.46 + 0.56 * n + 0.93 * release);
	vec4 ink = wash(azure(), 0.21 * exp(-1.21 * abs(sheet) / wide) * (0.45 + 0.69 * n));

	// Fine dry gaps follow the brush lengthwise, leaving the soft wash below.
	float grain = hash(floor(p * vec2(22.0, 18.0)));
	for (int k = 0; k < 3; k++) {
		float i = float(k);
		float phase = 0.57 * flight_time - 7.9 * u + 1.94 * i + 0.62;
		float wave = sin(phase) + 0.34 * sin(1.6 * phase - 0.59 * flight_time);
		float spine = (0.46 + 0.11 * i) * wave * pull * (1.0 + 2.1 * release);
		float d = sheet - spine - (i - 1.0) * 0.16 * pull;
		float width = 0.07 + bank * (0.17 - 0.035 * i) * (0.40 + 0.60 * n) + 0.48 * release;
		float light = 0.63 + 0.37 * cos(7.2 * u - 0.39 * flight_time + i * 2.05);
		float veil = exp(-abs(d) / (width * 1.78)) * (0.17 + 0.40 * light);
		float strand = 1.0 - smoothstep(0.0, 0.06 + aa + 0.025 * light + 0.38 * release, abs(d));
		float lip = cover(abs(d) - 0.016, aa) * (1.0 - smoothstep(0.02, 0.28, release));
		if (k == 0 && abs(d) < 0.4 && release < 0.3) {
			float fiber = noise_ink(vec2(11.5 * d + 0.37 * n, 0.39 * h));
			float dry = smoothstep(0.30, 0.73, fiber + 0.18 * grain);
			float taper = (1.0 - smoothstep(0.18, 0.40, abs(d))) * (1.0 - smoothstep(0.02, 0.30, release));
			lip *= mix(0.40, 1.0, dry);
			strand += 0.78 * dry * taper * pull;
		}
		float depth = 0.55 + 0.30 * sin(4.5 * u + 0.5 * flight_time + i * 2.08);
		vec3 shade = mix(azure(), jade(), depth);
		vec3 edge = mix(jade(), pearl(), 0.71 * light + 0.22);
		ink = over(wash(shade, 0.47 * veil * (0.64 + 0.67 * n)), ink);
		ink = over(wash(edge, (0.25 * strand + 0.28 * lip) * light * (1.0 - release)), ink);
	}

	float wisps = smoothstep(0.0, 0.34, t) * (1.0 - smoothstep(0.58, 1.0, t));
	if (wisps > 0.0) {
		vec2 world = point - launch_pose.xy - wind;
		world.y += 1.32 * release;
		float haze = pigment(vec2(0.31 * world.x - 0.59 * flight_time, 1.02 * world.y + 0.47 * offset));
		float curl = noise_ink(vec2(world.x * 0.27 - 0.54 * flight_time, 6.72 + world.y * 2.28 + 0.43 * haze));
		float fog = smoothstep(0.21, 0.84, haze + 0.46 * curl - 0.17);
		float radius = bank * 0.8 + release * 2.9 + 0.48;
		float air = exp(-abs(x - 0.71 * (haze - 0.5)) / (0.67 * radius));
		vec3 mist = mix(azure(), pearl(), 0.36 + 0.39 * curl);
		ink = over(wash(mist, (light_theme ? 0.51 : 0.61) * fog * wisps * air), ink);
	}
	float sides = 1.0 - smoothstep(0.68 * ink_width, ink_width, abs(p.x));
	float fade = 1.0 - smoothstep(0.18, 1.05, release - 0.36 * (n - 0.5));
	return ink * (0.90 + 0.13 * grain) * 0.85 * ends * sides * fade * (1.0 - smoothstep(0.92, 1.0, t));
}
