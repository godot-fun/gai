// Ten patches share the butterfly's hinge: two pairs of wings, streamers,
// antennae and the two halves of the body. The tips trail the root of each stroke.
vec3 butterfly(vec4 cue, float part, vec2 uv, out vec3 hue, out float power) {
	float t = cue.y;
	float s = cue.z;
	float u = uv.x;
	float v = uv.y;
	float side = mod(part, 2.0) * 2.0 - 1.0;
	float row = floor(part * 0.5);
	float beat = t * 2.65 + 0.61 * sin(t * 1.35) + s * 4.0;
	float lift = 0.28 + 0.64 * sin(beat - u * 0.68 - row * 0.36 - v * 0.32);
	lift += 0.135 * sin(beat * 2.0 + v * 2.0);
	power = 1.0;
	vec3 p = vec3(0.0);
	if (part < 4.0) {
		vec2 tip;
		if (row < 0.5) {
			tip = bezier(vec2(0.649, -0.376), vec2(0.655, -0.126), vec2(0.498, 0.032), vec2(0.28, 0.016), v);
			p.y = -0.033 * (1.0 - u) - 0.049 * sin(PI * u) * (1.0 - 1.57 * v);
		} else {
			tip = bezier(vec2(0.413, 0.018), vec2(0.362, 0.305), vec2(0.142, 0.39), vec2(0.047, 0.2), v);
			tip.y += 0.114 * exp(-pow(abs(v - 0.61) * 23.0, 1.32));
			p.y = 0.012 * (1.0 - u);
		}
		float scallop = abs(sin(PI * v * (10.0 - row * 2.0)));
		tip *= 1.0 - (0.023 + 0.042 * row) * scallop;
		p.xy += u * tip;
		p.z = 0.024 * sin(PI * v) * sin(PI * u) + u * 0.018 * sin(16.0 * v - beat);
		vec3 blue = mix(vec3(0.025, 0.41, 1.0), vec3(0.66, 0.058, 1.0), s);
		vec3 aqua = mix(vec3(0.064, 1.0, 0.78), vec3(0.08, 0.72, 1.0), s);
		float iridescence = 0.5 + 0.5 * cos(u * 6.11 + v * 2.7 + row + lift * 1.8);
		hue = mix(blue, aqua, iridescence);
		hue = mix(hue, vec3(1.0, 0.36, 0.082), smoothstep(0.45, 1.0, row * v + 0.55 * row - u * 0.72));
		power = smoothstep(0.018, 0.14, u) * (0.82 + 0.18 * cos(beat + side * 0.7));
	} else if (part < 6.0) {
		lift = (0.28 + 0.64 * sin(beat - 1.18) + 0.135 * sin(2.0 * beat + 0.88)) * (1.0 - 0.9 * u);
		p.xy = bezier(vec2(0.165, 0.201), vec2(0.41, 0.52), vec2(0.448, 0.085), vec2(0.78, 0.206), u);
		p.y += u * 0.115 * sin(u * 6.8 - t * 2.3) + (v - 0.5) * (0.041 + 0.191 * u);
		p.z = u * 0.042 * sin(5.2 * u + t * 1.2);
		hue = mix(vec3(0.91, 0.39, 0.95), COLD, u);
		power = (1.0 - smoothstep(0.28, 1.0, u)) * smoothstep(0.0, 0.16, u);
	} else if (part < 8.0) {
		p.xy = bezier(vec2(0.003, -0.064), vec2(0.023, -0.174), vec2(0.186, -0.239), vec2(0.122, -0.172), u);
		p.y += (v - 0.5) * 0.018 + 0.028 * u * sin(beat * 0.71 + u * 3.73);
		p.z = -0.022;
		hue = vec3(1.0, 0.6, 0.22);
	} else {
		p.y = side * u * (side < 0.0 ? 0.091 : 0.189);
		p.x = (v - 0.5) * (0.032 - 0.021 * u + 0.003 * sin(u * 46.0)) * sqrt(1.0 - u * u);
		p.z = 0.04;
		hue = mix(vec3(1.0, 0.63, 0.24), vec3(0.96, 0.34, 0.088), u);
		power = 1.0 - smoothstep(0.82, 1.0, u);
	}
	if (part < 6.0) {
		p.xz = turn(lift) * p.xz;
	}
	p.x *= side;
	p.xz = turn(0.24 * sin(t * 1.01 + s)) * p.xz;
	p.yz = turn(0.12 * sin(t * 1.28 + 1.3)) * p.yz;
	p.xy = turn(0.103 * sin(t * 1.2 + s * 5.0)) * p.xy;
	// Keep the near wing clear of the frame during the fastest part of a beat.
	float fit = min(0.974 - 0.068 * max(0.0, sin(beat - 0.67)), extent.x * 0.711);
	p.xy *= fit / (1.0 - p.z * 0.216);
	return p;
}

