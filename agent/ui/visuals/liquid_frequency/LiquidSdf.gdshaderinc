// The liquid chrome signed distance field, shared by the raymarched sculpture and by every other
// surface that has to know where the sculpture is. Ported 1:1 from the reference's `liquid.ts` and
// `shards.ts` (`uObjRot` lives here as `u_rot`, the object-to-world basis).
//
// The SDFs of CHROME HEART, MERCURY OCEAN and the SINGULARITY core are blended by mode weights, so
// switching modes is a continuous liquid morph. Smooth-min unions give real metaball behaviour:
// satellites and droplets genuinely split off and re-merge. SHATTERED REALITY is not here — that
// mode is the shard cloud itself, so its liquid term is a hollow sphere.
//
// Everything downstream (shards, dust, orbit rings) uses [method liquid_occludes] instead of a
// depth write: the Compatibility renderer cannot write a custom depth from a fragment shader, so a
// cheap camera-to-fragment sphere trace answers "is the liquid in front of me?" per fragment.

uniform float u_time = 0.0;
uniform float u_flow = 0.0;
uniform float u_seed = 0.0;
uniform float u_bass = 0.0;
uniform float u_mid = 0.0;
uniform float u_treble = 0.0;
uniform float u_energy = 0.0;
uniform float u_kick = 0.0;
uniform float u_breath = 0.0;
uniform vec2 u_waves[4];
uniform vec4 u_mode_w = vec4(1.0, 0.0, 0.0, 0.0);
uniform float u_twist = 0.0;
uniform float u_charge = 0.0;
uniform float u_scale = 1.0;
uniform float u_collapse = 0.0;
uniform float u_heat = 0.0;
uniform mat3 u_rot;
uniform vec3 u_mouse_obj = vec3(9.0, 9.0, 9.0);
uniform float u_mouse_str = 0.0;
// Radius of the ball the occlusion gate tests against; the body never reaches past it.
uniform float u_occlude_gate = 1.75;
// Set per frame by the effect: CAMERA_POSITION_WORLD is fragment-only, and this helper is compiled
// for both stages because it lives outside fragment().
uniform vec3 u_cam_pos = vec3(0.0, 0.0, 8.5);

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
	float sd = u_seed * 1.618;
	float inflate = 1.0 + u_kick * 0.14 + u_bass * 0.07 + u_breath * 0.025;
	vec3 q = lf_warp(p, t, 0.045 + u_mid * 0.075);

	// pulsing core
	float core = length(q * vec3(1.0, 0.9, 1.0)) - (0.44 + 0.05 * sin(t * 0.7)) * inflate;

	// three interlaced chrome ribbons (flattened tori), each on its own slow gimbal
	vec3 a = q;
	a.yz *= lf_rot2(0.9 + 0.35 * sin(t * 0.37) + sd);
	a.xy *= lf_rot2(t * 0.21 + sd * 0.7);
	float d1 = sd_torus(a * vec3(1.0, 1.6, 1.0), vec2(0.98 * inflate, 0.1 + 0.05 * u_bass)) * 0.7;
	vec3 b = q;
	b.xy *= lf_rot2(-0.85 + 0.3 * sin(t * 0.29 + 1.0) - sd * 0.5);
	b.yz *= lf_rot2(t * 0.17 + 2.0 + sd);
	float d2 = sd_torus(b, vec2(0.8 * inflate, 0.085 + 0.04 * u_mid));
	vec3 c = q;
	c.xz *= lf_rot2(t * 0.13 + sd * 1.3);
	c.yz *= lf_rot2(1.57 + 0.45 * sin(t * 0.23));
	float d3 = sd_torus(c, vec2(1.17 * inflate, 0.055 + 0.03 * u_treble));

	float d = lf_smin(core, d1, 0.2);
	d = lf_smin(d, d2, 0.18);
	d = lf_smin(d, d3, 0.14);

	// satellites drift in, fuse with the ribbons, and tear away again
	for (int i = 0; i < 5; i++) {
		float fi = float(i);
		vec3 sp = vec3(sin(t * 0.52 + fi * 1.7 + sd), cos(t * 0.43 + fi * 2.3), sin(t * 0.37 + fi * 0.9 + sd * 0.5));
		sp *= 1.0 + 0.36 * sin(t * 0.61 + fi * 1.3) + u_kick * 0.16;
		float sr = 0.13 + 0.05 * sin(fi * 3.1) + 0.04 * u_bass;
		d = lf_smin(d, length(q - sp) - sr, 0.3);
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
	float waves = (0.06 + u_bass * 0.17 + u_kick * 0.15) * big + 0.05 * swell * u_mid;
	float ang = atan(n.z, n.x);
	float lat = acos(clamp(n.y, -1.0, 1.0));
	float ripple = sin(lat * 16.0 - t * 7.0 + ang * 2.0) * (0.005 + u_treble * 0.02);
	float sp = sin(n.x * 9.0 + t * 0.4) * sin(n.y * 9.0 - t * 0.3) * sin(n.z * 9.0 + t * 0.35);
	float spikes = pow(max(sp, 0.0), 5.0) * (u_treble * 0.26 + u_kick * 0.2 + 0.01);
	float d = (r - 1.0 * (1.0 + u_kick * 0.08 + u_breath * 0.02) - waves - ripple - spikes) * 0.62;

	for (int i = 0; i < 6; i++) {
		float fi = float(i);
		float ph = t * 0.33 + fi * 1.37 + u_seed;
		float o = pow(max(sin(ph), 0.0), 3.0);
		vec3 dir = normalize(vec3(sin(fi * 2.4 + 0.3), cos(fi * 1.7) * 0.8 + 0.2, sin(fi * 3.1 + 1.0)));
		vec3 cp = dir * (1.0 + o * (0.5 + u_bass * 0.6));
		float rr = 0.1 + 0.05 * fract(fi * 0.618) + 0.03 * o;
		d = lf_smin(d, length(p - cp) - rr, 0.3);
	}
	return d;
}

