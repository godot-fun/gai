// The bell contracts before its trailing arms respond. Each satellite has a
// separate swim phase, scale and orbital depth.
vec3 medusa(vec4 cue, float part, vec2 uv, out vec3 hue, out float power) {
	float animal = part < 26.0 ? 0.0 : 1.0 + floor((part - 26.0) / 11.0);
	float id = animal > 0.0 ? mod(part - 26.0, 11.0) : part;
	float t = cue.y * (1.0 + animal * 0.16) + 2.4 * animal;
	float salt = cue.z;
	float u = uv.x;
	float v = uv.y;
	float beat = 2.33 * t;
	float swim = 0.5 + 0.5 * sin(beat + 0.72 * sin(beat));
	float width = 0.265 + 0.065 * swim;
	float height = 0.303 - 0.077 * swim;
	vec3 blue = mix(vec3(0.29, 0.083, 1.0), vec3(0.75, 0.052, 0.96), salt);
	vec3 mint = vec3(0.012, 0.95, 0.94);
	vec3 amber = mix(vec3(1.0, 0.38, 0.121), vec3(1.0, 0.29, 0.55), salt);
	vec3 p;
	power = 1.0;
	if (id < 1.5) {
		float angle = u * TAU + 0.29 * t;
		float pulse = sin(8.0 * u * TAU + 0.72 * t);
		float theta = v * 1.71;
		float flounce = sin(16.0 * u * TAU + 0.64 * sin(beat + 5.0 * v));
		float edge = smoothstep(0.72, 1.0, v);
		float r = width * sin(theta) * (1.0 + 0.023 * pulse - 0.052 * edge);
		p.xz = axis(angle) * (r + 0.006 * edge * flounce);
		p.y = -height * cos(theta) - 0.064 + 0.027 * edge * pulse + 0.014 * edge * flounce;
		p.y += 0.027 * sin(beat - 4.06 * v) * v;
		if (id < 0.5) {
			hue = mix(blue, mint, smoothstep(0.062, 0.91, v + pulse * 0.17));
			power = 0.77 + 0.97 * p.z;
		} else {
			p *= vec3(0.81, 0.76, 0.81);
			p.y += 0.034 + 0.015 * pulse;
			hue = mix(amber, blue, 0.5 - 0.5 * pulse);
			power = 0.63 + 0.81 * p.z;
		}
	} else {
		bool veil = id < (animal > 0.0 ? 4.0 : 8.0);
		float seed = hash21(vec2(part, 17.12));
		float angle = 2.39996 * id + t * 0.29;
		float stem = width * (veil ? 0.24 : 0.84);
		float lag = beat - 5.6 * u;
		float reach = (veil ? 0.47 : 0.581) * (0.86 + 0.47 * seed);
		p.xz = axis(angle) * (stem * (1.0 - u * 0.62));
		p.y = -0.055 + u * reach + 0.035 * sin(lag + angle) * u;
		p.x += 0.157 * sin(0.98 * t - u * 3.61) * u + 0.072 * sin(lag + angle) * (0.27 + u);
		p.z += (0.027 + 0.094 * u) * cos(lag * 1.41 + angle);
		if (veil) {
			float ruffle = 0.61 + 0.39 * sin(32.0 * u + angle + 1.46 * sin(14.0 * u - beat));
			float breadth = (0.042 + 0.062 * ruffle) * (v - 0.5) * (1.0 - u * u);
			p.xz += axis(10.0 * u + angle + 1.41 * lag) * breadth;
			p.y += 0.39 * breadth * cos(43.0 * u - beat);
			hue = mix(amber, blue, 0.55 + 0.41 * cos(angle + 5.8 * u - beat));
		} else {
			p.x += (v - 0.5) * 0.023 + 0.016 * sin(lag * 2.84 + id);
			hue = mix(mint, blue, 0.51 - 0.49 * sin(angle + t * 0.49 + u * 3.0));
		}
		power = (0.69 + 0.35 * seed + p.z) * (1.0 - smoothstep(0.46 + 0.24 * seed, 1.0, u));
	}
	p.yz = turn(0.28 + 0.195 * sin(t * 0.87)) * p.yz;
	p.xy = turn(0.32 * sin(0.94 * t + 4.5 * salt) + 0.19) * p.xy;
	if (animal > 0.0) {
		float side = animal == 1.0 ? 1.0 : -1.0;
		p *= 0.312 + side * 0.05;
		p.x += side * (0.546 + 0.113 * sin(t * 0.67));
		p.y += side * 0.172 + 0.139 * cos(t * 0.73) + 0.042 * sin(beat);
		p.z -= 0.124;
		power *= smoothstep(1.06, 1.54, extent.x) * 0.49;
	} else {
		p.xy *= 0.955 + 0.168 * portrait_amount();
	}
	p.xy /= 1.0 - p.z * 0.35;
	return p;
}

vec3 medusa_light(float part, vec2 uv, vec3 hue) {
	float id = part < 26.0 ? part : mod(part - 26.0, 11.0);
	float u = uv.x;
	float v = uv.y;
	vec3 pearl = vec3(0.84, 0.929, 1.0);
	if (id < 1.5) {
		float phi = u * TAU;
		float fluid = turbulence(vec2(cos(phi) * 5.1 - v * 2.1, sin(phi) * 6.0 + v * 8.0 - age * 0.67));
		float vein = phi * (8.0 + 2.0 * id) + sin(phi * 16.0 + v * 4.48) * 0.43 * v;
		float rib = line(sin(vein), 0.057) + 0.42 * line(abs(sin(vein)) - 0.29, 0.046);
		float lace = line(v - 0.923 - 0.042 * cos(2.0 * vein), 0.009);
		lace += 0.77 * line(v - 0.998, 0.015) + 0.23 * line(v - 0.79 + 0.8 * (fluid - 0.52), 0.012);
		float cells = noise(vec2(68.0 * u, 36.0 * v + 3.0 * fluid));
		float skin = (0.033 + 0.092 * fluid * fluid + 0.15 * pow(cells, 6.0));
		float spark = pow(max(0.0, cos(vein * 6.0)), 5.0) * exp(-abs(v - 0.841) * 34.0);
		float ray = 0.74 + 0.65 * cos(5.7 * v - age * 2.32);
		vec3 light = hue * (skin + 0.36 * rib * ray * smoothstep(0.013, 0.47, v));
		return light + mix(hue, pearl, 0.33) * (0.66 * lace + 1.2 * spark);
	}
	float wave = 0.5 + 0.5 * cos(12.4 * u - age * 3.69 - part);
	if (id < (part < 26.0 ? 8.0 : 4.0)) {
		float filaments = noise(vec2(11.0 * u - age, v * 29.0 + 1.9 * wave));
		float ruffles = line(v - 0.068, 0.024) + line(0.938 - v, 0.017);
		return hue * (0.061 + 0.23 * filaments * filaments + 0.38 * ruffles) * (0.6 + wave);
	}
	float beads = pow(max(0.0, cos(u * 133.0 - 2.0 * age + part)), 9.0);
	float y = v - 0.5;
	return hue * (0.54 * line(y, 0.041) + beads * (0.31 + wave) * line(y, 0.168)) * (0.47 + wave);
}
