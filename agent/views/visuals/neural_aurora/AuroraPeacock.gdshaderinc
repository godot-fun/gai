// Four rows of independently flexing coverts open in a travelling wave.
// The ocelli ride on the projected surfaces, including when seen edge-on.
const int FAN_SIZE = 116;

vec2 peacock(int id, vec2 st, out vec2 tag, out vec3 hue, out float power) {
	float u = st.x;
	float v = st.y;
	float t = voyage.x;
	float width = min(1.0, 0.683 * extent.x);
	float seed = voyage.z;
	vec2 root = vec2(0.0, 0.249);
	float sway = 0.126 * sin(0.767 * t + seed * 6.1);
	float parade = sin(PI * smoothstep(0.167, 1.136, voyage.y));
	if (staging == 4 || staging == 7) { sway += parade * 0.717; }
	tag = vec2(0.0);
	hue = mix(AZURE, COLD, 0.42);
	power = 1.0;
	if (id < FAN_SIZE) {
		float i = float(id);
		float row = i < 38.0 ? 0.0 : (i < 71.0 ? 1.0 : (i < 97.0 ? 2.0 : 3.0));
		float count = row == 0.0 ? 38.0 : (row == 1.0 ? 33.0 : (row == 2.0 ? 26.0 : 19.0));
		float index = i - (row == 0.0 ? 0.0 : (row == 1.0 ? 38.0 : (row == 2.0 ? 71.0 : 97.0)));
		float longitude = 2.0 * (index + 0.5) / count - 1.0;
		float h = hash21(vec2(i, seed * 9.31));
		float open = growth(0.183 * abs(longitude) - 0.053 * row);
		if (variant_id == 3) {
			open *= 1.0 - 0.39 * smoothstep(0.52, 1.03, voyage.y) * smoothstep(-0.1, 0.74, longitude);
		}
		float reach = 0.683 - 0.117 * row + 0.023 * (h - 0.5);
		if (staging == 1 || staging == 6) {
			float furl = sin(PI * smoothstep(0.294, 0.927, voyage.y));
			open *= 1.0 - 0.46 * furl * (0.67 + 0.33 * cos(longitude * 4.17));
			reach += 0.047 * cos(longitude * 9.4 + t * 1.31) * furl;
		}
		if (staging == 3) {
			reach *= 0.956 + 0.073 * cos(longitude * 14.6 + row * 1.56 - 2.1 * t);
		}
		float wave = sin(12.37 * longitude + t * 2.16 + 1.39 * row);
		float angle = longitude * (0.37 + 1.31 * open + 0.147 * row);
		angle += 0.016 * wave * u + 0.042 * sin(t * 1.17 + row) * longitude;
		float a = angle + 0.136 * (1.0 - u) * sin(angle);
		float curve = 0.032 * sin(PI * u) * (0.61 * wave + 0.27 * cos(t));
		float len = (0.69 + 0.31 * open) * reach * (1.0 + 0.02 * wave * u);
		float vane = (0.006 + 0.033 * pow(petal_edge(u), 0.47)) * (0.56 + 0.44 * u);
		vane += 0.014 * exp(-square((u - 0.824) * 9.1));
		float edges = 1.0 - 0.076 * square(cos(201.7 * u + 0.67 * wave));
		vec3 feather = vec3(curve + v * vane * edges, -len * u, 0.036 * v * v * u);
		feather.z += 0.069 * cos(a) * u + 0.046 * sin(t + a * 3.0) * u * u;
		feather.xy = turn(a) * feather.xy;
		feather.xz = turn(sway) * feather.xz;
		feather.x *= width;
		tag = vec2(h, row);
		float shift = 0.5 + 0.5 * cos(3.1 * a + 0.74 * row + t * 1.31 + 4.27 * u);
		float shimmer = 0.76 + 0.24 * sin(t * 2.31 - a * 6.14 + u * 7.16);
		hue = mix(mix(AZURE, COLD, 0.41), JADE, shift);
		if (variant_id == 2 || variant_id == 4) {
			hue = mix(air.rgb, jewel.rgb, shift);
		} else if (variant_id == 1) {
			hue = mix(vec3(0.54, 0.37, 1.0), OPAL, shift);
		}
		power = shimmer * (0.66 + 0.26 * h);
		return root + feather.xy / (1.0 - 0.41 * feather.z);
	}
	// The silhouette, two wings, neck, head, beak, eye and crown move together.
	int part = id - FAN_SIZE;
	vec2 head = vec2(-0.052 + sway * 0.23, -0.083 + 0.023 * sin(1.74 * t));
	if (part < 2) {
		float side = part == 0 ? -1.0 : 1.0;
		hue = GOLD;
		return ribbon(vec2(side * 0.021, 0.286), vec2(side * 0.059, 0.37), vec2(side * 0.018, 0.378), vec2(0.063 * side, 0.407), u, v * 0.0043);
	}
	if (part == 2) {
		hue = mix(AZURE, COLD, 0.26 + 0.24 * u);
		return vec2((u - 0.5) * 0.192, 0.228 + v * 0.133 * sqrt(petal_edge(u)));
	}
	if (part < 5) {
		float side = part == 3 ? -1.0 : 1.0;
		hue = mix(AZURE, JADE, u);
		vec2 p = vec2(side * (0.061 + 0.027 * sin(3.4 * u) + v * 0.039 * sqrt(petal_edge(u))), 0.117 + 0.237 * u);
		return p;
	}
	if (part == 5) {
		hue = mix(AZURE, COLD, 0.41 + 0.21 * cos(PI * u));
		float thickness = 0.026 + 0.051 * pow(1.0 - u, 2.38);
		return ribbon(vec2(0.0, 0.261), vec2(0.0, 0.051), vec2(0.056 + sway * 0.11, 0.004), head, u, v * thickness);
	}
	if (part == 6) {
		hue = mix(COLD, AZURE, 0.47);
		return head + vec2((u - 0.5) * 0.111, v * 0.047 * sqrt(petal_edge(u)));
	}
	if (part == 7) {
		hue = GOLD;
		return head + vec2(-0.043 - 0.044 * u, 0.003 + 0.022 * u * u + v * 0.014 * (1.0 - u));
	}
	if (part == 8) {
		return head + vec2(-0.016 + (u - 0.5) * 0.035, -0.008 + 0.016 * v);
	}
	if (part >= 16) {
		float side = part < 19 ? -1.0 : 1.0;
		float toe = mod(float(part - 16), 3.0) - 1.0;
		hue = GOLD;
		return ribbon(vec2(0.061 * side, 0.405), vec2(0.073 * side, 0.407), vec2((0.078 + 0.026 * toe) * side, 0.405), vec2((0.089 + 0.032 * toe) * side, 0.41 + 0.008 * toe), u, v * (0.0033 - u * 0.0021));
	}
	float a = -0.41 + 0.191 * float(part - 9) + 0.091 * sin(t * 2.68);
	float radius = 0.107 + 0.009 * cos(3.04 * a);
	float bulb = 0.0019 + 0.006 * smoothstep(0.73, 0.97, u);
	hue = mix(GOLD, JADE, smoothstep(0.43, 1.0, u));
	return head + turn(a) * vec2(v * bulb, -0.032 - (radius - 0.032) * u);
}