// ---- MODE 04 · SINGULARITY: spinning energy core with polar jets -------------
float sd_singular(vec3 p) {
	float t = u_flow;
	float R = 0.46 * (1.0 + u_kick * 0.25 + u_bass * 0.08) * (1.0 - 0.7 * u_collapse);
	vec3 q = p;
	q.xz *= lf_rot2(t * 1.4 + q.y * 2.5);
	q += 0.05 * sin(q.yzx * 8.0 + t * 3.0) * (0.6 + u_treble);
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

// World-space distance to the liquid. Mirrors the reference's `map()` exactly.
float liquid_map(vec3 pw) {
	vec3 p = (u_rot * pw) / u_scale;
	float r = length(p);
	// beat shockwaves travelling outward across the surface
	float wave = 0.0;
	for (int i = 0; i < 4; i++) {
		vec2 w = u_waves[i];
		float front = 0.3 + w.x * 2.8;
		wave += w.y * exp(-pow((r - front) * 4.5, 2.0)) * exp(-w.x * 2.4);
	}
	p.xz *= lf_rot2(p.y * u_twist * 2.4);
	float d = map_shape(p);
	d -= wave * 0.085;
	float vib = u_treble * 0.004 + u_charge * 0.012;
	d -= vib * sin(p.x * 31.0 + u_time * 41.0) * sin(p.y * 29.0 - u_time * 37.0) * sin(p.z * 33.0 + u_time * 35.0);
	vec3 mp = p - u_mouse_obj;
	d -= u_mouse_str * 0.15 * exp(-dot(mp, mp) * 5.0);
	return d * u_scale * 0.8;
}

// True when the liquid body covers [param world_pos] as seen from the camera. The gate rejects the
// overwhelming majority of fragments with one subtraction, so only pixels whose view ray crosses
// the sculpture pay for the sphere trace.
bool liquid_occludes(vec3 world_pos) {
	vec3 ro = u_cam_pos;
	vec3 seg = world_pos - ro;
	float seg_len = length(seg);
	if (seg_len < 1e-4) {
		return false;
	}
	vec3 rd = seg / seg_len;
	float t = clamp(dot(-ro, rd), 0.0, seg_len);
	if (length(ro + rd * t) > u_occlude_gate) {
		return false;
	}
	float march = max(t - u_occlude_gate, 0.0);
	float limit = min(t + u_occlude_gate, seg_len);
	for (int i = 0; i < 20; i++) {
		float d = liquid_map(ro + rd * march);
		if (d < 0.015) {
			return march < seg_len - 0.05;
		}
		march += max(d, 0.02);
		if (march > limit) {
			return false;
		}
	}
	return false;
}
