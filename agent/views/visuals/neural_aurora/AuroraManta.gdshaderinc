// A deforming three-dimensional disk, sampled along span and chord. The
// trailing edge follows the leading edge with a time lag. The projected span
// shortens as the wings rise, keeping the apparent fin length near constant.
const int FIN_PARTS = 25;

vec3 fin_surface(float s, float u, float t) {
	float a = abs(s);
	float front = -0.174 - 0.059 * sin(3.46 * a) + 0.224 * a * a;
	float chord = 0.412 * pow(max(0.0, 1.0 - pow(a, 0.84)), 0.617);
	float chord_lag = mix(u, 0.51, smoothstep(0.67, 1.0, a));
	float wave = 1.94 * t - 2.71 * a - 0.982 * chord_lag;
	float flap = sin(wave);
	float x = 0.661 * s * (1.0 - 0.219 * square(flap) * a);
	float y = front + u * chord + a * a * (0.054 * cos(wave) - 0.024);
	float ridge = glow_line(s, 0.14) * sqrt(petal_edge(u));
	float z = 0.313 * pow(a, 1.61) * flap + 0.092 * ridge;
	z += 0.044 * sin(PI * u) * (1.0 - a) * cos(3.61 * a + 0.917 * t);
	return vec3(x, y, z);
}

vec2 manta(int id, vec2 st, out vec2 tag, out vec3 hue, out float power) {
	int animal = id / FIN_PARTS;
	int part = id % FIN_PARTS;
	float u = st.x;
	float v = st.y;
	float seed = voyage.z;
	float f = float(animal);
	float side = part % 2 == 0 ? -1.0 : 1.0;
	float t = voyage.x + 6.74 * f + seed * 3.16;
	float time = voyage.y;
	float lag = 0.5 + 0.5 * cos(t * 1.61 - u * 2.86);
	float speed = growth(0.013);
	bool hero = animal == 2;
	vec3 p;
	hue = mix(COLD, JADE, 0.126 + 0.487 * seed);
	if (variant_id == 3 || variant_id == 4) { hue = mix(air.rgb, jewel.rgb, 0.419); }
	tag = vec2(f, 0.0);
	power = hero ? 1.0 : (variant_id % 2 == 1 ? 0.44 : 0.0);
	if (part < 12) {
		float j = floor(float(part) * 0.5);
		float s = (0.047 + 0.084 * j) * side;
		vec3 base = fin_surface(s, 0.979, t);
		float length_scale = (0.397 - 0.031 * j) * u * (0.54 + 0.46 * speed);
		vec2 flow = axis(t * 1.71 - 8.98 * u + 0.46 * j);
		float wave = 0.067 * u * sin(8.17 * u - 1.81 * t + j);
		float width = (0.014 + 0.031 * lag) * petal_edge(u);
		p = base + vec3(wave + v * width, length_scale, 0.13 * u * flow.x);
		p.x += u * (0.079 * side * sin(PI * u) + 0.146 * cos(t * 0.71));
		hue = mix(hue, GOLD, 0.79 * u);
		power *= 0.33 + 0.071 * j;
	} else if (part == 12) {
		vec3 base = fin_surface(0.0, 0.97, t);
		float bend = sin(t * 1.64 - 8.6 * u);
		p = base + vec3(u * (0.153 * bend + 0.292 * cos(t * 0.914)), 0.429 * u, 0.071 * u * cos(t * 2.26 - u * 6.7));
		p.x += v * (0.008 + 0.009 * square(1.0 - u)) * (1.0 - 0.86 * u);
		hue = mix(hue, GOLD, 0.529);
	} else if (part < 17) {
		float j = part < 15 ? 0.0 : 1.0;
		float a = 0.099 + 0.061 * j;
		p = fin_surface(side * a, 0.046, t);
		float horn = (1.0 - 0.41 * u) * (0.026 - 0.017 * j);
		p.x += side * (0.024 * sin(4.7 * u) + horn * v);
		p.y -= (0.094 - 0.037 * j) * u;
		p.z += 0.041 * sin(3.4 * u) + 0.021 * cos(t + 1.7 * u) * u;
	} else if (part < 19) {
		p = fin_surface(side * u, v * 0.5 + 0.5, t);
		float pigment = 0.51 + 0.44 * sin(4.71 * u + 2.7 * v + 1.6 * t);
		hue = mix(hue * 0.57 + AZURE * 0.43, hue, pigment);
		power *= 0.83 + 0.31 * sin(8.1 * u - 1.67 * t + 1.9 * v);
	} else if (part < 23) {
		float edge = part >= 21 ? 0.993 : 0.009;
		p = fin_surface(side * u, edge, t);
		p.y += v * 0.0073;
		p.z += v * 0.004;
		hue = mix(hue, GOLD, edge * 0.91);
	} else {
		p = fin_surface(side * 0.136, 0.027, t);
		p += vec3((u - 0.5) * 0.051, v * 0.019, 0.01);
	}
	float roll = 0.41 * cos(0.671 * t + seed * TAU);
	float pitch = 0.361 + 0.216 * sin(0.873 * t);
	if (hero && variant_id == 4) { roll += 0.431; }
	p.yz = turn(pitch) * p.yz;
	p.xz = turn(roll) * p.xz;
	float yaw = 0.43 * sin(0.467 * t) + 0.34 * (seed - 0.5);
	if (hero && variant_id == 2) { yaw += 0.61; }
	p.xy = turn(yaw) * p.xy;
	float entry = mix(0.83, 0.699, smoothstep(1.0, 1.56, extent.x));
	float scale = hero ? (mix(entry, 0.91, speed) + 0.047 * track()) : 0.314 + 0.083 * f;
	scale *= mix(0.694, 1.0, smoothstep(1.0, 1.56, extent.x));
	vec2 center = vec2(0.118 * sin(t * 0.516), -0.095 - 0.074 * track());
	if (!hero) {
		center = vec2((f - 0.5) * min(1.196, extent.x * 0.706), 0.226 - 0.328 * f - 0.24 * track());
	}
	float projection = 1.0 - 0.586 * p.z;
	return center + scale * p.xy / projection;
}

