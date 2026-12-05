// GOD MODE forms — direct port of `src/shaders/shapes.glsl`.
//
// Every particle carries 8 random seeds (a, b); each form maps those seeds to a target
// position + colour. Nothing is stored per form, so the swarm can blend between any two
// shapes and every particle keeps its own identity across a morph.

#include "res://agent/ui/visuals/god_mode/gm_common.gdshaderinc"

uniform float uTime = 0.0;
uniform float uGalaxyAngle = 0.0;
uniform float uDiskTime = 0.0;
uniform float uDnaAngle = 0.0;
uniform float uDnaTilt = 1.2;
uniform float uMorph = 1.0;
uniform int uFormA = 0;
uniform int uFormB = 0;
// how hard the last detonation is still pushing the supernova shell outward
uniform float uShellKick = 0.0;

const float GALAXY_TILT = 0.62;
const float DISK_TILT = 0.17;

// three.js matrices are column-major: keep the rotation order the original shader applies.
vec3 gm_rot_x(vec3 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec3(p.x, c * p.y - s * p.z, s * p.y + c * p.z);
}

vec3 gm_rot_y(vec3 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec3(c * p.x + s * p.z, p.y, -s * p.x + c * p.z);
}

vec3 gm_rot_z(vec3 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec3(c * p.x - s * p.y, s * p.x + c * p.y, p.z);
}

vec3 gm_set_xz(vec3 p, vec2 xz) {
	return vec3(xz.x, p.y, xz.y);
}

struct Shape {
	vec3 pos;
	vec3 color;
	float size;
	float alpha;
};

// The eight seeds are byte lanes: each lane holds one of only 256 values, so any structure
// built from a single lane lands on a lattice the eye sees as moire rings or spokes (a planet
// ring built from one lane renders as a handful of dotted circles). Mixing all lanes gives a
// value that behaves continuous.
float seed_mix(vec4 a, vec4 b) {
	return fract(dot(a, vec4(0.7213, 0.4137, 0.5311, 0.3941)) + dot(b, vec4(0.1273, 0.8317, 0.2213, 0.6473)));
}

// ── 0 · GALAXY ────────────────────────────────────────────────────────────────
Shape galaxy_shape(vec4 a, vec4 b) {
	Shape s = Shape(vec3(0.0), vec3(0.0), 1.0, 1.0);
	vec2 g1 = gauss2(b.xy);
	vec2 g2 = gauss2(vec2(b.z, a.z));
	if (a.w < 0.14) {
		// bulge
		vec3 p = vec3(g1.x, g1.y * 0.6, g2.x) * 0.38;
		p *= 1.0 + 0.6 * pow(a.x, 3.0);
		s.pos = gm_rot_x(gm_rot_y(p, uGalaxyAngle * 1.7), GALAXY_TILT);
		float k = clamp(length(p) / 0.9, 0.0, 1.0);
		s.color = mix(vec3(1.0, 0.88, 0.66) * 2.3, vec3(1.0, 0.7, 0.38) * 1.1, k);
		s.size = 0.9;
		s.alpha = 1.0;
		return s;
	}
	float r = 0.28 - log(1.0 - a.x * 0.982) * 1.12;
	float arm = floor(a.y * 2.0);
	float in_arm = step(0.24, fract(a.y * 2.0));
	float theta = arm * PI + 3.1 * log(r / 0.28 + 1.0);
	theta += g1.x * mix(1.4, 0.2 + 0.05 * r, in_arm);
	float h = g1.y * 0.1 * exp(-r * 0.3);
	vec3 p = vec3(cos(theta) * r, h, sin(theta) * r);
	vec3 p_xz = p + vec3(g2.x * (0.05 + 0.03 * r), 0.0, g2.y * (0.05 + 0.03 * r));
	s.pos = gm_rot_x(gm_rot_y(p_xz, uGalaxyAngle), GALAXY_TILT);
	float warm = 1.0 - smoothstep(0.5, 2.2, r);
	float dust = step(0.8, hash11(a.z * 917.0 + b.w * 31.0));
	vec3 blue = vec3(0.4, 0.64, 1.0);
	vec3 gold = vec3(1.0, 0.66, 0.32);
	s.color = mix(blue, gold, max(warm, dust * 0.9)) * mix(0.55, 1.15, in_arm);
	s.size = 1.0;
	s.alpha = mix(0.5, 1.0, in_arm) * (0.15 + 0.85 * (1.0 - smoothstep(3.0, 5.8, r)));
	if (b.w > 0.988) {
		s.color = vec3(0.85, 0.93, 1.0) * 3.0;
		s.size = 2.3;
		s.alpha = 1.0;
	}
	return s;
}

