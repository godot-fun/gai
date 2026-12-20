// The horizon stays level as the lens rises. Every plane has its own parallax.
// Water is reconstructed later from the light this pass deposits above the shore.
vec3 horizon(vec4 cue, float part, vec2 uv, out vec3 hue, out float power) {
	float t = cue.y;
	float s = cue.z;
	float u = uv.x;
	float v = uv.y;
	float x = u * 2.0 - 1.0;
	float w = abs(x);
	float horizon_y = SHORE - origin.y;
	float width = min(1.093, extent.x * 0.541);
	vec3 ice = mix(vec3(0.042, 0.624, 1.0), vec3(0.414, 0.186, 1.0), s);
	vec3 mint = vec3(0.037, 1.0, 0.656);
	vec3 sand = vec3(1.0, 0.507, 0.152);
	float style = float(staging) * (0.743 + 0.61 * s);
	float arrival = scene_strength;
	float frost = sin(style * 1.97);
	float heat = 0.5 - 0.5 * cos(style * 2.47);
	vec3 scarlet = mix(vec3(1.0, 0.172, 0.081), vec3(0.923, 0.163, 0.654), s);
	ice = mix(ice, scarlet, heat * arrival);
	mint = mix(mint, mix(sand, vec3(0.621, 0.414, 1.0), 0.5 + 0.5 * frost), heat * arrival);
	sand = mix(sand, vec3(0.031, 0.813, 1.0), max(0.0, -frost) * arrival);
	vec3 p;
	float fade = 1.0 - smoothstep(0.572, 0.984, w);
	if (part < 5.0) {
		// Boreal curtains. The dense, sharply folded foot moves faster than the high veil.
		// A whirl still samples the old curtains after the stage changes hands.
		// The heading belongs to the surface itself, so use its stable seed.
		float direction = mix(1.0, -1.0, smoothstep(0.43, 0.57, s));
		float frequency = 4.5 + 1.91 * frost * arrival;
		float fold = x * (frequency + 0.39 * part) + part * 1.27 - 0.417 * t * direction;
		fold += arrival * (style * 0.71 + 1.14 * heat * sin(t * 0.496 + 0.61 * part));
		float sway = 0.128 * sin(fold + 0.68 * cos(4.86 * x + part + t * 0.63));
		float y = -0.157 - 0.035 * part + sway - 0.061 * w + 0.039 * cos(3.97 * fold - t * 0.297);
		float flutter = 0.034 * sin(9.82 * x + t * 1.17 + part * 11.23);
		y += arrival * (0.084 * frost + 0.138 * heat * x);
		float rise = 0.269 + 0.037 * part + 0.132 * cos(fold * 2.3 + 1.1);
		p = vec3(x * width + (flutter + 0.113 * x) * v, y - rise * v - origin.y, 0.0);
		float teal = 0.48 + 0.51 * cos(fold - part - t * 0.27);
		hue = mix(mix(ice, mint, teal), vec3(0.658, 0.093, 1.0), 0.91 * smoothstep(0.065, 0.64, v));
		power = fade * (1.0 - 0.74 * whale_presence) * (0.281 + 0.61 * w) * (0.31 + 0.285 * cos(2.14 * fold + sin(t * 0.81 - x)));
	} else if (part < 10.0) {
		float depth = part - 5.0;
		float scroll = 3.64 * x + 8.93 * depth + s * 42.18 + t * (0.009 + 0.004 * depth);
		float peak = turbulence(vec2(scroll * 1.53, 3.17 + depth));
		float cut = noise(vec2(scroll * 22.8, 2.73 + depth)) - 0.5;
		float ridge = 1.0 - abs(peak - 0.591) * 2.24;
		float height = 0.017 + smoothstep(0.01 + 0.071 * depth, 0.45 + 0.081 * depth, w) * (0.174 - 0.019 * depth);
		height *= 0.51 + 0.716 * ridge * ridge + 0.169 * cut;
		height += 0.041 * (1.0 - 0.24 * depth) + 0.016 * cut;
		height *= 1.0 + 0.39 * arrival * (heat + frost * x);
		p = vec3(x * width, horizon_y - height * (1.0 - v) - 0.009 * (4.0 - depth), 0.0);
		hue = mix(sand, ice, smoothstep(0.07, 0.46, w));
		hue = mix(hue, vec3(0.137, 0.241, 0.87), 0.17 * depth);
		power = fade * (0.82 - 0.095 * depth) * (0.51 + 0.49 * smoothstep(0.063, 0.53, w));
	} else if (part < 14.0) {
		float swell = 0.018 * sin(x * 15.0 + part * 3.6 + 1.13 * t);
		float y = 0.014 * (part - 10.0) + 0.056 * v + 0.067 * w + swell;
		p = vec3(x * width, horizon_y - y, 0.0);
		hue = mix(sand, ice, smoothstep(0.054, 0.49, w));
		power = 0.382 * fade * (1.0 - smoothstep(0.27, 0.92, w));
	} else if (part < 20.0) {
		float stage = fract(0.294 * t + 0.38197 * part);
		float a = 0.438 + 0.084 * sin(part * 12.9 + s);
		float head = 0.71 * sin(part * 3.748 + s * TAU) - 0.95 * (stage - 0.5);
		float altitude = -0.53 + 0.36 * stage + 0.056 * sin(3.78 * part + s * 4.08);
		p = vec3(head + 0.28 * u, altitude - a * 0.28 * u + 0.018 * (v - 0.5) - origin.y, 0.0);
		hue = mix(ice, sand, mod(part, 2.0));
		power = sin(PI * stage) * smoothstep(0.1, 0.47, stage) * (1.0 - smoothstep(0.57, 0.87, stage));
	} else {
		// A skiff gives the mountains a scale. Both sails pivot at a single mast.
		float billow = 0.016 * sin(PI * u) * (0.58 + 0.39 * sin(t * 1.73));
		vec2 q;
		if (part < 22.0) {
			bool mainsail = part < 21.0;
			float beam = mainsail ? 0.053 : -0.036;
			float mast = mainsail ? 0.112 : 0.087;
			q = vec2((0.002 * sign(beam) + v * beam) * u + billow * v, -mast * (1.0 - u) - 0.014);
			q.y -= v * u * 0.011;
		} else {
			q = vec2(0.061 * x, -0.002 - 0.015 * x * x - 0.013 * v * (1.0 - x * x));
		}
		q = turn(0.068 * sin(t * 2.14)) * q;
		float drift = (-0.379 + t * 0.042) * (s > 0.5 ? -1.0 : 1.0);
		drift += 0.234 * arrival * frost;
		q *= 1.0 + arrival * 0.39 * sin(style * 3.19 - 0.341 * t);
		p = vec3(q + vec2(drift, horizon_y), 0.0);
		hue = mix(vec3(1.0, 0.064, 0.018), sand, 0.72 * (1.0 - v));
		power = 0.84;
	}
	p.x -= origin.x;
	return p;
}