vec3 butterfly_light(float part, vec2 uv, vec3 color) {
	float u = uv.x;
	float v = uv.y;
	vec3 gold = vec3(1.0, 0.52, 0.114);
	if (part >= 8.0) {
		return color * (0.45 + 0.35 * cos(46.0 * u)) * exp(-abs(v - 0.5) * 6.0);
	}
	if (part >= 6.0) {
		vec2 head = vec2((u - 0.959) * 24.0, (v - 0.5) * 2.0);
		return color * (0.65 * line(v - 0.5, 0.072) + 1.7 * exp(-dot(head, head) * 4.36));
	}
	if (part >= 4.0) {
		float curl = v - 0.5 + 0.16 * sin(u * 12.0 - age * 2.6);
		float strands = noise(vec2(3.0 * u, curl * 58.0));
		return color * (0.67 * line(curl, 0.018) + 0.38 * line(curl + 0.11, 0.012) + 0.36 * strands * strands * exp(-abs(curl) * 5.0));
	}
	float lower = floor(part * 0.5);
	float fold = turbulence(vec2(3.7 * u - 0.32 * flow_time, v * 18.0));
	float ridge = v * (10.0 - lower * 2.0) + 0.46 * sin(u * 3.1) * sin(v * 4.4 + u * 1.76);
	float vein = abs(sin(PI * ridge));
	float bead = length(vec2((u - 0.841) * 17.8, (fract(ridge) - 0.5) * (3.58 - 0.88 * cos(11.6 * v))));
	float film = 0.04 + 0.09 * fold + 0.081 * pow(1.0 - vein, 2.0);
	film *= exp(2.1 * (fold - 0.47)) * (0.29 + 0.71 * smoothstep(0.1, 0.4, u));
	film *= 1.0 - 0.81 * smoothstep(0.65, 0.79, u);
	float veins = line(vein, 0.055) + 0.41 * line(vein - 0.17, 0.033);
	float spine = u - 0.69 - 0.063 * vein - (fold - 0.5) * 0.04;
	float scales = noise(vec2(127.0 * u, 79.0 * v));
	float silk = line(spine, 0.008) * 0.37 + 0.31 * line(spine + 0.05, 0.0035);
	silk += line(min(v, 1.0 - v), 0.006) * 0.77 + line(1.0 - u, 0.008) * 0.67;
	silk += line(0.953 - u + 0.01 * vein, 0.004) * 0.38;
	float spots = 0.59 * line(bead - 0.79, 0.065) + 0.23 * line(bead - 0.62, 0.081);
	spots *= 0.8 + 0.43 * cos(11.6 * v + 0.48);
	spots += 0.52 * exp(-bead * bead * 18.0);
	silk += smoothstep(0.67, 0.93, scales) * smoothstep(0.56, 0.98, u) * 0.24;
	silk += 0.063 * line(vein - 0.58 - 0.31 * sin(9.1 * u), 0.058);
	float filament = noise(vec2(6.0 * u - age, 162.0 * v + 3.0 * fold));
	vec3 tint = mix(color, vec3(0.8, 0.99, 1.0), 0.16 + 0.26 * filament);
	vec3 light = color * film * (0.23 + 1.37 * filament + 0.68 * scales * scales);
	light += tint * veins * (0.28 + 0.18 * fold);
	light += mix(gold, tint, 0.58 + 0.38 * cos(v * 5.0)) * silk;
	return light + mix(gold, tint, lower * 0.96) * spots;
}
