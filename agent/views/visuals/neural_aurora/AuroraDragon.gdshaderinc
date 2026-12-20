// One articulated path carries the ridge, scales and legs. A slower travelling
// wave bends the entire body while the whiskers and mane follow the jaw.
vec3 dragon_spine(float u, float t, float s) {
	float b = 5.0 * u;
	vec2 q;
	if (b < 1.0) {
		q = bezier(vec2(0.251, -0.109), vec2(0.493, -0.19), vec2(0.637, -0.018), vec2(0.488, 0.204), b);
	} else if (b < 2.0) {
		q = bezier(vec2(0.488, 0.204), vec2(0.37, 0.382), vec2(0.148, 0.389), vec2(-0.048, 0.162), b - 1.0);
	} else if (b < 3.0) {
		q = bezier(vec2(-0.048, 0.162), vec2(-0.229, -0.056), vec2(-0.06, -0.37), vec2(-0.365, -0.308), b - 2.0);
	} else if (b < 4.0) {
		q = bezier(vec2(-0.365, -0.308), vec2(-0.653, -0.246), vec2(-0.683, 0.156), vec2(-0.461, 0.223), b - 3.0);
	} else {
		q = bezier(vec2(-0.461, 0.223), vec2(-0.286, 0.291), vec2(-0.172, 0.164), vec2(-0.312, 0.057), b - 4.0);
	}
	float surge = 1.89 * t - u * 14.81 + s * 3.15;
	q += vec2(0.028 + 0.021 * sin(PI * u), 0.036) * axis(surge);
	q.y += 0.016 * sin(t * 2.47 - 9.2 * u);
	return vec3(q, 0.111 * cos(2.11 * t - 12.76 * u));
}

float girth(float u) {
	return 0.012 + 0.044 * (1.0 - u * u) + 0.004 * cos(u * 15.1);
}

