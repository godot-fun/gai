mat2 rotate_plane(float a) {
	float c = cos(a);
	float s = sin(a);
	return mat2(vec2(c, s), vec2(-s, c));
}

// Shoulder to tail, the stroke increases in amplitude and lags the trunk.
float spine(float x, float t) {
	float s = (0.96 - x) / 1.86;
	return 0.072 * sin(PI * s) + 0.018 * sin(t * 1.09 - 3.5 * s) +
	       s * s * s * (0.135 * sin(t * 1.09 - 5.6 * s) - 0.039);
}

vec3 anatomy(vec2 uv, int part, float t) {
	float u = uv.x;
	float a = (uv.y - 0.5) * TAU;
	vec2 ring = vec2(cos(a), sin(a));
	float side = part == 1 || part == 3 ? 1.0 : -1.0;
	float blade = sqrt(max(0.0, 4.0 * u * (1.0 - u)));
	vec3 p;
	if (part == 0) {
		float x = 0.96 - 1.86 * u;
		float brow = sqrt(1.0 - pow(1.0 - u, 13.0));
		float radius = brow * (pow(1.0 - u, 0.81) * (1.0 + 0.17 * sin(1.65 * PI * u)) + 0.06);
		float chest = 0.157 + 0.069 * smoothstep(0.02, 0.27, u);
		float keel = smoothstep(0.52, 0.98, u);
		p = vec3(x, ring.y * (radius * chest + 0.023 * keel), ring.x * radius * 0.217);
		p.yz *= 1.0 - smoothstep(0.965, 1.0, u);
		p.y += 0.046 * (1.0 - smoothstep(0.0, 0.29, u)) -
		       0.043 * smoothstep(0.06, 0.30, u) * (1.0 - smoothstep(0.30, 0.61, u));
	} else if (part <= 2) {
		// Long, curved pectorals with a scalloped leading edge.
		float stroke = 0.54 + 0.245 * sin(t * 0.8 - 1.9 * u + side * 0.76);
		float width = (0.072 + 0.055 * (1.0 - u)) * sqrt(max(0.0, 1.0 - u * u));
		float sweep = 0.35 - 0.53 * u - 0.087 * u * u;
		float lobe = 0.011 * sin(43.0 * u + 0.7 * sin(36.0 * u)) * blade;
		p.x = sweep + ring.x * width + max(0.0, ring.x) * lobe;
		p.y = -0.059 - u * (0.58 * sin(stroke) + 0.19) + 0.115 * u * u + 0.035 * ring.y * (1.0 - u);
		float socket = exp(-u * 6.8);
		p.y += socket * (0.091 - 0.115 * ring.x * ring.x);
		p.z = side * (0.113 + u * 0.601 * cos(stroke) + 0.044 * blade - 0.072 * ring.x * ring.x * socket);
	} else if (part <= 4) {
		// Swept lobes share an inserted root at the end of the peduncle.
		float chord = 0.125 * (1.0 - u) * (0.70 + 0.78 * blade);
		p.x = -0.864 - 0.322 * pow(u, 1.62) + chord * ring.x;
		p.y = 0.009 + 0.043 * (1.0 - u) * ring.y + 0.067 * u * u;
		p.z = side * (0.462 * u - 0.006);
	} else {
		p.x = -0.255 - u * 0.129 + (0.102 - 0.081 * u) * cos(a) * (1.0 - u);
		p.y = 0.067 + 0.091 * u;
		p.z = 0.032 * sin(a) * (1.0 - u);
	}
	return p;
}

vec3 swim(vec3 p, int part, float t) {
	if (part == 1 || part == 2) {
		p.y += spine(0.35, t);
	} else if (part == 3 || part == 4) {
		p.yz = rotate_plane(0.48 + 0.115 * sin(t * 0.61)) * p.yz;
		float root = spine(-0.84, t) + (p.x + 0.84) * 0.34 * cos(1.09 * t - 4.86);
		p.y += mix(spine(max(-0.90, p.x), t), root, smoothstep(0.0, 0.126, abs(p.z)));
	} else {
		p.y += spine(p.x, t);
	}
	p.yz = rotate_plane(0.30 + 0.123 * sin(0.54 * t)) * p.yz;
	p.xz = rotate_plane(-0.22 + 0.27 * cos(0.34 * t)) * p.xz;
	return p;
}

vec3 posed(vec2 uv, int part, float t) {
	return swim(anatomy(uv, part, t), part, t);
}

// Center, projected size and pitch on the crossing. The slight turn away
// leaves headroom when the upper fluke reaches the top of its stroke.
vec4 flight(float age, float aspect) {
	float progress = clamp((age + 2.0) / 22.0, 0.0, 1.0);
	float breath = sin(PI * progress);
	float turn = smoothstep(7.2, 11.8, age) * (1.0 - smoothstep(12.63, 15.85, age));
	float scale = 0.328 * min(1.0, aspect / 1.55) * (0.64 + 0.36 * breath) * (1.0 - 0.116 * turn);
	vec2 center = vec2(0.148 + 0.371 * progress,
	                   0.338 - 0.17 * breath + 0.009 * turn - 0.057 * smoothstep(14.05, 19.0, age));
	// On a tall canvas the apparent solar radius spans more of the
	// width. Curve away before the snout reaches the bright limb.
	center.x -= 0.074 * (1.0 - smoothstep(1.04, 1.774, aspect)) * smoothstep(6.5, 18.95, age);
	return vec4(center, scale, 0.34 * cos(PI * progress) + 0.154 * turn);
}

const float SHEDDING_START = 14.16;
const float SHEDDING_SPEED = 0.422;
const float TAIL_X = -1.25;

float dissolve_at(float x) {
	return SHEDDING_START + (x - TAIL_X) / SHEDDING_SPEED;
}