// ── 1 · BLACK HOLE (accretion disk + polar jets) ──────────────────────────────
Shape hole_shape(vec4 a, vec4 b, float scale) {
	Shape s = Shape(vec3(0.0), vec3(0.0), 1.0, 1.0);
	vec2 g1 = gauss2(b.yz);
	if (a.w < 0.07) {
		float side = a.y < 0.5 ? -1.0 : 1.0;
		float t = a.x;
		float rad = (0.05 + t * 0.38) * (0.35 + 0.65 * b.x);
		float ang = b.y * TAU + uTime * 3.0;
		vec3 p = vec3(cos(ang) * rad, side * (0.4 + t * 5.6), sin(ang) * rad);
		s.pos = gm_rot_x(p * scale, DISK_TILT);
		float pulse = pow(0.5 + 0.5 * sin(t * 18.0 - uTime * 7.0), 6.0);
		s.color = vec3(0.5, 0.75, 1.0) * (1.0 + 2.5 * pulse);
		s.size = 0.8;
		s.alpha = pow(1.0 - t, 1.5) * 0.9;
		return s;
	}
	float r = 1.0 + pow(a.x, 1.7) * 4.4;
	float omega = 2.4 * pow(r, -1.5);
	float theta = b.x * TAU + uDiskTime * omega;
	float h = g1.x * (0.012 + 0.018 * r);
	vec3 local = vec3(cos(theta) * r, h, sin(theta) * r);
	s.pos = gm_rot_x(local * scale, DISK_TILT);
	float T = pow(1.0 / r, 0.8);
	vec3 col = mix(vec3(0.75, 0.24, 0.06) * 0.7, vec3(1.0, 0.68, 0.3) * 1.4, smoothstep(0.2, 0.6, T));
	col = mix(col, vec3(1.0, 0.95, 0.86) * 2.6, smoothstep(0.62, 1.0, T));
	vec3 vel = gm_rot_x(vec3(-sin(theta), 0.0, cos(theta)), DISK_TILT);
	float doppler = 1.0 + 0.6 * vel.z;
	col *= doppler * (0.78 + 0.22 * sin(r * 13.0 + g1.y));
	s.color = col;
	s.size = 0.85;
	s.alpha = 0.1 + 0.9 * (1.0 - smoothstep(3.4, 5.4, r));
	return s;
}

// ── 2 · DNA double helix ──────────────────────────────────────────────────────
Shape dna_shape(vec4 a, vec4 b) {
	Shape s = Shape(vec3(0.0), vec3(0.0), 1.0, 1.0);
	float L = 10.0;
	float R = 0.95;
	float TW = 1.05;
	float GROOVE = 2.3;
	vec2 g1 = gauss2(b.xy);
	vec2 g2 = gauss2(vec2(b.z, a.z));
	vec3 p = vec3(0.0);
	vec3 col = vec3(0.0);
	float size = 1.0;
	float alpha = 1.0;
	if (a.w < 0.76) {
		float strand = step(0.38, a.w);
		float t = (a.x - 0.5) * L;
		float ang = t * TW + uDnaAngle + strand * GROOVE;
		p = vec3(cos(ang) * R, t, sin(ang) * R) + vec3(g1, g2.x) * 0.055;
		float pulse = pow(0.5 + 0.5 * sin(t * 1.4 - uTime * 2.6 + strand * PI), 10.0);
		col = mix(vec3(1.0, 0.68, 0.32), vec3(0.45, 0.72, 1.0), strand) * (1.1 + 2.4 * pulse);
	} else if (a.w < 0.93) {
		float k = floor(a.x * 40.0);
		float t = ((k + 0.5) / 40.0 - 0.5) * L;
		float ang = t * TW + uDnaAngle;
		vec3 pa = vec3(cos(ang) * R, t, sin(ang) * R);
		vec3 pb = vec3(cos(ang + GROOVE) * R, t, sin(ang + GROOVE) * R);
		float f = a.y;
		p = mix(pa, pb, f) + vec3(g2.x, g1.y, g2.y) * 0.02;
		col = mix(vec3(1.0, 0.72, 0.4), vec3(0.5, 0.75, 1.0), f) * 0.8;
		size = 0.8;
		alpha = 0.55 + 0.45 * sin(f * PI);
	} else {
		float t = (a.x - 0.5) * L * 1.25;
		float rr = 1.6 + pow(a.y, 0.7) * 2.6;
		float ang = b.y * TAU + uTime * 0.15 + t * 0.2;
		p = vec3(cos(ang) * rr, t, sin(ang) * rr);
		col = vec3(0.35, 0.55, 1.0) * 0.7;
		alpha = 0.45;
		size = 0.9;
	}
	s.pos = gm_rot_z(p, uDnaTilt);
	s.color = col;
	s.size = size;
	s.alpha = alpha;
	return s;
}

// ── 3 · NEBULA (domain-warped gas lobes) ──────────────────────────────────────
Shape nebula_shape(vec4 a, vec4 b) {
	Shape s = Shape(vec3(0.0), vec3(0.0), 1.0, 1.0);
	vec2 g1 = gauss2(b.xy);
	vec2 g2 = gauss2(vec2(b.z, a.z));
	float lobe = floor(a.w * 6.0);
	vec3 c = vec3(0.0);
	float rad = 3.4;
	if (lobe < 1.0) {
		c = vec3(-2.3, 0.5, -0.4);
		rad = 1.6;
	} else if (lobe < 2.0) {
		c = vec3(1.9, -0.3, 0.2);
		rad = 1.8;
	} else if (lobe < 3.0) {
		c = vec3(0.1, 1.2, -1.4);
		rad = 1.4;
	} else if (lobe < 4.0) {
		c = vec3(-0.6, -1.2, 1.0);
		rad = 1.3;
	} else if (lobe < 5.0) {
		c = vec3(3.0, 1.2, -1.8);
		rad = 1.2;
	}
	vec3 p = c + vec3(g1, g2.x) * rad * 0.55;
	float t = uTime * 0.12;
	float sheet = step(0.45, a.x);
	p.y = mix(p.y, c.y + 0.7 * sin(p.x * 1.1 + p.z * 0.7 + t * 2.0) + g2.y * 0.12, sheet * 0.85);
	p += 0.75 * vec3(sin(p.y * 1.25 + t * 1.7), sin(p.z * 1.05 + t * 1.3 + 1.7), sin(p.x * 1.15 + t * 1.5 + 3.1));
	p += 0.32 * vec3(sin(p.z * 2.4 - t * 2.3), sin(p.x * 2.1 + t * 1.9), sin(p.y * 2.7 - t * 2.1 + 0.5));
	float dens = exp(-dot(p - c, p - c) / (rad * rad));
	s.pos = gm_rot_y(p - vec3(0.4, 0.15, 0.0), uTime * 0.035);
	vec3 deep = vec3(0.06, 0.16, 0.75);
	vec3 ice = vec3(0.3, 0.72, 1.0);
	vec3 gold = vec3(1.0, 0.6, 0.26);
	vec3 col = mix(deep, ice, smoothstep(0.1, 0.8, dens));
	// warm emission knots where the gas is densest
	col = mix(col, gold, max(step(0.78, fract(b.w * 11.0)), smoothstep(0.75, 0.95, dens) * step(0.5, a.y)) * 0.9);
	s.color = col * (0.75 + 1.2 * dens);
	s.size = 1.6;
	s.alpha = 0.32 + 0.6 * dens;
	if (b.w > 0.993) {
		s.color = vec3(0.9, 0.95, 1.0) * 3.0;
		s.size = 2.0;
		s.alpha = 1.0;
	}
	return s;
}

