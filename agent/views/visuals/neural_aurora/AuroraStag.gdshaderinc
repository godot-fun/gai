// A living crown. Every lateral tine is attached to an exact point on
// the parent beam, with enough delay to grow from it before flowering.
const int TWIGS = 58;
const int CROWN_PARTS = 100;

vec2 head_point() {
	return vec2(-0.161 + 0.011 * sin(1.56 * voyage.x), -0.203 - 0.027 * smoothstep(-0.13, 0.42, voyage.y) + 0.009 * cos(1.41 * voyage.x));
}

vec2 bough(float side, float u) {
	float h = 0.5 + 0.5 * side;
	float bend = 0.169 + 0.037 * sin(9.73 * voyage.z + 0.39 * voyage.x);
	vec2 a = vec2(0.01 + 0.023 * side, -0.029);
	vec2 b = vec2(side * 0.056, -bend);
	vec2 c = vec2(side * (0.337 + 0.113 * h), -0.026);
	vec2 d = vec2(side * (0.369 + 0.139 * h), -0.169 + 0.018 * sin(voyage.x + side));
	return head_point() + cubic(a, b, c, d, u);
}

vec2 tine(float side, float j, float u) {
	float a = 0.136 + j * 0.121;
	float k = hash21(vec2(j, side * 43.1 + voyage.z));
	vec2 p = bough(side, a);
	float h = 0.054 + 0.059 * k;
	float x = (0.044 - 0.017 * j + 0.071 * (k - 0.5)) * side;
	vec2 p1 = vec2(x * 0.41, -0.043);
	vec2 p2 = vec2(x - 0.062 * side * cos(11.1 * k), -h * 0.69);
	vec2 tip = vec2(x + 0.019 * side + 0.016 * sin(0.9 * voyage.x + 6.71 * k), -h);
	return p + cubic(vec2(0.0), p1, p2, tip, u);
}

vec2 twig(float side, float j, float k, float u) {
	float a = k * 0.214 + 0.31;
	vec2 p = tine(side, j, a);
	float dir = k == 1.0 ? -side : side;
	vec2 tip = vec2(0.047 * dir, -0.029 + 0.014 * sin(voyage.x + k * j));
	return p + cubic(vec2(0.0), vec2(0.016 * dir, -0.024), tip * 0.74, tip, u);
}

