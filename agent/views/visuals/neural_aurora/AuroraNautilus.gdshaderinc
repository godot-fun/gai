// The chamber walls share a logarithmic spiral. A turn farther in has
// exactly the radius of the previous turn's inner lip, even as it grows.
const int CHAMBERS = 62;

vec2 nautilus(int id, vec2 st, out vec2 tag, out vec3 hue, out float power) {
	float u = st.x;
	float v = st.y;
	float t = voyage.x;
	float seed = hash21(vec2(voyage.z * 31.3, float(id)));
	float expansion = 0.153 + 0.021 * float(variant_id % 3);
	float size = 0.458 + 0.021 * sin(0.81 * t);
	float aperture = 1.23 + 0.13 * sin(t * 0.793 + 5.7 * voyage.z);
	float ratio = exp(-TAU * expansion);
	vec2 lip = axis(aperture) * (1.0 + ratio) * size * 0.5;
	vec2 normal = axis(aperture - PI * 0.5);
	vec3 p;
	tag = vec2(seed, 0.0);
	power = 1.0;
	hue = mix(COLD, daystar.rgb, seed);
	if (id < CHAMBERS) {
		float f = (float(id) + u) / float(CHAMBERS);
		float sectors = 13.0 + floor(5.0 * voyage.z);
		float step_angle = TAU / sectors;
		float bend = (1.0 - v * v) * 0.76 + 0.13 * sin(PI * v);
		float gap = float(CHAMBERS - id) - u;
		float theta = (gap + bend * smoothstep(0.0, 1.76, gap)) * step_angle;
		float outer = size * exp(-theta * expansion);
		float z = max(0.0, 1.0 - v * v);
		float r = outer * mix(ratio, 1.0, v * 0.5 + 0.5);
		float height = outer * sqrt(z) * (0.091 + 0.173 * petal_edge(u));
		p = vec3(axis(theta + aperture) * r, height);
		tag = vec2(seed, f);
		float blue = 0.51 + 0.48 * sin(4.43 * f + 2.174 * v + 0.81 * t);
		hue = mix(air.rgb, jewel.rgb, blue);
		if (variant_id % 2 == 1) {
			hue = mix(vec3(0.031, 0.619, 0.731), JADE, blue);
		}
		power = 0.34 + 0.66 * sqrt(f);
	} else {
		int part = id - CHAMBERS;
		vec2 face = lip + normal * 0.113;
		if (part == 0) {
			float cap = 1.0 - 0.517 * smoothstep(0.0, 1.0, u);
			float bulge = 0.043 * (1.0 - v * v) * sin(u * PI);
			vec2 mantle = lip + normal * (u * 0.161 - 0.017 + bulge) + axis(aperture) * v * size * (1.0 - ratio) * 0.497 * cap;
			p = vec3(mantle, 0.013 + 0.071 * (1.0 - v * v));
		} else if (part == 1) {
			p = vec3(face + vec2((u - 0.5) * 0.19, 0.088 * sqrt(petal_edge(u)) * v), 0.076);
		} else if (part == 2) {
			p = vec3(face + vec2(0.023 + (u - 0.5) * 0.069, -0.031 + 0.029 * v), 0.11);
		} else {
			float j = float(part - 3);
			float phase = 0.37 * j + t * (1.71 + 0.37 * seed);
			float ray = (j - 13.5) / 13.5;
			float arc = 0.68 * ray + 0.231 * sin(phase);
			float length_scale = (0.124 + 0.257 * seed) * (0.617 + 0.383 * growth(seed * 0.214));
			vec2 root = face + vec2(0.059, 0.037 + 0.059 * ray);
			float w = (0.0047 + 0.012 * seed) * pow(1.0 - u, 0.79);
			vec2 b = root + axis(arc) * length_scale * 0.41;
			vec2 c = root + axis(arc - 0.68 * cos(phase)) * length_scale * 0.796;
			vec2 d = root + axis(arc + 0.418 * sin(phase)) * length_scale;
			vec2 antenna = ribbon(root, b, c, d, u, v * w);
			antenna.y += 0.029 * u * sin(u * 13.76 - 1.78 * t + j);
			p = vec3(antenna, 0.087 * sin(phase + u));
			hue = mix(daystar.rgb, air.rgb, 0.26 + 0.68 * seed);
		}
	}
	p.yz = turn(0.183 * cos(0.77 * t)) * p.yz;
	p.xz = turn(0.37 * sin(0.67 * t + voyage.z * TAU)) * p.xz;
	p.xy = turn(-0.19 + 0.21 * sin(0.54 * t)) * p.xy;
	vec2 center = vec2(-0.121 + 0.173 * track(), -0.059 + 0.036 * sin(1.31 * t));
	return (center + p.xy / (1.0 - p.z * 0.673)) * mix(0.736, 1.0, smoothstep(1.0, 1.493, extent.x));
}