// ── 4 · SINGULARITY (energy core, gyroscopic rings, light rays) ───────────────
Shape singularity_shape(vec4 a, vec4 b) {
	Shape s = Shape(vec3(0.0), vec3(0.0), 1.0, 1.0);
	vec2 g1 = gauss2(b.xy);
	vec2 g2 = gauss2(vec2(b.z, a.z));
	vec3 dir = normalize(vec3(g1, g2.x) + 1e-4);
	float pulse = 1.0 + 0.1 * sin(uTime * 3.2);
	if (a.w < 0.42) {
		float r = pow(a.x, 2.4) * 0.95 * pulse;
		s.pos = dir * r;
		s.color = mix(vec3(1.0, 0.95, 0.85) * 3.0, vec3(1.0, 0.7, 0.35) * 1.6, a.x);
		s.size = 0.8;
		s.alpha = 0.8;
	} else if (a.w < 0.78) {
		float idx = floor(a.y * 3.0);
		float dir_sign = mod(idx, 2.0) < 0.5 ? 1.0 : -1.0;
		float rr = 1.55 + idx * 0.5 + g2.y * 0.025;
		float ang = a.x * TAU + uTime * (1.4 - idx * 0.35) * dir_sign;
		vec3 p = vec3(cos(ang) * rr, g1.x * 0.02, sin(ang) * rr);
		p = gm_rot_z(p, idx * 0.9 + uTime * 0.13);
		p = gm_rot_x(p, 0.5 + idx * 1.1 + uTime * 0.21 * (idx + 1.0));
		s.pos = p;
		s.color = (dir_sign > 0.0 ? vec3(0.45, 0.72, 1.0) : vec3(1.0, 0.7, 0.36)) * 1.4;
		s.size = 0.75;
		s.alpha = 0.9;
	} else {
		float ray = floor(a.y * 48.0);
		vec3 rd = normalize(vec3(hash11(ray * 1.7) - 0.5, hash11(ray * 3.1 + 0.4) - 0.5, hash11(ray * 5.3 + 0.9) - 0.5));
		float len = 2.2 + 2.0 * hash11(ray * 9.7);
		float r = 0.9 + a.x * len;
		s.pos = rd * r + dir * 0.035 * (1.0 + a.x * 3.0);
		float wave = pow(0.5 + 0.5 * sin(a.x * 12.0 - uTime * 6.0 + ray), 6.0);
		s.color = mix(vec3(1.0, 0.8, 0.5) * 2.0, vec3(0.4, 0.65, 1.0), a.x) * (0.7 + 2.0 * wave);
		s.size = 0.7;
		s.alpha = (1.0 - a.x) * 0.9;
	}
	return s;
}

// ── 5 · PULSAR (fast-spinning neutron star, swept beams, equatorial wind) ─────
Shape pulsar_shape(vec4 a, vec4 b) {
	Shape s = Shape(vec3(0.0), vec3(0.0), 1.0, 1.0);
	vec2 g1 = gauss2(b.xy);
	vec2 g2 = gauss2(vec2(b.z, a.z));
	float spin = uTime * 3.4;
	// the magnetic axis is tilted off the spin axis, so the beams sweep like a lighthouse
	vec3 axis = gm_rot_y(gm_rot_x(vec3(0.0, 1.0, 0.0), 0.5), spin);
	vec3 perp1 = normalize(cross(axis, vec3(0.0, 1.0, 0.0)));
	vec3 perp2 = cross(axis, perp1);
	if (a.w < 0.05) {
		// the star itself: one impossibly bright point
		vec3 n = normalize(vec3(g1, g2.x) + 1e-4);
		s.pos = n * pow(a.x, 3.0) * 0.14;
		s.color = vec3(0.88, 0.95, 1.0) * 3.6 * (1.0 + 0.35 * sin(uTime * 9.0));
		s.size = 0.9;
		s.alpha = 1.0;
		return s;
	}
	if (a.w < 0.34) {
		// twin beams: flaring cones of radiation running out along both poles
		float side = a.y < 0.5 ? -1.0 : 1.0;
		float t = pow(a.x, 0.8);
		float ang = b.y * TAU + uTime * 11.0;
		float rad = (0.02 + 0.85 * t) * (0.4 + 0.6 * b.x);
		s.pos = axis * side * (0.25 + t * 3.6) + (perp1 * cos(ang) + perp2 * sin(ang)) * rad;
		// a pulse of emission travelling down each beam
		float wave = pow(0.5 + 0.5 * sin(t * 9.0 - uTime * 13.0), 4.0);
		s.color = vec3(0.55, 0.8, 1.0) * (1.1 + 3.4 * wave);
		s.size = 0.75;
		s.alpha = pow(1.0 - t, 1.2) * 0.95;
		return s;
	}
	if (a.w < 0.72) {
		// the equatorial wind: thinner and much closer in than the black hole's disk
		float r = 0.45 + pow(a.x, 0.7) * 2.1;
		float ang = b.x * TAU + uTime * (1.4 + 1.6 / max(r, 0.5));
		float h = g1.x * (0.008 + 0.014 * r);
		s.pos = gm_rot_y(vec3(cos(ang) * r, h, sin(ang) * r), spin * 0.2);
		float edge = 1.0 - smoothstep(0.9, 2.55, r);
		s.color = mix(vec3(0.32, 0.56, 1.0), vec3(0.86, 0.94, 1.0), edge) * 0.9;
		s.size = 0.75;
		s.alpha = 0.12 + 0.6 * edge;
		return s;
	}
	// the magnetosphere: a flattened halo of sparse plasma, a few sparks flaring in it.
	// Deliberately not laid out on discrete field-line meridians: that reads as a wire cage.
	vec3 n = normalize(vec3(g1, g2.x) + 1e-4);
	float rr = 1.05 + pow(b.z, 0.7) * 1.95;
	s.pos = gm_rot_y(vec3(n.x * rr, n.y * rr * 0.5, n.z * rr), spin * 0.5);
	float spark = pow(hash11(b.w * 71.3 + a.y * 19.1), 7.0);
	s.color = vec3(0.38, 0.62, 1.0) * (0.35 + 3.2 * spark);
	s.size = 0.55;
	s.alpha = 0.1 + 0.8 * spark;
	return s;
}