vec3 dragon(vec4 cue, float part, vec2 uv, out vec3 hue, out float power) {
	float t = cue.y;
	float s = cue.z;
	float u = uv.x;
	float v = uv.y * 2.0 - 1.0;
	float side = mod(part, 2.0) * 2.0 - 1.0;
	vec3 gold = vec3(1.0, 0.554, 0.122);
	vec3 jade = mix(vec3(0.022, 0.959, 0.47), vec3(0.061, 0.76, 1.0), s);
	vec3 teal = mix(vec3(0.012, 0.295, 0.57), vec3(0.33, 0.098, 0.95), s);
	vec3 p;
	power = 1.0;
	if (part < 7.0) {
		p = dragon_spine(u, t, s);
		vec2 tangent = normalize(dragon_spine(u + 0.001, t, s).xy - p.xy);
		vec2 outward = vec2(tangent.y, -tangent.x);
		float width = girth(u);
		float wave = 0.5 + 0.5 * sin(t * 2.1 - u * 13.8);
		if (part < 0.5) {
			p.xy += outward * v * width;
			p.z += sqrt(max(0.0, 1.0 - v * v)) * width;
			hue = mix(teal, jade, 0.33 + 0.43 * wave + 0.21 * v);
			hue = mix(hue, gold, smoothstep(0.42, 0.97, -v));
		} else if (part < 1.5) {
			float fin = 0.071 * (1.0 - 0.89 * u) * (0.43 + 0.57 * wave);
			p.xy += outward * (width * 0.81 + uv.y * fin) + tangent * uv.y * fin * (1.41 + 0.39 * sin(u * 67.0 - t * 2.51));
			hue = mix(jade, gold, uv.y);
		} else {
			float flutter = 0.026 * sin(18.0 * u - 3.64 * t + part * 2.1);
			p.xy += outward * (side * (width + 0.017 * part) + flutter + 0.023 * v);
			power = 0.58 * sin(PI * u);
			hue = mix(jade, teal, 0.19 * part);
		}
		power *= smoothstep(0.0, 0.031, u);
	} else if (part < 15.0) {
		p = dragon_spine(1.0, t, s);
		float f = (part - 10.5) / 3.5;
		float curl = sin(5.5 * u + 3.7 * f - 2.41 * t);
		p.xy += bezier(vec2(0.0), vec2(-0.104, -0.109), vec2(-0.041 + 0.227 * f, -0.17), vec2(0.112 * f, -0.273 + 0.113 * f * f), u);
		p.x += u * (curl * 0.067 + 0.052 * v);
		hue = mix(jade, gold, smoothstep(0.29, 0.969, u));
		power = 1.0 - smoothstep(0.54, 1.0, u);
	} else if (part < 36.0) {
		p = dragon_spine(0.0, t, s);
		vec2 root = normalize(p.xy);
		vec2 q;
		if (part < 15.5) {
			float width = 0.024 + 0.049 * exp(-pow(abs(u - 0.63) * 4.71, 2.0)) + 0.01 * cos(u * 12.57);
			q = vec2(-0.157 + 0.197 * u, width * v - 0.022 * (1.0 - u));
			q.x += 0.018 * v * v;
			hue = mix(jade, gold, smoothstep(0.052, 0.95, abs(v)));
		} else if (part < 16.5) {
			q = bezier(vec2(-0.139, 0.042), vec2(-0.106, 0.076), vec2(0.037, 0.029), vec2(0.067, 0.053), u);
			q.y += v * 0.019 - 0.021 * (1.0 - u) * sin(2.92 * t);
			hue = mix(gold, jade, u);
		} else if (part < 23.0) {
			float tip = clamp(floor((part - 17.0) / 2.0), 0.0, 2.0);
			float reach = tip == 0.0 ? u : 0.069 + 0.263 * tip + u * 0.26;
			q = bezier(vec2(-0.021, -0.036), vec2(0.034, -0.178), vec2(0.14, -0.091), vec2(0.219, -0.226), reach);
			q += vec2(0.039, 0.019) * side;
			q.y -= tip == 0.0 ? 0.0 : 0.083 * u;
			q.y += 0.014 * v * (1.02 - u) / (1.0 + 0.74 * tip);
			hue = mix(gold, vec3(1.0, 0.91, 0.57), u);
		} else if (part < 25.0) {
			q = bezier(vec2(-0.141, 0.008), vec2(-0.283, 0.119 * side), vec2(-0.048, 0.299 * side), vec2(0.261, 0.215 * side), u);
			q.y += 0.021 * v + u * 0.066 * sin(u * 7.56 - 2.86 * t + side);
			hue = gold;
			power = 1.0 - smoothstep(0.58, 1.0, u);
		} else {
			float f = (part - 30.0) * 0.2;
			q = bezier(vec2(-0.019, 0.039 * f), vec2(0.064, 0.136 * f), vec2(0.128, 0.204 * f), vec2(0.293 - 0.104 * abs(f), 0.201 * f), u);
			q.y += 0.034 * v + 0.057 * u * sin(6.14 * u - 2.581 * t + f * 3.26);
			hue = mix(gold, jade, smoothstep(0.21, 0.92, u));
			power = smoothstep(0.0, 0.19, u) * (1.0 - smoothstep(0.34, 1.0, u));
		}
		p.xy += root * q.x + vec2(-root.y, root.x) * q.y;
	} else {
		float leg = floor((part - 36.0) / 6.0);
		float bone = mod(part, 6.0);
		p = dragon_spine(leg < 0.5 ? 0.106 : 0.54, t, s);
		float reach = t * 2.3 + leg * 2.9;
		vec2 elbow = vec2(-0.091, 0.143);
		vec2 wrist = vec2(-0.205 + 0.032 * sin(reach), 0.108 + 0.023 * cos(reach));
		vec2 q;
		if (bone < 1.5) {
			vec2 a = bone < 0.5 ? vec2(0.0) : elbow;
			vec2 b = bone < 0.5 ? elbow : wrist;
			vec2 normal = normalize(vec2(b.y - a.y, a.x - b.x));
			float knuckle = 0.008 * exp(-abs(u - 0.934) * 18.1);
			float width = 0.017 + 0.009 * sin(PI * u) - 0.003 * u + knuckle;
			q = mix(a, b, u * 1.088 - 0.044) + normal * (v * width + 0.016 * sin(PI * u));
			hue = mix(jade, gold, u * 0.61);
			power = 0.58 + 0.23 * sin(PI * u);
		} else {
			float claw = (bone - 3.5) / 1.5;
			q = wrist + vec2(-0.085 * u, 0.063 * claw * u + 0.025 * sin(u * PI));
			q.y += v * (0.012 + 0.004 * cos(9.34 * u)) * (1.0 - u);
			hue = mix(jade, gold, smoothstep(0.07, 0.47, u));
		}
		if (leg > 0.5) {
			q = turn(0.986) * vec2(-q.x, -q.y) * 0.786;
		}
		p.xy += q;
	}
	power *= 0.84 + 0.95 * p.z;
	p.xz = turn(0.264 * sin(t * 0.84 + 2.9 * s)) * p.xz;
	p.xy = turn(0.097 * sin(t * 0.952 + 5.2 * s)) * p.xy;
	p.xy *= min(0.919, extent.x * 0.599) / (1.0 - p.z * 0.426);
	p.x *= s < 0.5 ? 1.0 : -1.0;
	return p;
}