vec4 plumage(int id, vec2 st, vec2 tag, vec3 hue) {
	float u = st.x;
	float v = st.y;
	float x = abs(v);
	float t = voyage.x;
	if (id < FAN_SIZE) {
		float h = tag.x;
		float pad = 1.0 - smoothstep(0.71, 1.0, x);
		float stalk = quill(v, 0.031 + 0.017 * (1.0 - u));
		float barb = u - (0.109 - 0.076 * u) * x + v * v * 0.0071;
		float density = 41.0 + 22.0 * h;
		float spine = quill(repeat_center(barb, density), 0.17);
		float shimmer = 0.51 + 0.49 * sin(12.91 * u - 2.9 * t + 8.1 * h + v);
		float glint = glow_line(0.89 * u - 0.41 * sin(t * 1.72 + 4.1 * h) - 0.47, 0.047);
		vec3 light = hue * (0.029 + 0.031 * shimmer + 0.18 * spine) * (0.47 + 0.97 * u);
		light += mix(GOLD, JADE, tag.y * 0.17) * stalk * (0.41 + 0.34 * glint);
		light += hue * (glint * 0.27 + 0.12 * quill(x - 0.818, 0.061));
		vec2 q = vec2(v * 1.34, (u - 0.836) * (8.74 - 0.867 * tag.y));
		q.x *= 1.0 - 0.216 * q.y;
		float r = length(q);
		float z = length(q - vec2(0.0, -0.091));
		vec3 outer = mix(vec3(0.97, 0.193, 0.021), GOLD, clamp(0.61 + 0.41 * v + 0.29 * sin(t + h), 0.0, 1.0));
		vec3 eye = outer * (0.206 + 0.19 * spine + 0.16 * sin(28.3 * r));
		eye = mix(eye, mix(JADE, COLD, 0.74) * 0.48, 1.0 - smoothstep(0.61, 0.703, z));
		eye = mix(eye, vec3(0.011, 0.026, 0.31) * (0.21 + 0.76 * q.y * q.y), 1.0 - smoothstep(0.34, 0.43, z));
		eye += COLD * quill(z - 0.403, 0.044) * 0.58;
		eye += GOLD * quill(r - 0.918, 0.037) * 0.79;
		eye += OPAL * glow_line(length(q - vec2(-0.146, -0.156)), 0.063) * 0.44;
		light = mix(light, eye, 1.0 - smoothstep(0.86, 1.087, r));
		if (staging == 1 || staging == 5) {
			vec3 silver = max(light.r, max(light.g, light.b)) * mix(vec3(0.529, 0.721, 1.0), OPAL, shimmer);
			light = mix(silver * 0.6, light.bgr, 0.31);
			light += OPAL * quill(r - 0.717, 0.049) * 0.74;
		} else if (staging == 2 || staging == 6) {
			light = light.brg * vec3(1.01, 0.72, 0.98);
		} else if (staging == 3 || staging == 7) {
			light = mix(light.rbg, light.grb, 0.46 + 0.39 * sin(6.1 * u - t * 1.23));
		}
		float fade = smoothstep(0.064, 0.33, u) * (1.0 - smoothstep(0.969, 1.0, u));
		return vec4(light * fade * pad, pad * fade * (0.69 + 0.21 * u));
	}
	int part = id - FAN_SIZE;
	if (part == 8) {
		vec2 q = vec2(2.0 * u - 1.0, v);
		float r = length(q);
		vec3 iris = GOLD * quill(r - 0.516, 0.083) * 0.61 + OPAL * quill(r - 0.781, 0.073) * 0.23;
		iris += vec3(1.0) * glow_line(length(q - vec2(-0.16, -0.163)), 0.083);
		return vec4(iris, 1.0 - smoothstep(0.84, 0.951, r));
	}
	float rim = quill(x - 0.863, 0.067);
	if (part < 2 || part >= 7) {
		return vec4(hue * (0.13 + 0.37 * rim + 0.33 * (1.0 - x)), 0.81);
	}
	float tiles = 0.5 + 0.5 * cos(55.4 * v);
	float scales = quill(repeat_center(u - 0.023 * tiles, 13.0), 0.148);
	float shine = square(max(0.0, 1.0 - 0.81 * x));
	vec3 color = mix(vec3(0.0, 0.037, 0.69), hue, shine) * (0.046 + 0.161 * shine + 0.067 * scales);
	color += (part == 3 || part == 4 ? GOLD : OPAL) * (0.24 * rim + 0.124 * scales * tiles);
	if (part == 3 || part == 4) {
		float layers = quill(repeat_center(u - 0.096 * v * v, 7.0), 0.081);
		color += mix(COLD, JADE, u) * 0.142 * layers;
	}
	if (part == 5) {
		float blend = smoothstep(0.0, 0.193, u);
		return vec4(color * blend, blend);
	}
	if (part == 6) {
		color += OPAL * 0.46 * quill(v + 0.14 + 0.28 * sin(4.7 * u), 0.13);
	}
	return vec4(color, 0.979);
}