// ── 6 · PLANET RING (banded giant, ringlets with a Cassini division) ──────────
Shape planet_shape(vec4 a, vec4 b) {
	Shape s = Shape(vec3(0.0), vec3(0.0), 1.0, 1.0);
	if (a.w < 0.34) {
		// the body: a solid sphere, lit from the upper left, faint latitude bands
		vec3 n = normalize(vec3(gauss2(b.xy), gauss2(vec2(b.z, a.z)).x) + 1e-4);
		// the seeds sit on a lattice; a per-particle jitter turns it into a surface
		vec3 jitter = vec3(seed_mix(a, b.wzyx), seed_mix(b, a.wzyx), seed_mix(a.wzyx, b)) - 0.5;
		n = normalize(n + jitter * 0.12);
		vec3 light_dir = normalize(vec3(-0.55, 0.62, 0.56));
		float lit = 0.22 + 0.78 * smoothstep(-0.45, 0.9, dot(n, light_dir));
		float bands = 0.82 + 0.18 * sin(n.y * 11.0 + n.x * 2.4);
		vec3 base = mix(vec3(0.66, 0.46, 0.26), vec3(1.0, 0.86, 0.64), bands);
		// between area-uniform and volume-uniform: the centre stays filled, the limb keeps a
		// little density, and the camera-facing side is what lights up
		float facing = 0.4 + 0.6 * smoothstep(-0.25, 0.9, n.z);
		s.pos = n * pow(seed_mix(b, a), 0.42) * 1.12;
		s.color = base * lit * facing * 1.45;
		s.size = 1.5;
		s.alpha = 0.45 + 0.55 * lit;
		return s;
	}
	if (a.w < 0.985) {
		// the rings: fine ringlets, cut by a wide Cassini division. Radius and angle are
		// mixed seeds, not single lanes: a lane puts every particle on a ring of one of 256
		// radii, which renders as a few dotted circles instead of a sheet of ringlets.
		float radius_seed = seed_mix(a, b);
		float r = 1.36 + pow(radius_seed, 0.8) * 1.9;
		float dens = 0.74 + 0.26 * sin(r * 63.0 + radius_seed * 6.0);
		dens *= 0.74 + 0.26 * sin(r * 17.0 + 1.3);
		dens *= 0.25 + 0.75 * smoothstep(0.015, 0.13, abs(r - 2.0));
		// a thin bright outer edge, like the F ring
		dens = max(dens, step(3.12, r) * 0.85);
		float ang = seed_mix(b, a) * TAU + uTime * (0.5 + 0.3 / max(r, 0.6));
		float h = (seed_mix(a.wzyx, b) - 0.5) * 0.02 * (1.0 + 0.35 * r);
		s.pos = gm_rot_x(vec3(cos(ang) * r, h, sin(ang) * r), 0.44);
		vec3 inner = vec3(0.98, 0.84, 0.62);
		vec3 outer = vec3(0.6, 0.72, 1.0);
		s.color = mix(inner, outer, smoothstep(1.35, 3.35, r)) * (0.55 + 0.75 * dens);
		s.size = 1.1;
		s.alpha = 0.12 + 0.78 * dens;
		return s;
	}
	// shepherd moons: five bright points riding the ring plane. Each moon is a small clump,
	// not a ring of particles: spreading one orbit over every particle draws dotted circles.
	float idx = floor(a.y * 5.0);
	float moon_r = 1.55 + hash11(idx * 13.7) * 1.75;
	float moon_ang = hash11(idx * 7.3) * TAU + uTime * (0.45 + 0.35 / max(moon_r, 0.6));
	vec3 center = vec3(cos(moon_ang) * moon_r, 0.0, sin(moon_ang) * moon_r);
	center += vec3(seed_mix(a, b), seed_mix(b, a), seed_mix(a.wzyx, b.wzyx)) * 0.05 - 0.025;
	s.pos = gm_rot_x(center, 0.44);
	s.color = vec3(1.0, 0.95, 0.84) * 2.6;
	s.size = 1.4;
	s.alpha = 0.35;
	return s;
}

