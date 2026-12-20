// A bud unfurls in whorls. A point on a petal has a radial distance,
// tangential displacement and height above the receptacle before projection.
const int PETALS_PER_FLOWER = 112;

vec2 corolla(int id, vec2 st, out vec2 tag, out vec3 hue, out float power) {
	float u = st.x;
	float v = st.y;
	float i = float(id);
	float t = voyage.x;
	float seed = hash21(vec2(i + 0.91, 8.46 * voyage.z));
	int species = variant_id;
	float rows = species == 0 ? 3.0 : (species == 3 ? 4.0 : 6.0);
	float count = species == 0 ? 6.0 : (species == 1 ? 18.0 : (species == 2 ? 8.0 : (species == 3 ? 5.0 : (species == 4 ? 17.0 : 12.0))));
	float tier = floor(i / count);
	float z = tier / rows;
	float angle = TAU * (mod(i, count) + 0.38 * tier) / count;
	float spin = 0.19 * t + TAU * voyage.z;
	float x = 0.0;
	float y = 0.0;
	float height = 0.0;
	float ridge = 0.0;
	float unfold = growth(0.051 * tier + 0.091 * seed);
	power = 1.0;
	if (id < PETALS_PER_FLOWER) {
		if (tier >= rows) {
			power = 0.0;
			tag = vec2(0.0);
			hue = vec3(0.0);
			return vec2(0.0);
		}
		float len = (0.412 - 0.301 * z) * (0.94 + 0.14 * seed);
		float sway = sin(2.71 * t + angle * 2.0 + 6.11 * seed);
		float arch = petal_edge(pow(u, 1.42));
		float width = 0.94 * PI / count;
		float fold = 1.0 - 0.74 * unfold;
		float bend = sin(PI * u + 0.39 * z + 0.07 * sway);
		float furl = sin(PI * u * 0.5);
		x = len * (0.047 + u) * (1.119 - 0.777 * fold);
		y = len * v * width * pow(arch, 0.47);
		height = len * (0.086 + fold * (0.81 * furl + 0.37 * bend));
		height += 0.061 * z + 0.019 * sway * u;
		ridge = square(v) * pow(arch, 0.67);
		height += len * (0.29 * ridge - 0.103 * arch);
		if (species == 0) {
			// Six broad, reflexed tepals with recurved tips.
			height -= 0.154 * u * u * u * unfold;
			y *= 0.96 + 0.26 * sin(PI * u);
			angle += 0.211 * u + z * 1.531;
		} else if (species == 1) {
			// A chrysanthemum turns each slender tip inward.
			float curl = (2.83 - 1.61 * unfold + 0.87 * z) * pow(u, 2.7);
			x -= len * (1.0 - cos(curl)) * 0.34;
			y += 0.053 * u * sin(PI * u + seed);
			height += 0.151 * sin(curl) * u;
			angle += u * (0.36 + 0.27 * z);
		} else if (species == 2) {
			// Overlapping spiral petals. The outer lip rolls out before
			// the core, leaving a deep cup between neighbouring turns.
			x *= 0.991 + 0.048 * sin(3.73 * u + seed);
			y *= 1.39 + 0.19 * v;
			height += 0.077 * u * (0.74 + v * arch) + 0.026 * sin(6.71 * v + seed) * u * arch;
			angle += 0.83 * u + 0.107 * v * arch;
		} else if (species == 3) {
			float ruffle = 0.041 * sin(14.26 * v + u * 18.73 + t * 0.76);
			y *= 1.07 + 0.31 * cos(TAU * u + 0.46);
			height += ruffle * pow(u, 1.71) * sqrt(arch) + 0.087 * cos(5.14 * u);
			angle += 0.41 * sin(3.86 * u);
		} else if (species == 4) {
			y *= 0.34 + 0.14 * cos(u * 21.2);
			height += 0.079 * sin(u * 8.7 + z * 6.69) * u;
			angle += 0.46 * sin(3.47 * u + 4.71 * z);
		} else {
			y *= 1.18 - 0.47 * u;
			height += 0.193 * ridge * u + 0.062 * sin(2.14 * u);
			angle += 0.41 * pow(u, 2.0);
		}
		height *= 0.91 + 0.09 * cos(angle + 1.61 * t);
		hue = mix(jewel.rgb, air.rgb, clamp(0.071 + 0.76 * z + 0.143 * cos(angle * 2.0), 0.0, 1.0));
		if (species == 2) {
			hue = mix(vec3(1.0, 0.027, 0.079), vec3(1.0, 0.126, 0.51), z);
		}
		if (species == 0 || species == 3) {
			hue = mix(mix(daystar.rgb, jewel.rgb, seed), OPAL, 0.29 * u);
		}
		power = 0.67 + 0.21 * cos(angle + 1.9 * t - 0.93 * v) + 0.147 * seed;
		tag = vec2(z, seed);
	} else {
		float j = i - float(PETALS_PER_FLOWER);
		angle = 2.399963 * j;
		float scale = growth(0.24) * (0.42 + 0.58 * seed);
		x = 0.104 * u * u * scale;
		height = 0.096 + 0.167 * scale * u;
		float pollen = sqrt(max(0.0, 1.0 - square((u - 0.94) / 0.06)));
		float filament_width = (0.0021 + 0.009 * pollen) * (1.0 - smoothstep(0.968, 1.0, u));
		y = 0.021 * sin(2.43 * u + t) * u * scale + v * filament_width;
		hue = mix(GOLD, daystar.rgb, seed);
		tag = vec2(j, seed);
		power = 0.81 * scale;
	}
	vec3 p = vec3(turn(angle + spin) * vec2(x, y), height);
	p.z -= 0.091;
	p.xz = turn(0.23 * sin(t * 0.68 + 4.67 * voyage.z)) * p.xz;
	p.yz = turn(0.31 + 0.369 * cos(0.59 * t)) * p.yz;
	float zoom = (species == 3 || species == 2 ? 0.844 : 0.964) + 0.071 * track();
	return p.xy * zoom / (1.0 - 0.89 * p.z);
}