vec2 stag(int id, vec2 st, out vec2 tag, out vec3 hue, out float power) {
	float u = st.x;
	float v = st.y;
	float t = voyage.x;
	float seed = hash21(vec2(float(id), voyage.z * 27.1));
	vec2 earth = vec2(0.0, shoreline());
	vec2 head = head_point();
	vec2 p;
	power = 1.0;
	tag = vec2(seed, 0.0);
	hue = mix(air.rgb, vec3(0.183, 0.863, 1.0), 0.48);
	if (id < CROWN_PARTS) {
		float index = float(id >= TWIGS ? id - 42 : id);
		float side = mod(index, 2.0) == 0.0 ? -1.0 : 1.0;
		vec2 q;
		float w;
		float j = mod(floor((index - 2.0) * 0.5), 7.0);
		float lag = 0.018 * j;
		float time = u * smoothstep(-0.201, 0.163, voyage.y);
		if (id < 2) {
			p = bough(side, time);
			q = bough(side, time + 0.01);
			w = 0.0093;
		} else if (id < 16) {
			time = u * growth(0.143 + lag);
			p = tine(side, j, time);
			q = tine(side, j, time + 0.01);
			w = 0.0054;
			power = growth(0.168 + lag);
		} else {
			float k = floor((index - 16.0) / 14.0);
			time = u * growth(0.233 + lag);
			p = twig(side, j, k, time);
			q = twig(side, j, k, time + 0.01);
			w = 0.0031;
			power = growth(0.327 + lag);
			if (id >= TWIGS) {
				power = growth(0.402 + lag - 0.084 * seed);
				p = twig(side, j, k, growth(0.233 + lag));
				p += turn(t * 0.37 + seed * TAU) * vec2(u * 2.0 - 1.0, v) * (0.011 + 0.023 * seed) * power;
				hue = mix(jewel.rgb, daystar.rgb, 0.17 + 0.71 * seed);
			}
		}
		if (id < TWIGS) {
			vec2 line = normalize(q - p + vec2(0.000001));
			p += vec2(-line.y, line.x) * v * w * (1.0 - 0.86 * u);
			hue = mix(GOLD, daystar.rgb, u);
		}
		float branch_arc = 0.5 + 0.5 * sin((p.x - head.x) * 13.7 + voyage.z * 6.1);
		p.y += 0.036 * branch_arc * min(1.0, abs(p.x - head.x) * 6.1);
		p.y += 0.029 * smoothstep(0.11, 0.37, abs(p.x - head.x)) * float(variant_id % 3);
		p.x = head.x + (p.x - head.x) * min(1.0, 0.789 * extent.x);
	} else {
		int part = id - CROWN_PARTS;
		float breath = 0.005 * sin(t * 2.36);
		if (part < 4) {
			bool rear = part % 2 == 1;
			bool far = part < 2;
			float x = rear ? 0.169 : -0.093;
			float step_x = far ? (rear ? -0.084 : -0.066) : (rear ? 0.071 : 0.036);
			vec2 hip = vec2(x, -0.059);
			vec2 knee = vec2(x + step_x * 0.66 + (rear ? 0.024 : -0.011), 0.057);
			vec2 ankle = vec2(x + step_x, earth.y - 0.019);
			float w = rear ? 0.049 : 0.028;
			if (part == 2) {
				float lift = sin(PI * smoothstep(0.207, 0.698, voyage.y));
				knee -= vec2(0.089, 0.047) * lift;
				ankle += vec2(-0.062, -0.091) * lift;
			}
			if (u < 0.51) {
				float s = u / 0.51;
				vec2 elbow = mix(hip, knee, 0.47) + vec2(rear ? -0.052 : 0.013, 0.0);
				p = ribbon(hip, elbow, knee + vec2(0.0, -0.021), knee, s, v * mix(w, 0.011, smoothstep(0.16, 0.96, s)));
			} else {
				float s = (u - 0.51) / 0.49;
				p = cubic(knee, knee + vec2(0.0, 0.021), ankle - vec2(0.0, 0.023), ankle, min(1.0, 1.21 * s));
				p += vec2(-0.018, 0.023) * smoothstep(0.826, 1.0, s);
				p.x -= v * (0.0069 + 0.0047 * square(cos(PI * s)) + 0.004 * smoothstep(0.89, 0.94, s));
			}
			power = far ? 0.58 : 0.87;
		} else if (part == 4) {
			p = ribbon(vec2(0.169, -0.099), vec2(0.237, -0.103), vec2(0.248, -0.096), vec2(0.261, -0.048 + 0.019 * sin(4.38 * t)), u, 0.017 * v * petal_edge(u));
			hue = OPAL;
		} else if (part == 5) {
			vec2 a = vec2(-0.151, -0.064);
			vec2 d = vec2(0.219, -0.073);
			vec2 dorsal = cubic(a, vec2(-0.151, -0.163 + breath), vec2(0.221, -0.134), d, u);
			vec2 belly = cubic(a, vec2(-0.144, 0.056), vec2(0.219, -0.006 + breath), d, u);
			p = mix(dorsal, belly, 0.5 + 0.5 * v);
		} else if (part == 6) {
			float w = 0.029 + 0.034 * square(1.0 - u);
			p = ribbon(vec2(-0.071, -0.057), vec2(-0.151, -0.098), head + vec2(0.049, 0.051), head, u, v * w);
		} else if (part <= 8) {
			float sign_x = part == 7 ? -1.0 : 1.0;
			vec2 ear = vec2(0.069 * sign_x, -0.045 + 0.013 * sin(t * 2.85 + sign_x));
			p = head + ear * u + vec2(0.006, 0.019) * petal_edge(u) * v;
			hue = mix(air.rgb, GOLD, 0.37);
		} else if (part == 9) {
			vec2 face = vec2(0.036 - 0.161 * u, 0.046 * u * u - 0.009);
			float w = (0.021 + 0.029 * exp(-square((u - 0.243) * 3.71))) * sqrt(max(0.0, 1.0 - pow(abs(2.0 * u - 1.0), 7.0)));
			p = head + face + vec2(0.0, v * w);
		} else if (part == 10) {
			p = head + vec2(-0.043, -0.002) + vec2((u - 0.5) * 0.026, v * 0.009 * (1.0 - 0.86 * pow(max(0.0, cos(t * 1.81)), 68.0)));
		} else {
			p = head + vec2(-0.117, 0.032) + vec2((u - 0.5) * 0.029, v * 0.014 * sqrt(petal_edge(u)));
		}
	}
	return p + vec2(0.079 + 0.061 * track(), 0.0);
}

