// A wing has a continuous leading edge and fifteen independently tapered flight
// feathers. The shoulder moves first, then the wrist, then the tip of every quill.
vec2 phoenix_wrist(float f) {
	return bezier(vec2(0.019, -0.046), vec2(0.159, -0.093), vec2(0.215, -0.317), vec2(0.368, -0.239), f);
}

vec2 phoenix_quill(float f, float u, float beat) {
	vec2 start = phoenix_wrist(f);
	vec2 tip = vec2(0.084 + 0.616 * sin(1.49 * f), 0.114 - 0.058 * f - 0.436 * pow(f, 2.79));
	tip.x += 0.039 * sin(f * 5.72 + 0.91) + 0.041 * f * sin(beat - 3.3 * f);
	tip.y += 0.061 * sin(beat - 1.6 * f + 0.18) * f;
	vec2 c1 = start + vec2(0.036 + 0.209 * f, 0.065 - 0.052 * f);
	vec2 c2 = tip - vec2(0.048 + 0.133 * f, 0.038 - 0.174 * f);
	return bezier(start, c1, c2, tip, u);
}

vec3 phoenix_wing(float part, float u, float v, float beat, out float power) {
	float f = floor(part * 0.5) / 14.0;
	vec2 q;
	float lag = u;
	if (part < 30.0) {
		q = phoenix_quill(f, u, beat);
		vec2 tangent = normalize(phoenix_quill(f, u + 0.002, beat) - q);
		float notch = 0.098 * abs(sin(48.0 * u + f * 2.71));
		float width = 0.046 + 0.013 * f + 0.011 * cos(11.67 * f);
		float lobe = pow(max(0.0, sin(PI * pow(u, 0.72))), 0.71);
		q += vec2(-tangent.y, tangent.x) * v * lobe * width * (1.0 - notch * u);
		power = smoothstep(0.018, 0.33, u) * (0.62 + 0.38 * f);
	} else if (part < 32.0) {
		f = u;
		lag = 0.01;
		q = phoenix_wrist(f);
		vec2 tangent = normalize(phoenix_wrist(f + 0.002) - q);
		q += vec2(-tangent.y, tangent.x) * v * (0.036 - 0.023 * u);
		power = 1.0 - smoothstep(0.84, 1.0, u);
	} else {
		f = 0.5 + 0.5 * v;
		lag = u * 0.725;
		q = phoenix_quill(f, lag, beat);
		power = 1.0 - smoothstep(0.0, 1.0, u);
	}
	float stroke = beat - 0.45 * f - 0.78 * lag;
	float lift = 0.5 - 0.5 * cos(stroke);
	vec3 p = vec3(q, lag * (0.069 * sin(f * 14.0 + beat * 0.53) + v * 0.022));
	p.xy = turn(-0.065 + 0.584 * lift) * p.xy;
	p.xz = turn(0.085 + 0.45 * sin(stroke)) * p.xz;
	p.x *= mod(part, 2.0) * 2.0 - 1.0;
	return p;
}

vec3 phoenix_tail(float part, float u, float v, float t) {
	float f = (part - 38.0) * 0.25;
	float delay = t * 1.78 - 4.6 * u + 3.85 * f;
	float arch = 0.419 - 0.136 * f * f;
	vec2 end = vec2(0.562 * f, arch - 0.064 * cos(5.93 * f + 1.03 * t));
	vec2 mid = vec2(0.429 * f + 0.12 * sin(delay), arch + 0.083);
	vec2 q = bezier(vec2(0.0, 0.018), vec2(0.073 * f, 0.267), mid, end, u);
	q.x += 0.047 * u * sin(delay - u);
	q.y += 0.041 * f * u * sin(delay + u * 4.19);
	float wave = 0.58 + 0.34 * cos(16.26 * u + delay * 1.04);
	float pen = max(0.0, sin(PI * u)) * (0.014 + 0.046 * wave);
	pen += 0.032 * exp(-abs(u - 0.844) * 19.8);
	q += vec2(1.0, -1.26 * f) * v * pen;
	return vec3(q, 0.066 * u * cos(delay) - 0.044);
}

