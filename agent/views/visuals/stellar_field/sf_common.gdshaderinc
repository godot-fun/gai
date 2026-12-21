// Shared by the 3D point generators and the camera rays through the disk.
float sf_hash11(float n) {
	float p = fract(n * 0.1031);
	p *= p + 33.33;
	return fract(p * (p + p));
}

float sf_hash12(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float sf_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(sf_hash12(cell), sf_hash12(cell + vec2(1, 0)), f.x),
		mix(sf_hash12(cell + vec2(0, 1)), sf_hash12(cell + vec2(1)), f.x), f.y);
}

float sf_fbm(vec2 p) {
	float cloud = 0.0;
	float weight = 0.53;
	for (int octave = 0; octave < 4; octave++) {
		cloud += weight * sf_noise(p);
		p = mat2(vec2(1.64, 1.23), vec2(-1.23, 1.64)) * p + vec2(12.7, -8.9);
		weight *= 0.5;
	}
	return cloud;
}

vec2 sf_rotate(vec2 p, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

vec3 sf_rot_y(vec3 p, float angle) {
	vec2 v = sf_rotate(p.xz, angle);
	return vec3(v.x, p.y, v.y);
}

vec3 sf_rand_dir(float a, float b) {
	float z = a * 2.0 - 1.0;
	float r = sqrt(max(1.0 - z * z, 0.0));
	float phi = b * TAU;
	return vec3(r * cos(phi), z, r * sin(phi));
}

float sf_gauss(float x) {
	return exp(-x * x);
}

// A logarithmic density wave. The stars and the absorbing dust use this same phase.
float sf_arm_angle(float r) {
	return 3.46 * log(1.0 + r * 7.65) - 5.80 + 0.095 * sin(r * 9.0);
}

// Unwind the disk before filtering. Turbulence stretches along the arms while
// the two high-frequency dust lanes stay narrow across them.
vec3 sf_dust_lanes(vec2 p, float r, float seed) {
	vec2 arm = sf_rotate(p, -sf_arm_angle(r));
	vec2 gas = vec2(arm.x * 4.8, arm.y * 8.2) + vec2(seed, -6.8);
	float fold = sf_fbm(gas + sf_noise(p * 9.7) * 0.43);
	float grit = sf_fbm(p * 25.0 + fold * 2.56 + seed);
	vec2 ridge = sf_rotate(arm, 0.76 * (fold - 0.5) + 0.35 * (grit - 0.5));
	float transverse = ridge.y / (r + 0.04);
	float lane = sf_gauss((transverse - 0.20 * sign(ridge.x)) * 7.8);
	lane += 0.67 * sf_gauss((transverse + 0.35 * sign(ridge.x)) * 13.4);
	return vec3(fold, grit, 1.0 - 0.94 * lane);
}

// Overlap four bilinear footprints to reconstruct the gas column. At a
// texel centre this averages 3x3 samples. Stars and sky see the same optical depth.
vec4 sf_volume_sample(sampler2D volume, vec2 uv) {
	vec2 h = vec2(2.0 / 3.0) / vec2(textureSize(volume, 0));
	vec4 a = textureLod(volume, uv + h, 0.0) + textureLod(volume, uv - h, 0.0);
	vec4 b = textureLod(volume, uv + vec2(h.x, -h.y), 0.0) + textureLod(volume, uv + vec2(-h.x, h.y), 0.0);
	return 0.25 * (a + b);
}

// The emitting gas and the particle ribbons trace the same folded surface.
float sf_lobe_radius(vec2 dir, float t, float seed, float time) {
	float lobe = abs(t);
	float bell = 0.135 + 0.474 * sin(pow(lobe, 0.87) * 2.77);
	float fold = sf_noise(dir * 2.65 + vec2(t * 1.7, seed + t * 3.0));
	vec2 petals = sf_rotate(dir, 0.43 * t + 0.07 * sin(time * 0.35));
	float pleat = 2.0 * petals.x * petals.y;
	return bell * (0.815 + 0.38 * fold + 0.086 * (2.0 * pleat * pleat - 1.0));
}

float sf_gather(float age) {
	return smoothstep(0.92, 3.18, age);
}

// Positions and radii shared by the two planets, their dust wakes and the
// shadows they cast across the outer rings. Coordinates precede the global spin.
vec4 sf_planet(bool inner, float t) {
	float phase = inner ? t * 0.43 : 2.73 + t * 0.092;
	float r = inner ? 0.568 : 0.852;
	float y = (inner ? 0.029 : 0.060) * sin(phase + 0.61);
	return vec4(cos(phase) * r, y, sin(phase) * r, inner ? 0.043 : 0.064);
}

// Temperature runs from young, ionising stars to old red giants. Ink uses pigments
// rather than an RGB inversion so the blue filaments stay blue on a white page.
#ifdef SF_INK
vec3 sf_star_tint(float temperature, float heat) {
	vec3 tint = mix(vec3(0.015, 0.39, 0.48), vec3(0.045, 0.16, 0.46), smoothstep(0.03, 0.27, temperature));
	tint = mix(tint, vec3(0.36, 0.105, 0.52), smoothstep(0.29, 0.53, temperature));
	tint = mix(tint, vec3(0.74, 0.185, 0.15), smoothstep(0.52, 0.76, temperature));
	tint = mix(tint, vec3(0.76, 0.41, 0.08), smoothstep(0.76, 1.0, temperature));
	return mix(tint, vec3(0.045, 0.07, 0.22), heat * 0.72);
}
#else
vec3 sf_star_tint(float temperature, float heat) {
	vec3 tint = mix(vec3(0.14, 0.88, 1.0), vec3(0.16, 0.39, 1.0), smoothstep(0.04, 0.28, temperature));
	tint = mix(tint, vec3(0.64, 0.26, 1.0), smoothstep(0.29, 0.52, temperature));
	tint = mix(tint, vec3(1.0, 0.21, 0.31), smoothstep(0.53, 0.72, temperature));
	tint = mix(tint, vec3(1.0, 0.67, 0.22), smoothstep(0.72, 0.97, temperature));
	return mix(tint, vec3(1.0, 0.96, 0.86), heat);
}
#endif