vec4 stag_glass(int id, vec2 st, vec2 tag, vec3 hue) {
	float u = st.x;
	float v = st.y;
	float rim = quill(abs(v) - 0.891, 0.111);
	float t = voyage.x;
	if (id < TWIGS) {
		float stem = 0.064 + 0.37 * rim + 0.38 * exp(-abs(v) * 3.9);
		float star = glow_line(u - fract(0.39 * t + tag.x), 0.063);
		return vec4(hue * stem + GOLD * star * 0.36, 0.77);
	}
	if (id < CROWN_PARTS) {
		vec2 p = vec2(u * 2.0 - 1.0, v);
		float a = atan(p.y, p.x + 0.0001);
		float r = length(p);
		float flower = 0.617 + 0.246 * cos(5.0 * a);
		float phase = 0.55 + 0.36 * sin(t * 2.39 + tag.x * 51.0);
		float petals = 1.0 - smoothstep(flower - 0.136, flower, r);
		vec3 light = hue * (0.142 * petals + 0.41 * quill(r - flower, 0.067));
		return vec4(light * phase + GOLD * exp(-4.9 * r) * 1.26, petals * 0.59);
	}
	int part = id - CROWN_PARTS;
	if (part == 10) {
		float r = length(vec2(u * 2.0 - 1.0, v));
		return vec4(GOLD * quill(r - 0.62, 0.187) * 0.81 + OPAL * exp(-r * 7.61), cover(r - 0.76, 0.11));
	}
	if (part == 11) {
		return vec4(nightside.rgb * 0.074 + GOLD * rim * 0.32, 1.0);
	}
	float shine = square(0.53 + 0.47 * sin(v * 3.36 - 0.27));
	float fur = 0.51 + 0.49 * cos(136.0 * v + 13.91 * u + sin(u * 17.0));
	vec3 lit = hue * (0.014 + 0.097 * shine + 0.023 * fur) + nightside.rgb * 0.036;
	lit += mix(hue, GOLD, 0.37 + 0.37 * v) * rim * 0.51;
	if (part == 5 || part == 6) {
		vec2 cells = vec2(u * 13.0, v * 2.73 + u * 1.61);
		vec2 q = fract(cells) - 0.5;
		float k = hash21(floor(cells));
		float stars = exp(-length(q) * 17.36) * smoothstep(0.41, 0.71, k);
		lit += GOLD * stars * (0.71 + 0.64 * sin(k * 37.3 + t * 3.9));
		float streak = quill(v - 0.163 * sin(u * 9.74), 0.048);
		lit += hue * 0.16 * streak;
		vec2 q2 = fract(cells + vec2(0.5, 0.37)) - 0.5;
		float mark = quill(length(q2) - 0.113, 0.019);
		lit += GOLD * (0.048 + 0.31 * stars) * mark;
		float back = quill(v + 0.59 + 0.139 * sin(19.0 * u - 2.34 * t), 0.038);
		lit += mix(OPAL, GOLD, 0.42) * (0.23 * back + 0.14 * glow_line(v - cos(23.14 * u), 0.027));
	}
	float mask = part == 6 ? smoothstep(0.03, 0.248, u) : 1.0;
	if (part == 6) {
		mask *= 1.0 - 0.76 * smoothstep(0.81, 1.0, v) * (1.0 - smoothstep(0.16, 0.39, u));
	}
	if (part == 5) {
		mask *= 1.0 - 0.43 * smoothstep(0.71, 1.0, u) * smoothstep(0.1, 0.51, v);
	}
	return vec4(lit * mask, mask * 0.923);
}
