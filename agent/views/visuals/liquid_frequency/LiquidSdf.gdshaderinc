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
uniform float u_ribbon_pressure = 0.0;
// The centre and rest radius of each exposed drop. Neck data stores the
// axial stretch, height, signed waist radius (in drop radii) and lift.
uniform vec4 u_drops[6];
uniform vec4 u_necks[6];
uniform vec4 u_ripples[6];
uniform float u_wave_strengths[6];
uniform vec4 u_satellite;
uniform int u_drop_count = 0;
uniform vec4 u_mercury_motion;
uniform vec2 u_mercury_shape;
uniform mat3 u_mercury_strain;
uniform vec3 u_mercury_up;
uniform vec3 u_mercury_offset;
uniform float u_mercury_grip = 0.0;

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

// C2 transition: both slope and curvature match at the edge of the join.
// A discontinuity in curvature shows up as a seam in the chrome highlights.
float liquid_join(float a, float b, float width) {
	float h = max(1.0 - abs(a - b) / width, 0.0);
	return min(a, b) - h * h * h * width / 6.0;
}

// ---- MODE 01 · CHROME HEART: interlinked ribbons fused into a core ----------
float sd_heart(vec3 p) {
	float t = u_flow;
	float inflate = 1.0 + u_ribbon_pressure * 0.14 + u_bass * 0.07 + u_breath * 0.025;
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
		d = liquid_join(d, length(q - sphere.xyz) - sphere.w, 0.45);
	}
	return d;
}

// ---- MODE 02 · MERCURY OCEAN: a floating body of quicksilver -----------------
// Match LiquidMercury.radial_profile. Parameterising by unit direction makes
// the contact radius independent of the ray's distance from the surface.
float mercury_radius(vec3 n) {
	vec4 m = u_mercury_motion;
	float t = u_mercury_shape.x;
	vec2 q = n.xz * lf_rot2(m.x + n.y * m.y);
	float big = sin(q.x * 2.1 + t * 0.8) * sin(n.y * 2.4 - t * 0.6) * sin(q.y * 1.8 + t * 0.55);
	float ripple = sin(10.0 * n.y + 3.2 * sin(q.x * 3.0 + t) - t * 2.0 + q.y * 4.0);
	return u_mercury_shape.y * (1.0 + m.z * big + m.w * ripple + dot(n, u_mercury_strain * n));
}

float sd_mercury(vec3 p) {
	p -= u_mercury_offset;
	float radius = length(p);
	vec3 n = p / max(radius, 1e-4);
	float d = radius - mercury_radius(n);
	// Displace the bath before adding the beads. A passing cursor must
	// never inflate a detached bead. The shallow trough feeds the crest.
	if (u_mouse_str > 0.001) {
		vec3 offset = p + u_mercury_offset - u_mouse_obj;
		float spread = exp(-dot(offset, offset) * 1.6);
		d -= 0.137 * u_mouse_str * (1.0 - u_mercury_grip) * spread * (1.5 * spread * spread - 0.5);
	}
	for (int i = 0; i < 6; i++) {
		if (i >= u_drop_count) {
			break;
		}
		vec4 drop = u_drops[i];
		vec4 neck = u_necks[i];
		vec3 axis = normalize(drop.xyz);
		float r = drop.w;
		float chord2 = max(0.0, 2.0 - 2.0 * dot(n, axis));
		// A mass of liquid rises with the bead. Inward momentum produces
		// the opposite sign on impact. A broad trough surrounds the crest.
		float bell = exp(-chord2 / (6.9 * r * r));
		d -= neck.w * (1.34 * bell * bell - 0.34 * bell);
		vec4 pulse = u_ripples[i];
		float age = abs(pulse.w);
		if (age < 1.60) {
			// A displaced rim travels across the bath. Its trailing trough
			// changes the silhouette as well as the reflected strip lights.
			float distance2 = max(0.0, 2.0 - 2.0 * dot(n, pulse.xyz));
			float contact = step(0.0, pulse.w);
			float crest = age * (0.99 + 0.13 * contact) + 0.82 * r;
			float s = (sqrt(distance2 + 0.001) - crest) / (0.132 + age * 0.15);
			float packet = (1.0 - 1.75 * s * s) * exp(-s * s);
			float gain = r * (0.075 + 0.125 * contact) * smoothstep(0.0, 0.115, age) * exp(-age * 2.55);
			d -= packet * gain * u_wave_strengths[i] * (1.0 - smoothstep(0.85, 1.60, age));
		}
		if (neck.y < -1.95 * r) {
			continue;
		}
		vec3 v = p - drop.xyz;
		float z = dot(v, axis);
		vec3 across = v - z * axis;
		float inv_stretch = 1.0 / neck.x;
		float radial2 = dot(across, across);
		float bead = sqrt(radial2 * neck.x + z * z * inv_stretch * inv_stretch) - r;
		bead *= min(inv_stretch, sqrt(neck.x));
		// A returning drop needs to touch before the contact patch spreads.
		float joined = 1.0 - smoothstep(0.32, 1.52, neck.y / r);
		float spread = pulse.w >= 0.0 ? sqrt(smoothstep(0.0, 0.24, age)) : 0.0;
		float width = r * (0.47 + 1.70 * max(joined, spread)) * (0.3 + 0.7 * smoothstep(-1.95, -0.72, neck.y / r));
		d = liquid_join(d, bead, width);

		if (neck.z > -1.0 && neck.y > 0.0) {
			// The waist sits between the lifted meniscus and the near pole
			// of the bead. Both shoulders meet buried end caps tangentially.
			float low = -neck.y - 0.58 * r;
			float high = -0.12 * r;
			float waist_z = -0.58 * neck.y - 0.15 * r;
			float at = clamp(z, low, high);
			float u = (at - low) / (high - low);
			float side = step(waist_z, at);
			float reach = mix(waist_z - low, high - waist_z, side);
			float shoulder = smoothstep(0.0, reach, abs(at - waist_z));
			float end_width = mix(1.05, 0.70, side);
			float waist = neck.z + (end_width - max(0.0, neck.z)) * shoulder;
			waist -= 2.0 * (1.0 - smoothstep(0.02, 0.96, neck.y / r));
			float cap = z - at;
			vec3 bend = u_mercury_up - dot(axis, u_mercury_up) * axis;
			vec3 offset = across + bend * (1.20 * r * u * u * (1.0 - u) * (1.0 - u));
			float bridge = sqrt(dot(offset, offset) + cap * cap) - r * waist;
			d = liquid_join(d, bridge * 0.82, r * 0.92);
		}
	}
	if (u_satellite.w > 0.001) {
		float bead = length(p - u_satellite.xyz) - u_satellite.w;
		d = liquid_join(d, bead, 1.36 * u_satellite.w);
	}
	return d * 0.68;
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
	// Mercury responds to a kick through its volume-preserving strain.
	d -= (1.0 - u_mode_w.y) * (0.085 * wave + u_mouse_str * 0.15 * exp(-dot(mp, mp) * 5.0));
	return d * u_scale * 0.8;
}
