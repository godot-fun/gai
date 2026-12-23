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
// Surface root and contact spread. The matching wave packet carries
// the crest distance, reciprocal width, amplitude and remaining strength.
uniform vec4 u_ripples[6];
uniform vec4 u_wavefronts[6];
// Inverse width squared and the fraction drawn from the surrounding bath.
uniform vec2 u_pressure_profiles[6];
uniform vec4 u_satellite;
uniform int u_drop_count = 0;
uniform vec4 u_mercury_motion;
uniform vec3 u_mercury_swell;
uniform vec2 u_mercury_shape;
uniform float u_mercury_squeeze;
uniform mat3 u_body_shear;
uniform mat3 u_body_strain;
uniform vec3 u_body_drift;
uniform vec2 u_body_poles;
uniform vec4 u_body_l3;
uniform vec2 u_body_l3_high;
uniform vec4 u_body_l4;
uniform vec4 u_body_l4_high;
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
// The same real harmonics as LiquidMercuryBody.Field.project. Each band
// is summed on the CPU, so the cost is independent of the number of pulls.
float mercury_overtones(vec3 n) {
	vec3 a = n * n;
	float z = n.z;
	vec2 q = vec2(a.x - a.y, 2.0 * n.x * n.y);
	vec2 t = n.xy * vec2(a.x - 3.0 * a.y, 3.0 * a.x - a.y);
	vec2 w = vec2(q.x * q.x - q.y * q.y, 2.0 * q.x * q.y);
	vec2 polar = vec2(0.5 * z * (5.0 * a.z - 3.0), 0.125 * ((35.0 * a.z - 30.0) * a.z + 3.0));
	vec4 l3 = vec4(0.612372436 * (5.0 * a.z - 1.0) * n.xy, 1.936491673 * z * q);
	vec4 l4 = vec4(0.790569415 * z * (7.0 * a.z - 3.0) * n.xy, 0.559016994 * (7.0 * a.z - 1.0) * q);
	vec4 l4_high = vec4(2.091650066 * z * t, 0.739509973 * w);
	return dot(polar, u_body_poles) + dot(l3, u_body_l3)
		+ dot(0.790569415 * t, u_body_l3_high) + dot(l4, u_body_l4) + dot(l4_high, u_body_l4_high);
}

// Match LiquidMercury.radial_profile. Parameterising by unit direction makes
// the contact radius independent of the ray's distance from the surface.
vec3 mercury_backtrace(vec3 n, vec3 swell) {
	return n - 1.55 * (swell + u_body_drift) - cross(u_body_shear * n, n);
}

float mercury_radius(vec3 n, vec3 inlet) {
	vec4 m = u_mercury_motion;
	float t = u_mercury_shape.x;
	// Backtrace the surface pattern as the bath flows into the neck.
	vec3 swell = u_body_strain * n;
	vec3 axis = mercury_backtrace(n, swell) - inlet;
	axis *= inversesqrt(max(dot(axis, axis), 1e-8));
	vec2 q = axis.xz * lf_rot2(m.x + axis.y * m.y);
	vec3 wave = sin(vec3(q.x, axis.y, q.y) * vec3(2.1, 2.4, 1.8) + u_mercury_swell);
	float big = wave.x * wave.y * wave.z;
	// The short fold rides the shoulder. A shallower return passes under
	// it obliquely, opening out the reflection as the shoulder subsides.
	float crest = sin(q.x * 2.7 + t + 0.4 * wave.z);
	float fold = sin(8.6 * axis.y + 2.38 * crest - t - u_mercury_swell.z + u_mercury_swell.y + q.y * 3.8);
	float under = sin(6.1 * q.y - 5.2 * axis.y + 2.5 * wave.x + u_mercury_swell.x + u_mercury_swell.z);
	float ripple = (0.83 + 0.16 * wave.z) * fold + (0.46 - 0.12 * crest) * under;
	float vertical = dot(n, u_mercury_up);
	float strain = dot(n, swell) + mercury_overtones(n) - u_mercury_squeeze * (1.5 * vertical * vertical - 0.5);
	return u_mercury_shape.y * (1.0 + m.z * big + m.w * ripple + strain);
}