// ── 7 · WORMHOLE (throat tunnel, infalling streams, bright far mouth) ─────────
Shape wormhole_shape(vec4 a, vec4 b) {
	Shape s = Shape(vec3(0.0), vec3(0.0), 1.0, 1.0);
	vec2 g1 = gauss2(b.xy);
	vec2 g2 = gauss2(vec2(b.z, a.z));
	float spin = uTime * 0.9;
	vec3 near_col = vec3(0.42, 0.66, 1.0);
	vec3 far_col = vec3(1.0, 0.76, 0.46);
	if (a.w < 0.62) {
		// the throat wall: a stack of discrete ribs. Continuous depth smears into a halo;
		// ribs give the perspective the eye needs to read a tunnel.
		float rib = floor(a.x * 13.0);
		float depth = (rib + a.z) / 13.0;
		float ang = b.x * TAU + spin * (0.5 + 1.9 * depth) + rib * 0.6;
		float r = 3.0 * (1.0 - 0.66 * depth) + g1.x * 0.05;
		s.pos = vec3(cos(ang) * r, sin(ang) * r, 0.4 - depth * 3.8);
		// each rib is lit unevenly, so the tube looks like matter rather than a wire frame
		float uneven = 0.4 + 0.6 * hash11(rib * 5.7 + b.y * 3.1);
		s.color = mix(near_col, far_col, depth) * (0.8 + 0.9 * uneven);
		// far particles grow so depth of field cannot erase the tunnel
		s.size = 1.2 + 1.5 * depth;
		s.alpha = (0.8 + 0.4 * depth) * (0.6 + 0.4 * uneven);
		return s;
	}
	if (a.w < 0.86) {
		// infalling streams: fast spirals falling from the mouth to the far end
		float t = fract(a.y - uTime * 0.12);
		float ang = b.x * TAU + t * 6.0 + uTime * 2.8;
		// the streams ride the wall: a wider spread fills the tube in and hides the ribs
		float r = 3.0 * (1.0 - 0.66 * t) + g2.x * 0.06;
		s.pos = vec3(cos(ang) * r, sin(ang) * r, 0.5 - t * 3.9);
		s.color = mix(near_col, far_col, t) * (1.0 + 1.8 * smoothstep(0.65, 1.0, t));
		s.size = 0.65 + 1.1 * t;
		s.alpha = (0.15 + 0.5 * sin(t * PI)) * 0.55;
		return s;
	}
	if (a.y < 0.55) {
		// light at the end of the tunnel: a small disk of glow whose rim is the far mouth.
		// A solid ring of particles would read as a donut; a glow reads as distance.
		float ang = b.x * TAU + spin * 2.2;
		float rr = pow(a.x, 0.7) * 0.8;
		s.pos = vec3(cos(ang) * rr, sin(ang) * rr, -3.4);
		float pulse = 1.0 + 0.3 * sin(uTime * 2.6 + ang * 3.0);
		s.color = vec3(0.95, 0.97, 1.0) * 2.0 * pulse;
		s.size = 1.2 + 1.2 * (1.0 - a.x);
		s.alpha = 0.18 + 0.32 * (1.0 - a.x);
		return s;
	}
	// dust drifting across the mouth, in front of everything
	float ang = b.y * TAU + spin * 1.7;
	float r = 3.3 + pow(a.x, 0.7) * 2.4;
	s.pos = vec3(cos(ang) * r, sin(ang) * r, 1.0 + g2.y * 0.6);
	s.color = near_col * 0.7;
	s.size = 0.8;
	s.alpha = 0.06;
	return s;
}

// ── 8 · SUPERNOVA (hollow expanding shell, radial filaments, neutron star) ────
Shape supernova_shape(vec4 a, vec4 b) {
	Shape s = Shape(vec3(0.0), vec3(0.0), 1.0, 1.0);
	vec2 g1 = gauss2(b.xy);
	vec2 g2 = gauss2(vec2(b.z, a.z));
	vec3 dir = normalize(vec3(g1, g2.x) + 1e-4);
	// the shell keeps travelling outward for a moment after a detonation, then relaxes
	float radius = 2.35 + 1.0 * uShellKick;
	if (a.w < 0.5) {
		// the shell: a thin hollow sphere, so the middle of the frame stays empty
		s.pos = dir * radius * (1.0 + 0.09 * (seed_mix(a, b) - 0.5));
		// knots of denser ejecta, so the limb is not one uniform ring
		float knot = pow(0.5 + 0.5 * sin(dir.x * 7.3 + dir.y * 5.1 + dir.z * 6.7 + uTime * 0.6), 3.0);
		knot = 0.3 + 0.7 * knot;
		vec3 oxygen = vec3(0.28, 1.0, 0.96);
		vec3 hydrogen = vec3(1.0, 0.24, 0.3);
		s.color = mix(hydrogen, oxygen, knot) * (0.9 + 1.5 * knot);
		s.size = 0.85;
		s.alpha = 0.26 + 0.66 * knot;
		return s;
	}
	if (a.w < 0.68) {
		// the reverse shock: an inner shell of hot gas, close in around the remnant
		s.pos = dir * radius * (0.4 + 0.07 * (seed_mix(b, a) - 0.5));
		s.color = vec3(0.72, 0.9, 1.0) * 1.7;
		s.size = 0.7;
		s.alpha = 0.3;
		return s;
	}
	if (a.w < 0.87) {
		// radial filaments: matter thrown out along a limited set of directions, the
		// signature of a real remnant and the reason it does not read as a glowing ball
		float k = floor(b.y * 11.0);
		vec3 ray = normalize(vec3(hash11(k * 3.7), hash11(k * 7.1 + 0.3), hash11(k * 5.3 + 0.7)) - 0.5 + dir * 0.25);
		float r = radius * (0.5 + 0.85 * pow(seed_mix(b, a), 0.75));
		s.pos = ray * r;
		float near_core = 1.0 - smoothstep(radius * 0.5, radius * 1.3, r);
		s.color = mix(vec3(0.36, 0.9, 1.0), vec3(1.0, 0.5, 0.28), near_core) * (1.0 + 0.9 * near_core);
		s.size = 0.7;
		s.alpha = 0.16 + 0.55 * near_core;
		return s;
	}
	// the remnant's heart: a tiny, violent neutron star
	s.pos = dir * pow(a.x, 3.0) * 0.09;
	s.color = vec3(0.92, 0.96, 1.0) * 3.4 * (1.0 + 0.3 * sin(uTime * 7.0));
	s.size = 1.1;
	s.alpha = 1.0;
	return s;
}

