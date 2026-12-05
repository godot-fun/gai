// Shared helpers for the STELLAR FIELD GPU universe.
// Included by the particle layers, the deep-space backdrop and the post pass so all three
// agree on hashing, noise, rotation and the camera projection.

// Sin hash: cheap enough for per-particle seeds computed once per vertex.
float sf_hash11(float n) {
	return fract(sin(n * 12.9898 + 78.233) * 43758.5453123);
}

// Hash without trigonometry, used by the full-screen noise fields.
float sf_hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float sf_noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	float n000 = sf_hash13(i);
	float n100 = sf_hash13(i + vec3(1.0, 0.0, 0.0));
	float n010 = sf_hash13(i + vec3(0.0, 1.0, 0.0));
	float n110 = sf_hash13(i + vec3(1.0, 1.0, 0.0));
	float n001 = sf_hash13(i + vec3(0.0, 0.0, 1.0));
	float n101 = sf_hash13(i + vec3(1.0, 0.0, 1.0));
	float n011 = sf_hash13(i + vec3(0.0, 1.0, 1.0));
	float n111 = sf_hash13(i + vec3(1.0, 1.0, 1.0));
	float nx00 = mix(n000, n100, u.x);
	float nx10 = mix(n010, n110, u.x);
	float nx01 = mix(n001, n101, u.x);
	float nx11 = mix(n011, n111, u.x);
	return mix(mix(nx00, nx10, u.y), mix(nx01, nx11, u.y), u.z);
}

float sf_fbm3(vec3 p) {
	float sum = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 3; i++) {
		sum += sf_noise3(p) * amp;
		p = p * 2.03 + vec3(11.3, 7.7, 3.1);
		amp *= 0.5;
	}
	return sum;
}

vec3 sf_rot_y(vec3 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec3(c * p.x - s * p.z, p.y, s * p.x + c * p.z);
}

// Uniform direction on the unit sphere from two [0, 1] seeds.
vec3 sf_rand_dir(float a, float b) {
	float z = a * 2.0 - 1.0;
	float r = sqrt(max(1.0 - z * z, 0.0));
	float phi = b * TAU;
	return vec3(r * cos(phi), z, r * sin(phi));
}

// Light theme. Additive light adds nothing to white chat, so the ink variants keep the same
// composition and spend brightness as alpha instead. The palette therefore becomes dark ink:
// values stay in the 0.10–0.45 band, which reads as specks on paper instead of white-on-white.
#ifdef SF_INK
vec3 sf_star_tint(float temperature, float heat) {
	// Near-black graphite. The ink pass sits *under* the light pass with mix blending, so its tone has
	// to stay below any page: on white it reads as dust, on a dark page it only deepens the black
	// instead of veiling it. That is what lets both passes run on every background, unflagged.
	vec3 cool = vec3(0.04, 0.04, 0.05);
	vec3 deep = vec3(0.02, 0.02, 0.03);
	vec3 warm = vec3(0.06, 0.04, 0.04);
	vec3 tint = mix(cool, deep, smoothstep(0.15, 0.7, temperature));
	tint = mix(tint, warm, smoothstep(0.72, 1.0, temperature) * 0.80);
	return mix(tint, warm, heat * 0.5);
}
#else
// Warm-to-cool stellar palette: blue-white, white, gold.
vec3 sf_star_tint(float temperature, float heat) {
	vec3 cool = vec3(0.44, 0.64, 1.0);
	vec3 white = vec3(1.0, 0.97, 0.90);
	vec3 gold = vec3(1.0, 0.70, 0.34);
	vec3 tint = mix(cool, white, smoothstep(0.15, 0.7, temperature));
	tint = mix(tint, gold, smoothstep(0.72, 1.0, temperature) * 0.75);
	return mix(tint, vec3(1.0, 0.88, 0.72), heat * 0.6);
}
#endif