// Add every shoulder and travelling crest to a single surface first.
// A later wave must never deform a bead that has already separated.
float mercury_surface(vec3 n, out vec3 inlet, out mat3 compression) {
	float lift = 0.0;
	inlet = vec3(0.0);
	compression = mat3(0.0);
	for (int i = 0; i < 6; i++) {
		if (i >= u_drop_count) {
			break;
		}
		vec2 profile = u_pressure_profiles[i];
		vec3 pole = u_ripples[i].xyz;
		float c = min(dot(n, pole), 1.0);
		float chord2 = 2.0 - 2.0 * c;
		float bell = exp(-chord2 * profile.x);
		float pressure = u_necks[i].w * bell;
		// The rise is the negative surface divergence of the same
		// converging current that transports the reflections.
		float rise = c - (1.0 - c * c) * profile.x;
		lift += pressure * mix(1.34 * bell - 0.34, rise, profile.y);
		if (profile.y > 0.0) {
			vec3 tangent = pole - n * c;
			float speed = 1.85 * profile.y * pressure;
			inlet += speed * tangent;
			// Transposed derivative of the backtrace, needed at the hit.
			vec3 d = speed * (n - 2.0 * profile.x * tangent);
			compression += mat3(speed * c) + mat3(pole * d.x, pole * d.y, pole * d.z);
		}
		vec4 front = u_wavefronts[i];
		if (front.z > 0.0) {
			// The raised lip and flanking troughs have zero integrated
			// displacement across the width of a complete wave packet.
			float s = (sqrt(chord2 + 0.001) - front.x) * front.y;
			lift += (1.0 - 2.0 * s * s) * exp(-s * s) * front.z * front.w;
		}
	}
	return mercury_radius(n, inlet) + lift;
}

float mercury_surface(vec3 n) {
	vec3 inlet;
	mat3 compression;
	return mercury_surface(n, inlet, compression);
}

float sd_mercury(vec3 p) {
	p -= u_mercury_offset;
	float radius = length(p);
	vec3 n = p / max(radius, 1e-4);
	float d = radius - mercury_surface(n);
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
		float r = drop.w;
		if (neck.y < -1.95 * r) {
			continue;
		}
		vec3 axis = normalize(drop.xyz);
		vec3 v = p - drop.xyz;
		float z = dot(v, axis);
		vec3 across = v - z * axis;
		float inv_stretch = 1.0 / neck.x;
		float radial2 = dot(across, across);
		float bead = sqrt(radial2 * neck.x + z * z * inv_stretch * inv_stretch) - r;
		bead *= min(inv_stretch, sqrt(neck.x));
		// Let the mound lead the buried bead. As the tip surfaces, its
		// shoulder stays broad until the actual throat begins to drain.
		float height = neck.y / r;
		float joined = 1.0 - smoothstep(0.32, 1.52, height);
		joined += (1.0 - joined) * 0.60 * smoothstep(0.12, 0.70, neck.z);
		float exposure = 0.30 + 0.70 * smoothstep(-1.95, -0.72, height);
		float gathering = u_pressure_profiles[i].y;
		exposure *= 1.0 - 0.40 * gathering * gathering;
		// A returning drop needs to touch before the contact patch spreads.
		float width = r * (0.47 + 1.70 * max(joined, u_ripples[i].w)) * exposure;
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
			// Round the two newly exposed ends as the thread retracts.
			// A bare length at a negative waist leaves a cusp on the axis.
			float rounded = 0.40 * r * smoothstep(0.015, 0.54, -neck.z);
			float bridge = sqrt(dot(offset, offset) + cap * cap + rounded * rounded) - r * waist;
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