vec3 phoenix(vec4 cue, float part, vec2 uv, out vec3 hue, out float power) {
	float t = cue.y;
	float s = cue.z;
	float u = uv.x;
	float v = uv.y * 2.0 - 1.0;
	float beat = 2.36 * t + 0.62 * sin(t * 1.19) + s * 4.46;
	float bob = 0.012 * sin(beat - 0.62);
	vec3 red = mix(vec3(1.0, 0.049, 0.024), vec3(1.0, 0.031, 0.213), s);
	vec3 violet = mix(vec3(0.808, 0.07, 0.34), vec3(0.241, 0.16, 1.0), s);
	vec3 gold = vec3(1.0, 0.558, 0.072);
	vec3 p;
	power = 1.0;
	if (part < 34.0) {
		p = phoenix_wing(part, u, v, beat, power);
		float ray = 0.37 + 0.43 * cos(part * 1.14 - 4.71 * u + 1.9 * v + beat * 0.46);
		hue = mix(gold, red, smoothstep(0.0, 0.92, u + 0.26 * ray));
		hue = mix(hue, violet, 0.97 * ray * smoothstep(0.11, 0.91, u));
	} else if (part < 43.0) {
		p = phoenix_tail(part, u, v, t);
		p.y *= 0.887 + 0.181 * smoothstep(2.7, 6.7, t);
		power = smoothstep(0.0, 0.147, u);
		hue = mix(gold, red, smoothstep(0.03, 0.59, u));
		hue = mix(hue, violet, smoothstep(0.38, 0.94, u) * (0.57 + 0.41 * cos(part)));
	} else {
		vec2 head = vec2(-0.058 + 0.023 * sin(t * 1.36), -0.208 + bob);
		vec2 q;
		if (part < 44.0) {
			q = bezier(vec2(0.0, 0.113), vec2(-0.013, 0.026), vec2(0.055, -0.146), head + vec2(0.006, 0.007), u);
			q.x += v * (0.019 + 0.064 * exp(-abs(u - 0.37) * 5.88) + 0.004 * cos(33.0 * u));
			power = smoothstep(0.0, 0.27, u) * (1.0 - smoothstep(0.9, 1.0, u));
		} else if (part < 45.0) {
			float y = u * 2.0 - 1.0;
			q = head + vec2(-0.03 + u * 0.081, v * (0.04 - 0.014 * u) * sqrt(max(0.0, 1.0 - y * y)) + 0.022 * u * u);
			power = 0.73;
		} else if (part < 46.0) {
			q = head + vec2(-0.024 - 0.066 * u, 0.0 - 0.014 * u + 0.028 * pow(u, 7.0) + v * 0.017 * (1.0 - u));
		} else {
			float side = part - 46.0;
			q = head + bezier(vec2(0.0, 0.0), vec2(0.075, -0.083), vec2(0.129, -0.014), vec2(0.186, -0.131), u);
			q.y += side * 0.043 * u + (0.015 + 0.008 * side) * v + 0.032 * u * sin(beat - 5.3 * u);
			power = smoothstep(0.065, 0.27, u) * (1.0 - smoothstep(0.43, 1.0, u));
		}
		p = vec3(q, 0.042);
		hue = mix(gold, red, abs(v) * 0.92);
	}
	p.x *= s < 0.5 ? 1.0 : -1.0;
	p.xz = turn(0.124 * sin(t * 1.61)) * p.xz;
	p.xy = turn(0.043 * sin(0.89 * t + s * TAU)) * p.xy;
	p.xy *= min(0.923, extent.x * 0.563) / (1.0 - 0.24 * p.z);
	return p;
}

vec3 phoenix_light(float part, vec2 uv, vec3 hue) {
	float u = uv.x;
	float v = uv.y * 2.0 - 1.0;
	float side = abs(v);
	vec3 ember = vec3(1.0, 0.392, 0.043);
	vec3 silk = vec3(1.0, 0.793, 0.36);
	if (part < 30.0 || (part >= 34.0 && part < 43.0)) {
		bool tail = part > 33.5;
		float streak = noise(vec2(6.8 * u - age, 24.71 * v + u * 3.41 + part));
		float vane = u - 0.157 * side + 0.046 * sin(v * 3.11 + part);
		float fiber = sin(vane * (tail ? 118.0 : 173.0));
		float blade = line(fiber, 0.17) * (0.22 + 0.293 * streak);
		float flame = 0.5 + 0.5 * cos(14.6 * u - 3.07 * age + v * 4.3 + part);
		float veins = line(v, 0.031) + 0.31 * line(v - 0.16, 0.018);
		float border = 0.21 * line(side - 0.97, 0.034);
		float taper = 1.0 - smoothstep(0.22, 1.0, side) * 0.89;
		vec3 plume = hue * ((0.023 + 0.081 * streak + blade) * taper + border) * (0.59 + 1.24 * flame);
		plume += mix(silk, ember, u) * veins * (0.34 + 0.71 * streak);
		if (tail) {
			float mist = v - 0.32 * sin(17.68 * u + age * 2.45);
			float gem = length(vec2((u - 0.834) * 17.7, v * 1.86));
			plume += vec3(0.119, 0.84, 1.0) * (0.51 * line(gem - 0.73, 0.058) + 0.57 * exp(-gem * 2.5));
			plume += hue * 0.47 * line(mist, 0.04);
		}
		plume += mix(hue, silk, 0.37) * line(1.0 - u, 0.043) * (1.0 - side) * 0.84;
		return plume;
	}
	if (part < 32.0 || part > 45.5) {
		float vein = v + 0.13 * sin(7.5 * u - 3.4 * age);
		return (0.221 * hue * noise(vec2(u * 9.3, v * 11.4)) + silk * 0.51 * line(vein, 0.082) + ember * line(vein + 0.52, 0.038));
	}
	if (part < 43.0) {
		float barb = sin(39.0 * v + 0.961 * sin(12.8 * u));
		return hue * (0.36 * line(barb, 0.167) + 0.109 * turbulence(vec2(u * 7.1, v * 9.18)));
	}
	if (part < 44.0) {
		float scales = sin(42.1 * u + side * 3.92 - 0.47 * age);
		return hue * (0.112 + 0.51 * line(scales, 0.18) + 0.63 * line(0.92 - side, 0.087));
	}
	if (part < 45.0) {
		vec2 eye = vec2((u - 0.337) * 6.98, (v + 0.15 + 1.11 * (u - 0.337)) * 4.16);
		float r = length(eye);
		float lid = v + 0.23 + 0.89 * (u - 0.36);
		vec3 face = hue * (0.18 + 0.74 * line(lid, 0.155) + 0.35 * line(1.0 - side, 0.11));
		return face * smoothstep(0.98, 1.48, r) + vec3(0.75, 0.95, 1.0) * (0.85 * line(r - 0.927, 0.11) + 1.3 * exp(-length(eye + vec2(0.33, 0.13)) * 7.5));
	}
	return silk * (0.15 + 0.41 * line(abs(v) - 0.66, 0.138) + 0.33 * exp(-abs(v) * 9.0));
}