// ── 9 · GLOBULAR CLUSTER (dense old core, tidal flattening, red giants) ───────
Shape cluster_shape(vec4 a, vec4 b) {
	Shape s = Shape(vec3(0.0), vec3(0.0), 1.0, 1.0);
	vec2 g1 = gauss2(b.xy);
	vec2 g2 = gauss2(vec2(b.z, a.z));
	vec3 dir = normalize(vec3(g1, g2.x) + 1e-4);
	// a power law in radius: the core is crowded, the halo is nearly empty
	float pick = seed_mix(a, b);
	float r = 2.05 * pow(pick, 2.0);
	vec3 p = vec3(dir.x * r, dir.y * r * 0.86, dir.z * r);
	p = gm_rot_y(p, pick * 0.12);
	p = gm_rot_x(p, 0.24);
	s.pos = p;
	float core = 1.0 - smoothstep(0.0, 1.15, r);
	// old stars are yellow-white; a handful of red giants carry the brightness
	float giant = pow(hash11(b.w * 37.7 + a.z * 11.3), 22.0);
	vec3 old = vec3(1.0, 0.93, 0.8);
	vec3 red_giant = vec3(1.0, 0.55, 0.28);
	s.color = mix(old, red_giant, giant) * (0.85 + 1.3 * core + 1.6 * giant);
	s.size = 0.7 + 1.9 * giant;
	s.alpha = 0.22 + 0.5 * core + 0.7 * giant;
	return s;
}

// ── 10 · COSMIC WEB (nodes joined by filaments, voids left empty) ─────────────
vec3 web_node(int i) {
	if (i == 0) {
		return vec3(-1.7, 0.5, -0.6);
	}
	if (i == 1) {
		return vec3(1.6, 0.9, 0.3);
	}
	if (i == 2) {
		return vec3(0.2, -1.5, -0.9);
	}
	if (i == 3) {
		return vec3(1.15, -0.6, 1.35);
	}
	if (i == 4) {
		return vec3(-1.2, -1.05, 0.9);
	}
	if (i == 5) {
		return vec3(0.1, 1.7, 1.1);
	}
	return vec3(-0.6, -0.25, -1.7);
}

vec2 web_edge(int e) {
	if (e == 0) {
		return vec2(0.0, 1.0);
	}
	if (e == 1) {
		return vec2(1.0, 3.0);
	}
	if (e == 2) {
		return vec2(3.0, 5.0);
	}
	if (e == 3) {
		return vec2(5.0, 0.0);
	}
	if (e == 4) {
		return vec2(0.0, 2.0);
	}
	if (e == 5) {
		return vec2(2.0, 4.0);
	}
	if (e == 6) {
		return vec2(4.0, 6.0);
	}
	if (e == 7) {
		return vec2(6.0, 5.0);
	}
	if (e == 8) {
		return vec2(2.0, 3.0);
	}
	if (e == 9) {
		return vec2(4.0, 0.0);
	}
	return vec2(6.0, 1.0);
}

Shape web_shape(vec4 a, vec4 b) {
	Shape s = Shape(vec3(0.0), vec3(0.0), 1.0, 1.0);
	vec2 g1 = gauss2(b.xy);
	vec2 g2 = gauss2(vec2(b.z, a.z));
	vec3 p = vec3(0.0);
	vec3 col = vec3(0.0);
	float size = 0.8;
	float alpha = 0.5;
	float t = seed_mix(a, b);
	if (a.w < 0.6) {
		// a filament: a thin gaussian tube along one edge, brightest where it meets a node
		vec2 edge = web_edge(int(floor(b.x * 11.0)));
		vec3 pa = web_node(int(edge.x));
		vec3 pb = web_node(int(edge.y));
		p = mix(pa, pb, t);
		// thin along the span, fraying open where it joins the clusters
		float thin = 0.035 + 0.11 * pow(abs(t - 0.5) * 2.0, 2.0);
		p += vec3(g1, g2.x) * thin;
		float ends = max(smoothstep(0.72, 1.0, t), 1.0 - smoothstep(0.0, 0.28, t));
		col = mix(vec3(0.34, 0.5, 1.0), vec3(1.0, 0.76, 0.5), ends) * (0.85 + 1.1 * ends);
		size = 0.7;
		alpha = 0.24 + 0.55 * ends;
	} else if (a.w < 0.82) {
		// the nodes: galaxy clusters sitting at the joints of the web
		vec3 node = web_node(int(floor(b.y * 7.0)));
		p = node + vec3(g1, g2.x) * 0.24;
		col = vec3(1.0, 0.87, 0.68) * 1.45;
		size = 0.85;
		alpha = 0.5;
	} else {
		// the voids: nearly empty, only distant field galaxies
		vec3 dir = normalize(vec3(g1, g2.x) + 1e-4);
		p = dir * (2.7 + seed_mix(b, a) * 1.7);
		col = vec3(0.5, 0.6, 0.95) * 0.8;
		size = 0.6;
		alpha = 0.1;
	}
	// the whole web turns slowly around its own axis
	s.pos = gm_rot_y(gm_rot_x(p, 0.26), uTime * 0.045);
	s.color = col;
	s.size = size;
	s.alpha = alpha;
	return s;
}

