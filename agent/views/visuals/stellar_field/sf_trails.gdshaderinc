// Long-exposure filaments. One row of short quads follows a continuous curve in
// the same world as the stars. Never join particles across a stroke or a morph.
uniform float segments = 192.0;
uniform float trail_gain = 0.0;
uniform bool transfer = false;
// One sample inside each stroke's interval in sf_gai_stroke.
const float SF_STROKE[7] = float[7](0.17, 0.37, 0.41, 0.56, 0.70, 0.80, 0.92);

vec3 sf_orbit_path(float row, float u, out vec2 light) {
	float group = floor(row * 0.5);
	float odd = mod(row, 2.0);
	float phase = sf_hash11(row + 1.8);
	vec3 p = vec3(0.0);
	light = vec2(0.0);
	if (form_weights[1] > 0.5) {
		float r = 0.12 + 1.28 * u;
		float a = sf_arm_angle(r) + PI * odd + 0.77 * (phase - 0.56);
		a += 0.115 * sin(21.0 * r + 4.7 * odd + seed) + 0.038 * sin(r * 37.0 + row);
		p = vec3(cos(a) * r, 0.018 * sin(row * 5.6 + u * 10.0), sin(a) * r);
		float arc = sf_gauss((u - 0.63 * phase - 0.18) * 5.0);
		light = vec2(0.048 * arc, mix(0.94, 0.08 + phase * 0.36, smoothstep(0.18, 0.5, r)));
	} else if (form_weights[2] > 0.5) {
		p = sf_form_nebula(vec3(u, row / 40.0, 0.17), light);
		light.x *= 0.17;
	} else if (form_weights[3] > 0.5) {
		// Six continuous rails and the 33 rungs. Row 39 stays dark.
		if (row < 6.0) {
			p = sf_form_helix(vec3(u, (odd + 0.1 + group * 0.4) * 0.5, 0.60), light);
			light.x *= group == 1.0 ? 0.87 : 0.28;
		} else if (row < 39.0) {
			float x = (row - 5.5) / 33.0;
			p = sf_form_helix(vec3(x, 0.499, 0.24), light) * vec3(1.0 - 2.0 * u, 1.0, 1.0 - 2.0 * u);
			light = vec2(0.19, 0.08 + u * 0.81);
		}
	} else if (form_weights[5] > 0.5) {
		float strand = mod(row, 7.0);
		p = sf_form_knot(vec3(u, (strand + 0.5) / 7.0, fract(row * 0.618)), light);
		light.x *= row < 7.0 ? 0.36 : 0.065;
	} else if (form_weights[6] > 0.5) {
		float side = mod(row, 4.0);
		float edge = mod(floor(row / 4.0), 3.0);
		float shell = row < 12.0 ? 0.1 : 0.5;
		float rail = mod(floor(row / 12.0), 3.0);
		p = sf_form_lattice(vec3(u, (side + shell) / 4.0, (edge + (rail + 0.5) / 3.0) / 3.0), light);
		light.x *= row < 24.0 ? 0.74 : (row < 36.0 ? 0.25 : 0.0);
	} else if (form_weights[7] > 0.5) {
		float band = mod(row, 3.0);
		float lane = row < 3.0 ? 0.94 : (row < 6.0 ? 0.02 : phase);
		p = sf_form_ring(vec3(lane, u, (band + 0.47) / 3.0), light);
		light.x *= row < 6.0 ? 0.23 : 0.145;
	} else if (form_weights[8] > 0.5 || form_weights[9] > 0.5) {
		bool badge = form_weights[9] > 0.5;
		if (row < 21.0) {
			float choice = SF_STROKE[int(row) % 7];
			vec2 point = sf_gai_stroke(vec3(u, choice, 0.0));
			float sweep = point.x * 3.0 - point.y * 2.0 - time * 0.84;
			float glint = pow(0.5 + 0.5 * cos(sweep), 9.0);
			vec2 edge = vec2(0.012, -0.008) * (floor(row / 7.0) - 1.0);
			p = vec3(point + edge, sin(sweep) * 0.025) * (badge ? 0.58 : 1.0);
			light = vec2((0.26 + glint * 0.5) * (row < 7.0 ? 0.47 : 1.0), 0.05 + 0.42 * choice + 0.48 * glint);
		} else if (badge && row < 25.0) {
			float a = TAU * u;
			float radius = odd > 0.0 ? 0.70 : 0.82;
			p = vec3(cos(a), sin(a), 0.0) * (radius - 0.028 * step(23.0, row));
			light = vec2(0.19 + 0.17 * sin(4.0 * a - time * 0.58), mix(0.92, 0.13, odd));
		}
		return sf_rot_y(p, 0.075 * sin(time * 0.53 + seed));
	}
	p.y += sin(time * 0.65) * 0.008;
	return sf_rot_y(p, spin);
}