vec4 nacre(int id, vec2 st, vec2 tag, vec3 hue) {
	float u = st.x;
	float v = st.y;
	float t = voyage.x;
	float x = abs(v);
	float trim = quill(x - 0.962, 0.037);
	float seed = tag.x;
	if (id < CHAMBERS) {
		float chamber = float(id);
		float glint = 0.51 + 0.49 * sin(6.73 * u + 3.79 * v - 1.72 * t + chamber);
		float facet = abs(u - 0.5) * 2.0;
		float edge = quill(facet - 0.97, 0.043);
		float micro = 0.51 + 0.49 * cos(84.61 * u + 4.14 * sin(v * 2.17 + seed));
		float pearl = turbulence(vec2((u + chamber) * 1.33, v * 4.81) + seed);
		float fire = 0.51 + 0.49 * cos(t * 0.941 - chamber * 1.463 + u * 2.71);
		vec3 warm = mix(vec3(1.0, 0.216, 0.036), GOLD, seed);
		vec3 light = mix(hue, OPAL, 0.047 + 0.27 * square(glint));
		light *= 0.063 + 0.371 * square(pearl) + 0.123 * micro + 0.129 * glint;
		light *= exp(-0.58 * (1.0 - x));
		light += hue * 0.29 * quill(0.177 * sin(4.37 * u + seed) + v, 0.047);
		light += warm * (0.61 * edge + 0.77 * trim + 0.63 * quill(v - 0.847, 0.013));
		float rib = 0.31 + 0.51 * fire;
		light += warm * 0.171 * rib * glow_line(facet - 0.917, 0.23);
		float stud = length(vec2(u - 0.5, v - 0.689));
		light += OPAL * glow_line(stud, 0.084) * 1.33;
		return vec4(light, 0.883);
	}
	int part = id - CHAMBERS;
	vec3 ivory = mix(air.rgb, vec3(1.0, 0.543, 0.26), 0.37);
	if (part == 2) {
		vec2 q = vec2(u * 2.0 - 1.0, v);
		float r = length(q);
		vec3 eye = JADE * quill(r - 0.446, 0.063) + GOLD * 0.76 * quill(r - 0.671, 0.081);
		eye += OPAL * exp(-11.7 * length(q - vec2(-0.139, -0.21)));
		return vec4(eye, cover(r - 0.724, 0.127));
	}
	if (part < 2) {
		float speckle = hash21(floor(vec2(28.1 * u, 23.1 * v)));
		float skin = 0.052 + 0.186 * square(sin(PI * u)) + 0.066 * speckle;
		vec3 color = ivory * skin + hue * (0.41 * trim + 0.164 * quill(v + 0.17 * sin(4.1 * u), 0.094));
		float fold = quill(repeat_center(u + 0.046 * sin(4.91 * v + 1.163), 7.7), 0.063);
		color += GOLD * (0.073 * fold + 0.31 * trim);
		float lip = 1.0 - 0.61 * smoothstep(0.0, 0.77, v + 0.11);
		color *= lip;
		float fade = part == 0 ? smoothstep(0.0, 0.076, u) : smoothstep(0.0, 0.253, u);
		return vec4(color * fade, fade * 0.964);
	}
	float nerve = exp(-abs(v) * 4.71);
	float stripe = 0.5 + 0.5 * sin(51.72 * u - 2.71 * t);
	return vec4(hue * (0.063 + 0.231 * nerve + 0.117 * stripe) * (1.0 - 0.43 * u), 0.41);
}