vec4 silk_petal(int id, vec2 st, vec2 tag, vec3 hue) {
	float u = st.x;
	float v = st.y;
	if (id >= PETALS_PER_FLOWER) {
		float light = 0.236 + 0.39 * quill(v, 0.18) + 0.43 * smoothstep(0.89, 0.93, u);
		return vec4(hue * light * (1.0 - 0.39 * abs(v)), 0.61);
	}
	float x = abs(v);
	float t = voyage.x;
	float midrib = quill(v, 0.027);
	float veins = quill(repeat_center(u - 0.28 * x + 0.046 * sin(6.9 * v), 13.73), 0.098);
	float threads = quill(repeat_center(v + 0.18 * sin(5.1 * u + tag.y), 23.0), 0.149);
	float rim = quill(x - 0.961, 0.031) + 0.81 * quill(u - 0.987, 0.017);
	float top = square(max(0.0, u - 0.061));
	float sheen = 0.39 + 0.61 * square(cos(3.19 * u + 4.16 * v - 1.77 * t + 9.12 * tag.y));
	float body = 0.061 + 0.13 * u + 0.153 * top + 0.116 * threads;
	body *= 0.37 + 0.71 * sheen;
	vec3 cloth = hue * body;
	cloth += mix(GOLD, hue, u) * (0.19 * midrib + 0.146 * veins) * (1.0 - u * 0.41);
	cloth += mix(OPAL, daystar.rgb, tag.y) * 0.43 * rim;
	cloth += mix(hue, OPAL, 0.31) * 0.154 * glow_line(x - 0.917, 0.169) * sheen;
	if (variant_id == 0 || variant_id == 3) {
		vec2 tile = vec2(17.0 * u + 2.41 * v, v * 7.21);
		float k = hash21(floor(tile) + tag.y);
		float dot_mask = exp(-length(fract(tile) - 0.5) * 8.4) * smoothstep(0.371, 0.806, k);
		cloth += daystar.rgb * dot_mask * (1.0 - smoothstep(0.29, 0.66, u));
	}
	return vec4(cloth, 0.781 + 0.21 * u);
}