// Plasma threads form partial eccentric orbits. Light runs along them more
// quickly at smaller radii, with a different phase and span for each filament.
vec3 sf_disk_path(float row, float u, out vec2 light) {
	float ring = sf_hash11(row + 14.21);
	float phase = sf_hash11(row + 4.06);
	float radius = 0.271 + 0.73 * ring * ring + 0.076 * (u - 0.5);
	float azimuth = phase * TAU + spin + time * (0.33 + 0.22 / radius);
	azimuth += (u - 0.5) * (1.29 + 2.56 * phase);
	float wave = 0.5 + 0.5 * cos(azimuth * 2.0 + row);
	float falloff = sin(PI * u);
	float heat = 0.97 - 0.91 * smoothstep(0.27, 0.91, radius);
	float emissivity = (0.057 + 0.25 * wave) * (1.0 - smoothstep(0.51, 0.97, radius));
	light = vec2(emissivity * falloff * falloff, heat);
	return vec3(cos(azimuth) * radius, (wave - 0.5) * 0.046, sin(azimuth) * radius);
}

// During a direct handover, follow a sample of the same staggered particle
// trajectories. Each lit segment is a short history behind its leading star.
vec3 sf_transfer_path(float row, float u, out vec2 light) {
	vec3 s = vec3((row + 0.5) / 40.0, sf_hash11(row + 6.21), sf_hash11(row + 39.35));
	float progress = form_weights[target_form];
	float lane = floor(s.z * 6.0);
	float delay = sf_weave_delay(s.x, lane, sf_hash11(row + 9.8));
	float head = smoothstep(delay, delay + 0.45, progress);
	float phase = clamp(head + (u - 0.89) * 0.56, 0.0, 1.0);
	vec2 shares = vec2(phase, (1.0 - phase) / max(0.0001, 1.0 - progress));
	vec3 p = sf_shape(s, shares, light);
	float glow = sin(PI * head);
	light.x = glow * (0.62 + 0.81 * s.y) * smoothstep(0.0, 0.89, u) * (1.0 - smoothstep(0.89, 1.0, u));
	light.y = mix(light.y, 0.96, 0.69 * head);
	return sf_weave(p, phase, lane);
}

vec3 sf_path(float row, float u, out vec2 light) {
	if (transfer) {
		return sf_transfer_path(row, u, light);
	}
	vec3 p = sf_orbit_path(row, u, light);
	float phase = sf_hash11(row + 3.7);
	if (form_weights[4] > 0.5) {
		p = sf_disk_path(row, u, light);
	} else if (collapse > 0.001) {
		vec2 disk_light;
		vec3 disk = sf_disk_path(row, u, disk_light);
		float transit;
		float lag = 0.51 * phase + 0.49 * u;
		p = sf_infall(p, disk, lag, collapse, transit);
		light = mix(light, disk_light, transit);
		light.x += 0.31 * sin(PI * transit) * sin(PI * u);
	}
	if (blast_age < 3.44) {
		float lag = 0.68 * u + 0.29 * phase;
		float returning = smoothstep(1.08 + lag * 0.59, 2.41 + 0.83 * lag, blast_age);
		float head = sf_gauss((returning - 0.80) * 8.0) * (1.0 - smoothstep(0.82, 1.0, returning));
		float sweep = 1.0 - returning;
		p = sf_rot_y(p * (1.0 + 0.92 * sweep), sweep * (2.4 + phase * 1.86));
		p.y += 0.70 * sweep * sin(TAU * u + row);
		light.x *= smoothstep(0.27, 1.0, returning) + 1.82 * head;
		light.y = mix(light.y, 0.93, head * 0.78);
	}
	return p * (1.0 - finale);
}

vec2 sf_project_path(vec3 p, out float depth) {
	vec3 d = p - cam_pos;
	depth = max(dot(d, cam_forward), 0.25);
	vec2 screen = center + vec2(dot(d, cam_right), -dot(d, cam_up)) * (focal / depth);
	float push;
	return sf_vortex(screen, push);
}