vec3 horizon_light(float part, vec2 uv, vec3 hue) {
	float x = 2.0 * uv.x - 1.0;
	float v = uv.y;
	if (part < 5.0) {
		float feet = exp(-v * 17.0);
		float folds = turbulence(vec2(6.31 * x + 0.47 * age, part * 1.83 + v * 0.79));
		float thread = noise(vec2(455.0 * x + folds * 4.19, part * 3.72 + 0.21 * age));
		float ray = 0.12 + 1.83 * pow(thread, 3.0);
		float glow = 0.76 * feet + (ray + 0.17 * folds) * exp(-v * 4.1);
		glow += 0.62 * line(v - 0.038, 0.018);
		return hue * glow * (0.27 + 2.73 * folds * folds) * smoothstep(0.0, 0.035, v);
	}
	if (part < 10.0) {
		float rock = turbulence(vec2(71.73 * x + part * 3.1, v * 2.73));
		float ridge = 0.32 * line(v, 0.023) + 0.18 * exp(-v * 9.51);
		float ice = 1.21 * max(0.0, rock - 0.417) * exp(-v * 3.93);
		float mist = exp(-abs(v - 0.88) * 14.39) * turbulence(vec2(x * 11.7 + age * 0.27, v * 7.16));
		return hue * (0.023 + 0.47 * mist + ice + ridge * (0.23 + rock * 1.7)) * (1.0 - smoothstep(0.91, 1.0, v));
	}
	if (part < 14.0) {
		float y = v - 0.5;
		float fog = turbulence(vec2(x * 6.19 + 0.19 * flow_time + part, v * 1.7));
		return hue * fog * fog * exp(-abs(y) * 4.11);
	}
	if (part < 20.0) {
		vec2 streak = vec2(uv.x * 38.0, 2.0 * v - 1.0);
		float sun = 2.3 * exp(-dot(streak, streak) * 14.4);
		return hue * (line(streak.y, 0.092) * exp(-4.13 * uv.x) + sun);
	}
	float rim = line(1.0 - uv.x, 0.019) + line(v, 0.052) + line(1.0 - v, 0.043);
	float strut = line(sin(16.0 * uv.x), 0.085);
	return hue * (0.266 + 0.253 * strut + 0.35 * rim) + vec3(1.0, 0.826, 0.39) * 0.65 * rim;
}