// ── 11 · COMET (nucleus, green coma, curved dust tail, straight ion tail) ─────
Shape comet_shape(vec4 a, vec4 b) {
	Shape s = Shape(vec3(0.0), vec3(0.0), 1.0, 1.0);
	vec2 g1 = gauss2(b.xy);
	vec2 g2 = gauss2(vec2(b.z, a.z));
	float pick = seed_mix(a, b);
	// the nucleus sits left of centre, so the tail has the rest of the frame to run into
	vec3 head = vec3(-1.05, 0.15, 0.0);
	if (a.w < 0.05) {
		// the nucleus: a small, hard, brilliant point
		vec3 n = normalize(vec3(g1, g2.x) + 1e-4);
		s.pos = head + n * pow(a.x, 3.0) * 0.12;
		s.color = vec3(0.86, 0.95, 1.0) * 3.4;
		s.size = 1.5;
		s.alpha = 1.0;
		return s;
	}
	if (a.w < 0.26) {
		// the coma: the green cloud of vaporised ice around the nucleus
		float r = pow(pick, 1.5) * 0.62;
		s.pos = head + vec3(g1, g2.x) * r;
		float dens = 1.0 - smoothstep(0.0, 0.62, r);
		s.color = vec3(0.36, 1.0, 0.6) * (0.8 + 1.7 * dens);
		s.size = 0.8;
		s.alpha = 0.16 + 0.7 * dens;
		return s;
	}
	if (a.w < 0.72) {
		// the dust tail: broad, warm, and curved by the solar wind
		float t = pow(pick, 0.72);
		float width = 0.04 + 0.46 * t;
		vec3 base = head + vec3(t * 3.6, 0.42 * t * t, 0.3 * sin(t * 2.4));
		s.pos = base + vec3(g1, g2.x) * width;
		float far = 1.0 - smoothstep(0.3, 1.0, t);
		s.color = vec3(1.0, 0.86, 0.62) * (0.75 + 0.9 * far);
		s.size = 0.75 + 0.45 * t;
		s.alpha = 0.06 + 0.4 * far;
		return s;
	}
	// the ion tail: straight, narrow, blue, and far longer than the dust
	float t = pow(pick, 0.9);
	float width = 0.03 + 0.11 * t;
	s.pos = head + vec3(t * 4.4, 0.05 * t, 0.02 * sin(t * 1.5)) + vec3(g1, g2.x) * width;
	float far = 1.0 - smoothstep(0.4, 1.0, t);
	s.color = vec3(0.42, 0.72, 1.0) * (0.9 + 1.3 * far);
	s.size = 0.6 + 0.4 * t;
	s.alpha = 0.04 + 0.3 * far;
	return s;
}

// One flattened spiral of the merger: the galaxy's arm math at a smaller scale, so the pair
// still reads as two galaxies rather than one double-bulged blob.
Shape merger_disk(vec4 a, vec4 b, vec3 center, float phase, float tilt, float scale, vec3 cool, vec3 warm) {
	Shape s = Shape(vec3(0.0), vec3(0.0), 1.0, 1.0);
	vec2 g1 = gauss2(b.xy);
	vec2 g2 = gauss2(vec2(b.z, a.z));
	float r = (0.18 - log(1.0 - a.x * 0.972) * 0.85) * scale;
	float arm = floor(a.y * 2.0);
	float in_arm = step(0.3, fract(a.y * 2.0));
	float theta = arm * PI + 3.0 * log(r / (0.18 * scale) + 1.0) + phase;
	theta += g1.x * mix(1.3, 0.25 + 0.06 * r / scale, in_arm);
	float h = g1.y * 0.06 * exp(-r * 0.45);
	vec3 p = vec3(cos(theta) * r, h, sin(theta) * r);
	p += vec3(g2.x, 0.0, g2.y) * (0.04 + 0.02 * r);
	s.pos = gm_rot_x(gm_rot_y(p, phase * 0.5), tilt) + center;
	float hot = max(1.0 - smoothstep(0.35 * scale, 1.8 * scale, r), step(0.86, hash11(a.z * 431.0 + b.w * 17.0)) * 0.8);
	s.color = mix(cool, warm, hot) * mix(0.7, 1.2, in_arm);
	s.size = 0.95;
	s.alpha = mix(0.4, 1.0, in_arm) * (0.18 + 0.82 * (1.0 - smoothstep(2.4 * scale, 4.4 * scale, r)));
	return s;
}

