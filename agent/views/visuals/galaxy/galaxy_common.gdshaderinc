// GALAXY shared helpers — port of `src/shaders/noise.glsl` plus the integer hashing the
// particle field needs to turn an instance id into the eight seeds the forms consume.

// 3D simplex noise — Ian McEwan / Ashima Arts (MIT).
vec3 mod289_3(vec3 x) { return x - floor(x * (1.0 / 289.0)) * 289.0; }
vec4 mod289_4(vec4 x) { return x - floor(x * (1.0 / 289.0)) * 289.0; }
vec4 permute(vec4 x) { return mod289_4(((x * 34.0) + 1.0) * x); }
vec4 taylor_inv_sqrt(vec4 r) { return 1.79284291400159 - 0.85373472095314 * r; }

float snoise(vec3 v) {
	const vec2 C = vec2(1.0 / 6.0, 1.0 / 3.0);
	const vec4 D = vec4(0.0, 0.5, 1.0, 2.0);
	vec3 i = floor(v + dot(v, C.yyy));
	vec3 x0 = v - i + dot(i, C.xxx);
	vec3 g = step(x0.yzx, x0.xyz);
	vec3 l = 1.0 - g;
	vec3 i1 = min(g.xyz, l.zxy);
	vec3 i2 = max(g.xyz, l.zxy);
	vec3 x1 = x0 - i1 + C.xxx;
	vec3 x2 = x0 - i2 + C.yyy;
	vec3 x3 = x0 - D.yyy;
	i = mod289_3(i);
	vec4 p = permute(permute(permute(
			i.z + vec4(0.0, i1.z, i2.z, 1.0))
			+ i.y + vec4(0.0, i1.y, i2.y, 1.0))
			+ i.x + vec4(0.0, i1.x, i2.x, 1.0));
	float n_ = 0.142857142857;
	vec3 ns = n_ * D.wyz - D.xzx;
	vec4 j = p - 49.0 * floor(p * ns.z * ns.z);
	vec4 x_ = floor(j * ns.z);
	vec4 y_ = floor(j - 7.0 * x_);
	vec4 x = x_ * ns.x + ns.yyyy;
	vec4 y = y_ * ns.x + ns.yyyy;
	vec4 h = 1.0 - abs(x) - abs(y);
	vec4 b0 = vec4(x.xy, y.xy);
	vec4 b1 = vec4(x.zw, y.zw);
	vec4 s0 = floor(b0) * 2.0 + 1.0;
	vec4 s1 = floor(b1) * 2.0 + 1.0;
	vec4 sh = -step(h, vec4(0.0));
	vec4 a0 = b0.xzyw + s0.xzyw * sh.xxyy;
	vec4 a1 = b1.xzyw + s1.xzyw * sh.zzww;
	vec3 p0 = vec3(a0.xy, h.x);
	vec3 p1 = vec3(a0.zw, h.y);
	vec3 p2 = vec3(a1.xy, h.z);
	vec3 p3 = vec3(a1.zw, h.w);
	vec4 norm = taylor_inv_sqrt(vec4(dot(p0, p0), dot(p1, p1), dot(p2, p2), dot(p3, p3)));
	p0 *= norm.x;
	p1 *= norm.y;
	p2 *= norm.z;
	p3 *= norm.w;
	vec4 m = max(0.6 - vec4(dot(x0, x0), dot(x1, x1), dot(x2, x2), dot(x3, x3)), 0.0);
	m = m * m;
	return 42.0 * dot(m * m, vec4(dot(p0, x0), dot(p1, x1), dot(p2, x2), dot(p3, x3)));
}

// Cheap turbulent vector field (3 noise taps instead of the 18 a true curl needs).
vec3 flow_noise(vec3 p) {
	return vec3(
		snoise(p),
		snoise(p + vec3(31.416, -47.853, 12.793)),
		snoise(p + vec3(-71.292, 19.581, 53.217))
	);
}

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

uint hash_u(uint x) {
	x ^= x >> 16u;
	x *= 0x7feb352du;
	x ^= x >> 15u;
	x *= 0x846ca68bu;
	x ^= x >> 16u;
	return x;
}

// Four seeds out of one 32-bit hash: the byte lanes hold the [0, 1) value the forms expect.
vec4 hash_seeds(uint hash) {
	return vec4(
		float(hash & 255u),
		float((hash >> 8u) & 255u),
		float((hash >> 16u) & 255u),
		float(hash >> 24u)) / 256.0;
}

// Box-Muller gaussian pair: the forms' radial scatter.
vec2 gauss2(vec2 u) {
	float r = sqrt(-2.0 * log(max(u.x, 1e-5)));
	float a = TAU * u.y;
	return r * vec2(cos(a), sin(a));
}

// Light theme. Additive light adds nothing to white chat — adding light to white leaves white —
// so the `_ink` variants compile the same bodies with `blend_mix` and spend the brightness the
// additive pass would have summed as alpha instead. The palette therefore becomes dark ink: the
// hue survives, the value drops into the 0.05–0.46 band, and the frame reads as ink on paper.
#ifdef GALAXY_INK
float galaxy_ink_level(vec3 light_col) {
	return dot(light_col, vec3(0.299, 0.587, 0.114));
}

// A bright star colour becomes dark ink of the same hue, never brighter than the ink band. A
// near-white star (most of the swarm) has no hue to keep, so its chroma fades the tint back to the
// slate the page reads as ink — otherwise white-hot cores turn a saturated green-blue.
vec3 galaxy_ink_tint(vec3 light_col) {
	float peak = max(max(light_col.r, light_col.g), light_col.b);
	float low = min(min(light_col.r, light_col.g), light_col.b);
	vec3 hue = light_col / max(peak, 1e-4);
	float chroma = clamp((peak - low) / max(peak, 1e-4) * 1.7, 0.0, 1.0);
	vec3 ink = mix(vec3(0.15, 0.18, 0.30), hue, chroma * 0.85);
	return clamp(ink * 0.62, vec3(0.06), vec3(0.42));
}
#endif