// One extra quad per curve follows the exact same 3D path as its light trail.
// Open paths taper at the ends. Each closed circuit wraps its wake at the seam.
vec2 sf_leader(float row, out bool closed) {
	float position = 0.0;
	float strength = 0.0;
	closed = false;
	if (transfer) {
		return vec2(0.89, 0.0);
	}
	if (form_weights[3] > 0.5 && (row == 2.0 || row == 3.0)) {
		position = fract(time * 0.20 + 0.5 * row);
		strength = 1.12;
	} else if (form_weights[5] > 0.5 && row < 7.0 && mod(row, 3.0) == 0.0) {
		closed = true;
		position = fract(time * 0.114 + row / 9.0);
		strength = 1.36;
	} else if (form_weights[6] > 0.5 && row >= 12.0 && row < 24.0 && mod(row, 3.0) == 0.0) {
		float side = mod(row, 4.0);
		float edge = mod(floor(row / 4.0), 3.0);
		position = fract(time * 0.24 + side * 0.38 + edge * 0.31);
		strength = 1.16;
	} else if (form_weights[7] > 0.5 && row < 3.0) {
		closed = true;
		position = fract(0.114 * time / (1.0 + row) + row * 0.42);
		strength = 0.72;
	} else if (form_weights[8] > 0.5 && row < 7.0) {
		float stroke = mod(time * 1.14, 7.0);
		position = fract(stroke);
		strength = row == floor(stroke) ? 1.35 : 0.0;
	} else if (form_weights[9] > 0.5 && (row == 21.0 || row == 22.0)) {
		closed = true;
		position = fract(time * 0.11 + row * 0.50);
		strength = 0.98;
	}
	if (!closed) {
		strength *= smoothstep(0.0, 0.12, position) * (1.0 - smoothstep(0.88, 1.0, position));
	}
	strength *= smoothstep(2.58, 3.33, blast_age) * (1.0 - smoothstep(0.04, 0.51, collapse));
	return vec2(position, strength * (0.84 + 0.46 * pulse.z));
}

vec2 sf_trail_vertex(float id, vec2 uv, out vec3 tint, out float power, out float beacon) {
	float row = floor(id / (segments + 1.0));
	float u = mod(id, segments + 1.0) / segments;
	bool closed;
	vec2 leader = sf_leader(row, closed);
	vec2 light;
	float depth;
	beacon = 0.0;
	if (u >= 1.0) {
		vec2 pos = sf_project_path(sf_path(row, leader.x, light), depth);
		float size = min(resolution.x, resolution.y) * 0.034 * length(cam_pos) / depth;
		tint = sf_star_tint(mix(light.y, pulse.y, pulse.z * 0.5), 0.64);
		power = leader.y * trail_gain * 1.12;
		beacon = 1.0;
		return pos + (uv * 2.0 - 1.0) * size;
	}
	vec2 other;
	float depth_b;
	vec2 a = sf_project_path(sf_path(row, u, light), depth);
	vec2 b = sf_project_path(sf_path(row, u + 1.0 / segments, other), depth_b);
	vec2 step_px = b - a;
	vec2 normal = vec2(-step_px.y, step_px.x) / max(0.0001, length(step_px));
	float focus = length(cam_pos) / depth;
	float width = max(1.45, min(resolution.x, resolution.y) * 0.0027 * focus);
	float travel = 0.5 + 0.5 * cos(TAU * u * 3.0 - time * 1.52 + row);
	float glint = pow(travel, 15.0);
	float delta = leader.x - (u + uv.x / segments);
	delta = closed ? fract(delta + 0.5) - 0.5 : delta;
	float wake = leader.y * exp(-abs(delta) * (delta > 0.0 ? 21.0 : 270.0));
	width *= 1.0 + 0.81 * wake;
	power = mix(light.x, other.x, uv.x) * (0.29 + 1.06 * glint) * (0.58 + 0.59 * energy);
	power = (power + 0.86 * wake) * trail_gain * mix(0.51, 1.12, smoothstep(0.78, 1.19, focus));
	tint = sf_star_tint(mix(light.y, pulse.y, pulse.z * wake * 0.33), min(0.82, 0.21 + glint * 0.46 + wake * 0.31));
	return mix(a, b, uv.x) + (uv.y * 2.0 - 1.0) * width * normal;
}