// ── 12 · GALAXY MERGER (two spirals, a tidal bridge, debris) ───────────────────
Shape merger_shape(vec4 a, vec4 b) {
	Shape s = Shape(vec3(0.0), vec3(0.0), 1.0, 1.0);
	vec3 near_disk = vec3(-1.15, -0.12, 0.25);
	vec3 far_disk = vec3(1.15, 0.28, -0.2);
	if (a.w < 0.44) {
		return merger_disk(a, b, near_disk, uTime * 0.17, 0.56, 0.66, vec3(0.6, 0.78, 1.0), vec3(1.0, 0.9, 0.72));
	}
	if (a.w < 0.86) {
		// the second disc is tilted the same way as the first: an opposite tilt puts its plane
		// through the camera and the galaxy collapses into a bright edge-on line
		return merger_disk(a, b, far_disk, uTime * 0.13 + 2.1, 0.2, 0.58, vec3(0.72, 0.8, 1.0), vec3(1.0, 0.6, 0.32));
	}
	// the tidal bridge: stars torn from one core and strung towards the other
	vec2 g1 = gauss2(b.xy);
	vec2 g2 = gauss2(vec2(b.z, a.z));
	float t = seed_mix(a, b);
	vec3 p = mix(near_disk, far_disk, t);
	p += vec3(g1, g2.x) * (0.05 + 0.28 * sin(t * PI));
	p.y += 0.3 * sin(t * PI);
	s.pos = p;
	s.color = vec3(1.0, 0.82, 0.6) * 1.15;
	s.size = 0.75;
	s.alpha = 0.45;
	return s;
}

// ── 13 · STELLAR STREAM (a tidal ribbon carrying a surviving cluster) ─────────
vec3 stream_point(float t) {
	return vec3(-4.0 + t * 8.0, 1.0 * sin(t * 3.6 - 0.6) - 0.15, 0.9 * cos(t * 2.6 + 0.4));
}

Shape stream_shape(vec4 a, vec4 b) {
	Shape s = Shape(vec3(0.0, 0.0, 0.0), vec3(0.0), 1.0, 1.0);
	vec2 g1 = gauss2(b.xy);
	vec2 g2 = gauss2(vec2(b.z, a.z));
	vec3 p;
	vec3 col;
	float size;
	float alpha;
	if (a.w < 0.14) {
		// the progenitor: a surviving cluster still riding the stream
		vec3 knot = stream_point(0.34);
		float r = 0.3 * pow(seed_mix(a, b), 1.6);
		p = knot + vec3(g1.x, g1.y, g2.x) * r;
		float core = 1.0 - smoothstep(0.0, 0.3, r);
		col = vec3(1.0, 0.92, 0.78) * (1.1 + 1.2 * core);
		size = 0.8;
		alpha = 0.35 + 0.55 * core;
	} else if (a.w < 0.9) {
		// the ribbon: thin through the middle, fraying open at both tidal ends
		float t = seed_mix(a, b);
		float fray = 0.05 + 0.26 * pow(abs(t - 0.5) * 2.0, 1.8);
		p = stream_point(t) + vec3(g1, g2.x) * fray;
		// clumps: the stream is a chain of debris, not a smooth pipe
		float clump = 0.55 + 0.45 * sin(t * 23.0 + 1.1) * sin(t * 7.0 + 0.4);
		col = mix(vec3(1.0, 0.7, 0.4), vec3(0.5, 0.72, 1.0), t) * (0.7 + 0.9 * clump);
		size = 0.7;
		alpha = 0.16 + 0.6 * clump;
	} else {
		// the dispersed halo: the stars the stream already lost
		float t = seed_mix(b, a);
		p = stream_point(t) + vec3(g1, g2.x) * (0.3 + 0.5 * seed_mix(a.wzyx, b));
		col = vec3(0.55, 0.7, 1.0) * 0.8;
		size = 0.6;
		alpha = 0.1;
	}
	// a slow turn, plus a fixed dutch angle so the ribbon cuts the frame diagonally
	s.pos = gm_rot_y(gm_rot_z(p, 0.3), uTime * 0.03);
	s.color = col;
	s.size = size;
	s.alpha = alpha;
	return s;
}

Shape get_shape(int id, vec4 a, vec4 b) {
	if (id == 0) {
		return galaxy_shape(a, b);
	}
	if (id == 1) {
		return hole_shape(a, b, 1.0);
	}
	if (id == 2) {
		return dna_shape(a, b);
	}
	if (id == 3) {
		return nebula_shape(a, b);
	}
	if (id == 4) {
		return singularity_shape(a, b);
	}
	if (id == 5) {
		return pulsar_shape(a, b);
	}
	if (id == 6) {
		return planet_shape(a, b);
	}
	if (id == 7) {
		return wormhole_shape(a, b);
	}
	if (id == 8) {
		return supernova_shape(a, b);
	}
	if (id == 9) {
		return cluster_shape(a, b);
	}
	if (id == 10) {
		return web_shape(a, b);
	}
	if (id == 11) {
		return comet_shape(a, b);
	}
	if (id == 12) {
		return merger_shape(a, b);
	}
	return stream_shape(a, b);
}

// Per-particle staggered morph progress: transitions ripple through the swarm.
float morph_progress(vec4 a, vec4 b) {
	float d = b.w * 0.32 + a.x * 0.28;
	return smoothstep(d, d + 0.4, uMorph);
}

// Blended shape between the two forms currently on screen.
Shape mixed_shape(vec4 a, vec4 b) {
	float mt = morph_progress(a, b);
	if (mt <= 0.0) {
		return get_shape(uFormA, a, b);
	}
	if (mt >= 1.0) {
		return get_shape(uFormB, a, b);
	}
	Shape sa = get_shape(uFormA, a, b);
	Shape sb = get_shape(uFormB, a, b);
	Shape s = Shape(mix(sa.pos, sb.pos, mt), mix(sa.color, sb.color, mt), mix(sa.size, sb.size, mt), mix(sa.alpha, sb.alpha, mt));
	return s;
}
