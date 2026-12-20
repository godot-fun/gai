// Five narrow strips per patch carry 190 root-to-leaf paths. Paths sharing
// a prefix make the same turn at each fork. Smaller twigs bend more in the wind.
vec3 tree_path(float index, float u, float across, float t, float s, out float level) {
	float trunk = floor(index / 64.0);
	float path = mod(index, 64.0);
	float x = u * 8.0;
	float random = hash21(vec2(index, 51.76));
	float wind = sin(t * 1.41 + 1.84 * s);
	float h = 0.151 + 0.027 * trunk;
	float base = min(x, 1.0);
	float offset = 0.016 * sin(5.9 * base) + 0.015 * wind * base;
	vec3 p = vec3(offset, -h * base, 0.0);
	float angle = (trunk - 1.0) * 1.15 + 0.081 * wind;
	float yaw = 0.11 * (trunk - 1.0);
	float arc = 0.146 + 0.025 * abs(trunk - 1.0);
	level = 0.0;
	float width = 0.0035;
	float bend = 0.0;
	for (int i = 0; i < 7; i++) {
		float k = float(i);
		float a = clamp(x - 1.0 - k, 0.0, 1.0);
		if (a > 0.0) {
			float address = floor(path / exp2(6.0 - k));
			float seed = hash21(vec2(address + trunk * 127.0, k + 3.1 + floor(7.0 * s)));
			float turn_side = mod(address, 2.0) * 2.0 - 1.0;
			if (i > 0) {
				angle = angle * 0.81 + turn_side * (0.39 + 0.64 * seed);
				yaw = 0.51 * yaw + 0.69 * sin(73.0 * seed);
				arc *= 0.634 + 0.16 * seed;
			}
			float breeze = 0.024 * k * cos(1.58 * t + p.x * 9.7 + 6.0 * seed);
			float b = angle + breeze;
			vec2 branch = vec2(sin(b), -cos(b));
			float kink = (seed - 0.5) * sin(a * PI) * (0.23 + 0.069 * cos(a * 9.0));
			p.xy += (branch * a + vec2(-branch.y, branch.x) * kink) * arc;
			p.z += yaw * a * arc;
			level += a;
			bend = mix(bend, b, smoothstep(0.0, 0.36, a));
			width = mix(width, 0.0035 * pow(0.92, k), a);
		}
	}
	float split = 0.032 + 0.063 * exp(-base * 2.7);
	float strand = 0.88 * sin(17.8 * u + mod(index, 6.0) * 1.05 + random * 0.42 + t * 0.29);
	strand += 0.16 * sin(42.0 * u + random * 41.0 + t * 0.57);
	float thickness = split * exp(-level * 0.43);
	p.xy += axis(bend) * (width * across + strand * thickness);
	p.x *= min(1.39, extent.x * 0.843);
	p.y *= 0.881;
	p.xz = turn(0.26 * sin(t * 0.7 + s)) * p.xz;
	return p;
}

vec3 blossom_tree(vec4 cue, float part, vec2 uv, out vec3 hue, out float power) {
	float t = cue.y;
	float s = cue.z;
	float u = uv.x;
	float v = uv.y - 0.5;
	float spring = smoothstep(3.49, 6.1, t);
	vec3 gold = vec3(1.0, 0.524, 0.18);
	vec3 dusk = mix(vec3(0.85, 0.083, 0.21), vec3(0.298, 0.091, 1.0), s);
	vec3 dawn = mix(vec3(1.0, 0.39, 0.234), vec3(0.02, 0.91, 0.98), s);
	vec3 p;
	if (part < 38.0) {
		float row = min(4.0, floor(uv.y * 5.0));
		float across = (uv.y * 5.0 - row) * (16.0 / 7.0) - 1.0;
		float index = 5.0 * part + row;
		float level;
		p = tree_path(index, u, across, t, s, level);
		float seed = hash21(vec2(index, 49.1));
		float front = 0.208 + 0.982 * smoothstep(1.947, 5.92, t + 0.47 * seed);
		float bud = smoothstep(0.5, 0.93, u);
		float leaf = 0.5 + 0.5 * sin(28.0 * p.x - 11.2 * p.y + t * 1.5 + seed * 2.0);
		vec3 bark = mix(gold, mix(dawn, vec3(1.0), 0.32), 0.77 * seed);
		hue = mix(bark, mix(dusk, dawn, leaf), bud * (0.69 + 0.31 * spring));
		// Zero at both sides of a gap keeps adjacent paths disconnected.
		float cut = 1.0 - smoothstep(0.53, 0.994, abs(across));
		float density = 0.024 + 0.039 * level + 0.74 * pow(level / 7.0, 3.0);
		power = density * cut * smoothstep(u - 0.06, u + 0.073, front);
		power *= 0.82 + 0.42 * p.z + 0.58 * exp(-abs(front - u) * 48.0);
	} else if (part < 44.0) {
		float side = mod(part, 2.0) * 2.0 - 1.0;
		float layer = floor((part - 38.0) * 0.5);
		float arc = 0.14 * (layer + 1.0) + 0.095 * sin(2.1 * t + 6.0 * u);
		float y = 0.082 + (0.24 + 0.43 * u) * (0.17 * layer + v);
		y += 0.059 * sin(15.0 * u + layer + v * 5.68 + t * 0.5);
		p = vec3(side * (0.69 * u + 0.061 * v), y * (1.0 - exp(-7.8 * u)), arc);
		p.y += 0.019 * sin(14.0 * u + 11.0 * v + t * 0.61);
		hue = mix(gold, mix(dawn, dusk, 0.7), smoothstep(0.0, 0.49, u));
		power = (1.0 - smoothstep(0.26, 0.99, u)) * 0.78;
	} else {
		float radius = 0.245 + (part - 44.0) * 0.145 + 0.036 * sin(2.04 * t - part);
		vec2 ring = axis(u * TAU) * (radius + 0.099 * v);
		p = vec3(ring.x, 0.081 + ring.y * 0.15 + 0.003 * sin(112.0 * u), ring.y);
		hue = mix(gold, dusk, 0.51 + 0.47 * cos(34.0 * u + t));
		power = 0.29 - 0.062 * (part - 44.0);
	}
	p.xy /= 1.0 - p.z * 0.29;
	return p;
}

vec3 blossom_tree_light(float part, vec2 uv, vec3 hue) {
	if (part < 38.0) {
		float pulse = 0.5 + 0.5 * cos(19.4 * uv.x - 4.5 * age + part * 0.79);
		float grain = 0.14 + 1.03 * pow(pulse, 4.0);
		float sap = exp(-abs(sin(5.1 * uv.x - 1.97 * age + part * 0.11)) * 14.0);
		float bud = max(0.0, 1.0 - 16.0 * (1.0 - uv.x));
		return hue * (0.163 + grain + sap + bud * 2.61);
	}
	float v = uv.y - 0.5;
	if (part < 44.0) {
		float ripple = v + 0.161 * sin(4.14 * uv.x + flow_time * 0.71 + part);
		float filament = noise(vec2(10.7 * uv.x + part, 71.0 * v + age));
		float streams = 0.37 * line(ripple, 0.007) + 0.27 * line(ripple + 0.083, 0.005);
		return hue * (streams + 0.176 * filament * filament * exp(-abs(ripple) * 6.21));
	}
	return hue * (line(v, 0.047) + 0.37 * line(v + 0.18, 0.031));
}
