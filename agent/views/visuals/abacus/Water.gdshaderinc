// The same light field crosses both surfaces. Warp the ripples before
// finding the two closest wavelets, then focus light along their seam.
float caustics(vec2 p, float time) {
	vec2 q = p * 5.7;
	q += 0.27 * sin(vec2(1.79, 1.31) * q.yx + vec2(0.83, -1.51) * time);
	q += 0.24 * sin(1.07 * q + 0.91 * time) + 0.19 * time;
	vec2 cell = floor(q);
	vec2 f = fract(q);
	vec2 near = vec2(9.0);
	for (int i = 0; i < 9; i++) {
		vec2 shift = vec2(float(i % 3 - 1), float(i / 3 - 1));
		float seed = 6.28 * hash21(cell + shift);
		vec2 node = 0.5 + 0.34 * sin(vec2(seed, seed * 2.61) + vec2(1.31, 1.85) * time);
		vec2 delta = shift + node - f;
		float r2 = dot(delta, delta);
		near = vec2(min(near.x, r2), min(near.y, max(near.x, r2)));
	}
	float seam = sqrt(near.y) - sqrt(near.x);
	return exp(-15.4 * seam) * smoothstep(0.067, 0.57, near.x);
}