vec3 dragon_light(float part, vec2 uv, vec3 hue) {
	float u = uv.x;
	float v = uv.y * 2.0 - 1.0;
	float w = abs(v);
	vec3 silk = vec3(0.98, 0.81, 0.411);
	if (part < 0.5) {
		float row = asin(v * 0.982) * 4.0;
		float lobe = sqrt(max(0.0, 1.0 - pow(2.0 * abs(fract(row) - 0.5), 2.0)));
		float scale = 76.0 * u + 0.5 * floor(row) - 0.58 * lobe;
		float edge = line(sin(PI * scale), 0.138);
		float ridge = line(1.0 - w, 0.048) + 0.44 * line(0.813 + v, 0.036);
		float belly = line(sin(PI * (82.0 * u + 0.44 * v)), 0.211);
		float gleam = 0.5 + 0.5 * sin(31.6 * u + v * 3.1 - 3.71 * age);
		float light = 0.01 + 0.084 * gleam + 0.066 * noise(vec2(138.0 * u, row));
		float plates = mix(belly, edge, smoothstep(-0.79, -0.61, v));
		return hue * light + (0.26 + 0.87 * gleam) * mix(silk, hue, 0.76) * plates + hue * 0.844 * ridge;
	}
	if (part < 1.5) {
		float barb = pow(abs(fract(u * 69.0 + 1.25 * sin(11.62 * u)) * 2.0 - 1.0), 0.472);
		float fin = uv.y + barb * 0.77 - 1.0;
		return hue * (0.31 * (1.0 - smoothstep(-0.43, 0.071, fin)) + 0.64 * line(fin, 0.065));
	}
	if (part < 7.0 || (part >= 23.0 && part < 25.0)) {
		bool whisker = part >= 23.0;
		float arc = v + 0.38 * sin(u * 13.0 - age * 2.19);
		return hue * (line(arc, whisker ? 0.08 : 0.049) + 0.21 * line(arc - 0.43, 0.057));
	}
	if (part < 15.0 || (part >= 25.0 && part < 36.0)) {
		float arc = v + 0.21 * sin(u * 9.0 - age * 2.77 + part);
		float thread = noise(vec2(5.0 * u - age * 0.71, 21.0 * v + part));
		float pen = 0.58 * line(arc, 0.058) + 0.19 * line(arc + 0.37, 0.064);
		return hue * (0.13 * thread * thread + pen) * (1.0 - w * w);
	}
	if (part < 15.5) {
		vec2 eye = vec2((u - 0.571) * 9.12, (v + 0.166 + 1.17 * (u - 0.571)) * 5.01);
		float r = length(eye);
		float brow = v + 0.386 + 0.39 * sin(u * 10.4 - 5.91);
		float nose = length(vec2((u - 0.115) * 16.8, (v + 0.24) * 2.91));
		float ridge = 0.42 * line(brow, 0.073) + 0.32 * line(v - 0.56, 0.078);
		float lip = 0.51 * line(1.0 - w, 0.103) + 0.32 * line(nose - 0.87, 0.164);
		vec3 face = hue * (0.059 + 0.275 * noise(vec2(u * 11.7, v * 4.71)) + lip) + silk * ridge;
		face *= smoothstep(0.84, 1.4, r) * smoothstep(0.14, 0.93, nose);
		return face + vec3(1.0, 0.491, 0.093) * line(r - 0.93, 0.153) + vec3(1.83) * exp(-r * 5.3);
	}
	if (part < 16.5) {
		float fang = abs(fract(u * 13.0) * 2.0 - 1.0);
		return hue * (0.16 + 0.53 * line(v, 0.139)) + silk * 0.47 * line(v + fang, 0.119);
	}
	if (part >= 36.0 && mod(part, 6.0) < 1.5) {
		float plate = line(sin(28.7 * u + 1.74 * v * v), 0.199);
		return hue * (0.072 + 0.36 * plate + 0.49 * line(0.91 - w, 0.096));
	}
	return hue * (0.068 + 0.45 * line(0.92 - w, 0.097) + 0.31 * line(v + 0.32, 0.082));
}
