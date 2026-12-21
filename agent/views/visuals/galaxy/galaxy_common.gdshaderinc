// GALAXY shared helpers — port of `src/shaders/noise.glsl` plus the integer hashing the
// particle field needs to turn an instance id into the eight seeds the forms consume.

uniform float wave_radius = 6.0;
uniform vec4 giant_body = vec4(0.0);
uniform vec4 companion_body = vec4(0.0);
uniform float giant_light = 0.0;
uniform float giant_heat = 0.0;

// The stereographic lens keeps a sphere's outline circular at the edges
// of a wide frame. At the optical axis its scale matches the pinhole lens.
vec3 encounter_ray(vec2 plane) {
	float d = dot(plane, plane) * 0.25;
	return vec3(plane, 1.0 - d) / (1.0 + d);
}

float disk_cover(vec3 ray, vec4 body) {
	float along = max(0.0, dot(ray, body.xyz));
	float separation = length(body.xyz - ray * along) / body.w;
	return 1.0 - smoothstep(0.97, 1.17, separation);
}

// Intersect the same cones in every pass. Only extinguish galaxy light.
// The chat under the canvas never participates in stellar occultation.
float stellar_transmission(vec2 plane) {
	if (giant_light < 0.0001) {
		return 1.0;
	}
	vec3 ray = encounter_ray(plane);
	float cover = disk_cover(ray, giant_body);
	if (companion_body.w > 0.001) {
		cover = max(cover, disk_cover(ray, companion_body));
	}
	return 1.0 - cover * giant_light;
}

// The gas and the stellar nurseries share a spiral in the same inclined plane.
const float GALAXY_TILT = 0.34;

float spiral_phase(float r) {
	return 3.08 * log(1.0 + r * 1.72) + 0.12 * sin(2.85 * r) - 0.81;
}

// A small, bounded shear keeps a single density wave intact over long sessions.
// Rotate at slightly different rates within each arm without winding up the disk.
float spiral_shear(float r, float clock) {
	return 0.18 * sin(clock * 0.14 - r * 1.64) + 0.075 * sin(clock * 0.24 + r * 3.52);
}

float stellar_nursery(float r, float arm) {
	float band = sin(9.4 * r + arm * 4.0 + sin(7.1 * r));
	float knots = sin(26.0 * r + arm * 3.1 + 1.7 * sin(15.0 * r));
	return smoothstep(0.34, 0.97, 0.72 * band + 0.35 * knots);
}

float gaussian(float x) {
	return exp(-x * x);
}

// A wide light front follows each arm's actual distribution of young stars.
float arm_light(float r, float nursery) {
	return gaussian((r - wave_radius + 0.19 * nursery) * 2.35) * smoothstep(0.28, 0.95, r);
}

// Near edge of the disk and its gravitationally bent far side, in horizon radii.
// The approaching side is hotter. Phase travels along each filament.
vec3 accretion_light(vec2 p, float time, float pixel) {
	float radius = length(p);
	float x = abs(p.x);
	float side = p.x / max(radius, 0.001);
	float phi = atan(p.y, p.x + 1e-5);
	float arc = radius - 1.09 - max(-p.y, 0.0) * 0.28;
	float doppler = 0.79 + side * 0.32;
	float ripple = 0.78 + 0.15 * sin(arc * 74.0 + 4.0 * phi - time * 2.1)
		+ 0.07 * sin(arc * 134.0 - 7.0 * phi + time * 3.0);
	float ring = gaussian((radius - 1.052) / (0.014 + pixel));
	float crown = gaussian(arc * 6.2) * ripple;
	float y = p.y - 0.13 * sqrt(max(0.0, 1.0 - x * x * 0.04));
	float thread = y / (0.066 + x * 0.035);
	float plasma = gaussian(thread) * (0.74 + 0.26 * sin(thread * 9.0 + p.x * 3.0 - time * 2.6));
	float disk = (plasma + gaussian(thread * 0.34) * 0.17) * exp(-0.49 * x);
	vec3 heat = mix(vec3(1.0, 0.29, 0.065), vec3(1.0, 0.71, 0.34), 0.5 + 0.5 * side);
	vec3 glow = heat * (crown * 0.87 + disk * 1.65 + 0.15 * gaussian(arc * 1.65));
	glow += vec3(1.0, 0.87, 0.65) * (ring * 1.15 + 0.45 * gaussian(arc * 24.0));
	return glow * doppler * smoothstep(0.96, 1.035, radius);
}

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
	vec3 pigment = mix(vec3(0.07, 0.24, 0.68), vec3(0.66, 0.22, 0.08),
		smoothstep(-0.27, 0.37, hue.r - hue.b));
	pigment = mix(pigment, vec3(0.65, 0.08, 0.31), max(0.0, min(hue.r, hue.b) - hue.g));
	vec3 ink = mix(vec3(0.12, 0.16, 0.32), pigment, chroma);
	return clamp(ink * 0.62, vec3(0.06), vec3(0.42));
}
#endif