vec4 manta_light(int id, vec2 st, vec2 tag, vec3 hue) {
	int part = id % FIN_PARTS;
	float u = st.x;
	float v = st.y;
	float t = voyage.x;
	float x = abs(v);
	if (part < 12) {
		float flow = 0.3 + 0.66 * square(cos(u * 19.27 + float(part) - t * 2.3));
		float trail = quill(x - 0.809, 0.11) + 0.64 * quill(v, 0.13);
		return vec4(hue * (0.039 + 0.22 * trail) * flow * petal_edge(u), 0.0);
	}
	if (part < 17) {
		float rim = quill(x - 0.77, 0.118);
		vec3 shine = hue * (0.139 + 0.317 * rim) + GOLD * 0.18 * quill(v, 0.083);
		return vec4(shine * (1.0 - smoothstep(0.837, 1.0, u)), 0.63);
	}
	if (part < 19) {
		float y = 0.5 + 0.5 * v;
		vec2 wing = vec2(u, v * 0.36);
		float ripple = turbulence(wing * vec2(13.7, 6.1) + vec2(t * -0.316, voyage.z * 9.31));
		float veins = u * (0.84 + 0.21 * v) + 0.019 * ripple;
		float ray = quill(repeat_center(veins, 34.73), 0.076);
		float contour = quill(repeat_center(u - 0.24 * v * v + 0.19 * v, 7.34), 0.023);
		float flare = max(0.0, cos(11.6 * u - 4.61 * t - v * 3.71));
		vec3 base = mix(AZURE * 0.13, hue * 0.072, u);
		vec3 lines = hue * (0.112 * ray + 0.112 * contour * x + 0.031 + 0.341 * square(ripple));
		float central = exp(-u * 11.37);
		lines += hue * (0.364 * square(flare) * square(ripple) + 0.36 * central);
		vec2 tile = vec2(32.0 * u, v * 11.0 + 7.31 * u);
		float k = hash21(floor(tile) + voyage.z * 17.36);
		float spot = length(fract(tile) - 0.5);
		float freckles = smoothstep(0.53, 0.884, k) * exp(-spot * 11.1);
		lines += mix(GOLD, OPAL, k) * freckles * (0.93 + 0.77 * sin(t * 2.71 + 13.21 * k));
		float edge = pow(x, 7.0);
		lines += hue * 0.254 * quill(veins - 0.046 - 0.072 * sin(PI * y), 0.006);
		vec3 light = base + lines + GOLD * (0.083 + 0.24 * ray) * edge;
		light += mix(COLD, OPAL, 0.43) * (quill(u - 0.046 * sin(PI * y), 0.0057) * 0.51 + 0.26 * quill(x - 0.881, 0.012));
		return vec4(light, 0.86 - 0.41 * u);
	}
	if (part < 23) {
		return vec4(hue * (0.18 + 0.79 * quill(v, 0.11)) * (1.0 - 0.37 * x), 0.37);
	}
	vec2 p = vec2(2.0 * u - 1.0, v);
	float eye = length(p);
	return vec4(GOLD * quill(eye - 0.512, 0.119) * 0.91 + OPAL * glow_line(length(p + 0.196), 0.086), cover(eye - 0.716, 0.063));
}
