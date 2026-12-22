// Signed field in sculpture space. The liquid pass alone evaluates it.
// Its projected hit supplies a shared depth for every other layer.
#include "res://agent/views/visuals/liquid_frequency/LiquidState.gdshaderinc"

uniform float u_current = 0.0;
uniform vec2 u_waves[4];
uniform vec3 u_sources[4];
uniform mat3 u_ribbon_a;
uniform mat3 u_ribbon_b;
uniform mat3 u_ribbon_c;
uniform vec4 u_satellites[5];
uniform vec4 u_drops[6];

float sd_torus(vec3 p, vec2 t) {
	vec2 q = vec2(length(p.xz) - t.x, p.y);
	return length(q) - t.y;
}

float sd_capsule_y(vec3 p, float h, float r) {
	p.y -= clamp(p.y, -h, h);
	return length(p) - r;
}

vec3 lf_warp(vec3 p, float t, float a) {
	p += a * sin(p.yzx * 2.3 + vec3(t * 0.9, t * 1.1, t * 0.7));
	p += a * 0.5 * sin(p.zxy * 4.1 - vec3(t * 1.3, t * 0.8, t * 1.05));
	return p;
}

// ---- MODE 01 · CHROME HEART: interlinked ribbons fused into a core ----------
float sd_heart(vec3 p) {
	float t = u_flow;
	float inflate = 1.0 + u_kick * 0.14 + u_bass * 0.07 + u_breath * 0.025;
	vec3 q = lf_warp(p, t, 0.082 + u_mid * 0.056);

	// pulsing core
	float core = length(q * vec3(1.0, 0.9, 1.0)) - (0.54 + 0.05 * sin(t * 0.7)) * inflate;

	// three interlaced chrome ribbons (flattened tori), each on its own slow gimbal
	vec3 a = u_ribbon_a * q;
	float d1 = sd_torus(a * vec3(1.0, 1.6, 1.0), vec2(0.98 * inflate, 0.165 + 0.06 * sin(a.x * 3.0 + t) + 0.05 * u_bass)) * 0.7;
	vec3 b = u_ribbon_b * q;
	float d2 = sd_torus(b, vec2(0.8 * inflate, 0.124 + 0.045 * cos(b.z * 3.4 - t) + 0.04 * u_mid));
	vec3 c = u_ribbon_c * q;
	float d3 = sd_torus(c, vec2(1.17 * inflate, 0.065 + 0.024 * sin(c.x * 4.0 - t) + 0.03 * u_treble));

	float d = lf_smin(core, d1, 0.2);
	d = lf_smin(d, d2, 0.18);
	d = lf_smin(d, d3, 0.14);

	// satellites drift in, fuse with the ribbons, and tear away again
	for (int i = 0; i < 5; i++) {
		vec4 sphere = u_satellites[i];
		d = lf_smin(d, length(q - sphere.xyz) - sphere.w, 0.3);
	}
	return d;
}

// ---- MODE 02 · MERCURY OCEAN: a floating body of quicksilver -----------------
float sd_mercury(vec3 p) {
	float t = u_flow;
	float r = length(p);
	vec3 q = p;
	float sw = (0.5 + u_mid * 1.4) * exp(-r * 0.5);
	q.xz *= lf_rot2(sw * sin(t * 0.35) * 2.0 + q.y * (0.4 + u_mid * 0.8));
	vec3 n = q / max(r, 1e-4);

	float big = sin(n.x * 2.1 + t * 0.8) * sin(n.y * 2.4 - t * 0.6) * sin(n.z * 1.8 + t * 0.55);
	float swell = sin(n.y * 3.0 + t * 0.9) * 0.5 + 0.5;
	float waves = (0.19 + u_bass * 0.14 + u_kick * 0.11) * big + 0.05 * swell * u_mid;
	// Advected capillary waves stay continuous across the poles.
	float ripple = sin(10.0 * n.y + 3.2 * sin(n.x * 3.0 + t) - t * 2.0 + n.z * 4.0) * (0.014 + u_treble * 0.013);
	// Rounded, translating crests keep the body coherent at high stream rates.
	float sp = sin(n.x * 6.5 + t * 0.75) * sin(n.y * 6.2 - t * 0.53) * sin(n.z * 7.0 + t * 0.65);
	float spikes = pow(max(sp, 0.0), 3.0) * (u_treble * 0.12 + u_kick * 0.1 + 0.012);
	float d = (r - (1.0 + u_kick * 0.08 + u_breath * 0.02) - waves - ripple - spikes) * 0.62;

	for (int i = 0; i < 6; i++) {
		vec4 drop = u_drops[i];
		d = lf_smin(d, length(p - drop.xyz) - drop.w, 0.3);
	}
	return d;
}

// ---- MODE 04 · SINGULARITY: spinning energy core with polar jets -------------
float sd_singular(vec3 p) {
	float t = u_flow;
	float R = 0.57 * (1.0 + u_kick * 0.25 + u_bass * 0.08) * (1.0 - 0.7 * u_collapse);
	vec3 q = p;
	q.xz *= lf_rot2(t * 1.4 + q.y * 2.5);
	q += 0.032 * sin(q.yzx * 6.0 + t * 1.6) * (0.6 + u_treble);
	float d = length(q) - R;
	float jl = (0.15 + u_energy * 0.8) * (1.0 - u_collapse);
	d = lf_smin(d, sd_capsule_y(p, R + jl, 0.016 + 0.02 * u_kick), 0.18);
	return d;
}

float map_shape(vec3 p) {
	float acc = 0.0;
	if (u_mode_w.x > 0.002) {
		acc += u_mode_w.x * sd_heart(p);
	}
	if (u_mode_w.y > 0.002) {
		acc += u_mode_w.y * sd_mercury(p);
	}
	if (u_mode_w.z > 0.002) {
		acc += u_mode_w.z * (length(p) + 0.05);
	}
	if (u_mode_w.w > 0.002) {
		acc += u_mode_w.w * sd_singular(p);
	}
	return acc;
}

// World-space distance to the liquid.
float liquid_map(vec3 pw) {
	vec3 p = (u_rot * pw) / u_scale;
	float r = length(p);
	// beat shockwaves travelling outward across the surface
	float wave = 0.0;
	for (int i = 0; i < 4; i++) {
		vec2 w = u_waves[i];
		float front = 0.3 + w.x * 2.8;
		if (w.y > 0.001 && w.x < 1.2) {
			wave += w.y * lf_gauss(r - front, 0.222) * exp(-w.x * 2.4);
		}
	}
	vec3 mp = p - u_mouse_obj;
	p.xz *= lf_rot2(p.y * u_twist * 2.4);
	float d = map_shape(p);
	d -= wave * 0.085;
	d -= u_mouse_str * 0.15 * exp(-dot(mp, mp) * 5.0);
	return d * u_scale * 0.8;
}
