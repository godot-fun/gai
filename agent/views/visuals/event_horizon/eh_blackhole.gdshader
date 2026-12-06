// EVENT HORIZON — black hole renderer.
//
// What is physical: every pixel's light ray is integrated backwards through
// Schwarzschild space-time with the exact photon-orbit equation in Binet form
//     x'' = -3/2 * h^2 * x / r^5        (units: Schwarzschild radius r_s = 1)
// with RK4 steps. Shadow size, photon ring, the arcs of the far disk bent over and
// under the hole, and the lensing of the background sky all fall out of that
// integration. Disk light gets relativistic Doppler beaming and gravitational
// redshift.
//
// What is artistic approximation: the disk is thin with an emissive haze slab, its
// turbulence is textured noise advected at Keplerian speed, brightness is tuned.
shader_type canvas_item;
render_mode blend_disabled, unshaded;

#include "res://agent/views/visuals/event_horizon/eh_common.gdshaderinc"

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

uniform vec2 u_res = vec2(1280.0, 720.0);
uniform vec3 u_cam_pos = vec3(0.0, 0.0, 29.0);
uniform vec3 u_fwd = vec3(0.0, 0.0, -1.0);
uniform vec3 u_right = vec3(1.0, 0.0, 0.0);
uniform vec3 u_up = vec3(0.0, 1.0, 0.0);
uniform vec2 u_tan_half = vec2(0.5, 0.3);
uniform vec2 u_shift = vec2(0.0);
uniform float u_aspect = 1.777;
uniform vec2 u_bh_uv = vec2(0.6, 0.5);
uniform float u_time = 0.0;
uniform float u_disk_time = 0.0;
uniform float u_disk_bright = 1.0;
uniform float u_beaming = 0.92;
uniform float u_haze = 1.0;
uniform float u_ring_boost = 1.0;
uniform float u_escape = 32.0;
uniform float u_hole_depth = 29.0;
uniform float u_ripple = 0.0;
uniform float u_ripple_r = 0.0;
uniform float u_waves = 0.0;
uniform vec3 u_hot_pos = vec3(8.0, 0.0, 0.0);
uniform float u_hot = 1.0;
uniform float u_burst = 0.0;
uniform int u_steps = 140;
uniform int u_disk_layers = 3;

const float R_IN = 2.35;
const float R_OUT = 13.5;

// One advected noise layer. Frequencies are chosen so features are only mildly
// elongated along the flow (differential rotation shears them further over time)
// instead of looking like brushed concentric rings.
float disk_layer(float turns, float lr, vec2 off, float fu, float fv) {
	float n = 0.0;
	vec2 uv1 = vec2(turns * 4.0, lr * 1.25) + off;
	n += textureLod(noise_tex, uv1, 0.0).r * 0.5;
	if (u_disk_layers > 1) {
		vec2 uv2 = vec2(turns * 13.0, lr * 3.6) + off * 1.7;
		n += textureLod(noise_tex, uv2, 0.0).g * 0.32;
	}
	if (u_disk_layers > 2) {
		vec2 uv3 = vec2(turns * 37.0, lr * 10.0) + off * 2.3;
		n += textureLod(noise_tex, uv3, 0.0).b * 0.18;
	} else {
		n += 0.09;
	}
	return n;
}

// Compact flares orbiting at their own Keplerian rate (like Sgr A* flares). They
// make the differential rotation of the gas readable.
float hot_spots(float r, float phi) {
	float h = 0.0;
	for (int i = 0; i < 6; i++) {
		float fi = float(i);
		float rr = 2.9 + fi * 1.45 + sin(fi * 12.7) * 0.35;
		if (abs(r - rr) > 1.6) {
			continue;
		}
		float om = 2.6 * pow(rr, -1.5);
		float ph = fi * 2.4 + om * u_disk_time;
		float dphi = mod(phi - ph + EH_PI, EH_TAU) - EH_PI;
		float trail = max(-dphi, 0.0) * 0.55 + max(dphi, 0.0) * 2.2;
		float dr = (r - rr + dphi * 0.18) / (0.22 + 0.05 * rr);
		float da = trail * rr / (0.5 + 0.12 * rr);
		h += exp(-dr * dr - da * da) * (0.55 + 0.45 * sin(fi * 3.3 + u_disk_time * 0.21));
		h += exp(-dr * dr - da * da * 3.0) * 0.5 * pow(max(0.0, sin(fi * 5.1 + u_disk_time * 0.6)), 6.0);
	}
	return h;
}

// Emission + opacity of the disk where a ray crosses the equatorial plane.
vec4 disk_sample(vec3 p, vec3 rd, float travel, float pix_ang) {
	float r = length(p.xz);
	if (r < 1.25 || r > R_OUT) {
		return vec4(0.0);
	}

	float phi = atan(p.z, p.x);
	float lr = log(r);
	float omega = 2.6 * pow(r, -1.5);

	// footprint of one pixel on the disk (anisotropic filtering approximation)
	float foot = travel * pix_ang;
	float fu = foot / (EH_TAU * r);
	float fv = foot / (r * max(abs(rd.y), 0.06));

	// relativistic Doppler factor + gravitational redshift
	float beta = clamp(sqrt(0.5 / max(r - 1.0, 0.35)), 0.0, 0.74);
	vec3 vdir = vec3(-p.z, 0.0, p.x) / r;
	float mu = dot(vdir, -rd);
	float gam = inversesqrt(1.0 - beta * beta);
	float dop = 1.0 / (gam * (1.0 - beta * mu));
	float grav = sqrt(max(1.0 - 1.0 / r, 0.0));
	float shift = mix(1.0, dop * grav, u_beaming);

	// plunging region inside the ISCO: thin, fast, infalling spiral streams
	if (r < R_IN) {
		float sp = phi + 3.2 * lr - omega * u_disk_time * 1.4;
		float streams = textureLod(noise_tex, vec2(sp / EH_TAU * 5.0, lr * 2.0), 0.0).g;
		float pd = smoothstep(1.3, R_IN, r) * smoothstep(0.55, 0.85, streams) * 0.55;
		vec3 pc = mix(vec3(1.0, 0.45, 0.12), vec3(1.0, 0.9, 0.75), smoothstep(0.9, 1.4, shift));
		return vec4(pc * pd * pow(shift, 4.0) * 2.4 * u_disk_bright * grav, pd * 0.35);
	}

	// Two crossfaded flow layers: shear stays bounded however long the page runs.
	float per = 9.0;
	float c1 = u_disk_time / per;
	float c2 = c1 + 0.5;
	float t1 = fract(c1);
	float t2 = fract(c2);
	float w1 = 1.0 - abs(2.0 * t1 - 1.0);
	float w2 = 1.0 - w1;
	vec2 o1 = eh_hash21(floor(c1));
	vec2 o2 = eh_hash21(floor(c2) + 31.0);
	float a1 = (phi - omega * (t1 - 0.5) * per) / EH_TAU;
	float a2 = (phi - omega * (t2 - 0.5) * per) / EH_TAU;
	float n = disk_layer(a1, lr, o1, fu, fv) * w1 + disk_layer(a2, lr, o2, fu, fv) * w2;

	// A second, finer flow layer: braided filaments instead of one smooth sheet.
	float n_fine = disk_layer(a1 * 3.0 + 0.7, lr * 2.6, o1 * 1.7, fu * 3.0, fv * 2.6) * w1
		+ disk_layer(a2 * 3.0 + 0.7, lr * 2.6, o2 * 1.7, fu * 3.0, fv * 2.6) * w2;

	// trailing two-armed spiral density wave, rotating slower than the gas
	float arms = 0.5 + 0.5 * sin(2.0 * (phi - 0.35 * omega * u_disk_time) + 5.2 * lr);
	// radial gaps and rings, warped by angle so they never read as perfect circles
	float ring_warp = textureLod(noise_tex, vec2(phi / EH_TAU * 2.0 + u_disk_time * 0.01, lr * 1.5), 0.0).g - 0.5;
	float rings = textureLod(noise_tex, vec2(0.13 + ring_warp * 0.25, lr * 5.5 + ring_warp), 0.0).a;
	float spots = hot_spots(r, phi);

	// Eruptive streamers: fast-moving filaments that tear the smooth flow apart.
	float flow_ang = phi / EH_TAU * 9.0 - omega * u_disk_time / EH_TAU * 1.7;
	float streamers = textureLod(noise_tex, vec2(flow_ang, lr * 8.0 + ring_warp * 2.0), 0.0).g;
	streamers = pow(max(streamers - 0.32, 0.0) * 1.7, 2.2);
	float braids = textureLod(noise_tex, vec2(flow_ang * 2.3 + 0.37, lr * 16.0), 0.0).b;

	float inner = smoothstep(R_IN, R_IN + 0.55, r);
	// Ragged, breathing outer rim instead of a perfectly round edge.
	float outer_noise = textureLod(noise_tex, vec2(phi / EH_TAU * 5.0 + u_disk_time * 0.03, lr * 2.2), 0.0).r;
	float outer = 1.0 - smoothstep(R_OUT * 0.24, R_OUT * (0.72 + 0.42 * outer_noise), r);
	float turb = smoothstep(0.34, 0.72, n + n_fine * 0.35 + streamers * 0.25);
	float dens = inner * outer * (0.05 + 1.6 * turb) * (0.62 + 0.62 * rings) * (0.62 + 0.7 * arms);
	dens += inner * outer * spots * 1.15;
	dens += inner * outer * streamers * (0.5 + 0.9 * braids);
	// Short-lived flares: the disk throws off bursts of light instead of glowing steadily.
	float burst = u_burst * pow(max(0.0, textureLod(noise_tex, vec2(phi / EH_TAU * 4.0 + u_disk_time * 0.17, lr * 3.5), 0.0).r - 0.34) * 1.8, 2.0);
	dens += inner * outer * burst * 2.6;
	// Tongues of gas reach further out at some angles, breaking the outer silhouette.
	float tongue = pow(max(0.0, textureLod(noise_tex, vec2(phi / EH_TAU * 7.0 - u_disk_time * 0.05, lr * 1.8), 0.0).g - 0.42) * 2.0, 2.0);
	dens += inner * (1.0 - smoothstep(R_OUT * 0.55, R_OUT * 1.15, r)) * tongue * 1.3;

	// Shakura-Sunyaev-like temperature profile, normalised near the inner edge
	float x = r / R_IN;
	float temp = 1.5 * pow(x, -0.75) * pow(max(1.0 - 0.8 / sqrt(x), 0.0), 0.25);
	temp *= 0.8 + 0.34 * turb + 0.5 * spots + 0.3 * streamers + 0.5 * burst;

	// observed temperature shifts with the Doppler factor: approaching side runs
	// blue-white and hot, receding side deep red and dim (I proportional to D^4)
	vec3 col = eh_heat_ramp(temp * 0.82 * shift);
	float boost = pow(shift, 4.0);
	float hot = exp(-dot(p - u_hot_pos, p - u_hot_pos) / 10.0) * u_hot;
	float emis = dens * (0.1 + temp * temp * 1.5) * boost * u_disk_bright * (1.0 + hot * 0.9);

	float alpha = clamp(dens * (0.6 + 0.4 * turb) * 1.05, 0.0, 0.97);
	return vec4(col * emis, alpha);
}

vec3 accel(vec3 x, float h2) {
	float r2 = dot(x, x);
	return -1.5 * h2 * x / (r2 * r2 * sqrt(r2));
}

void fragment() {
	// gravitational-wave ripples distort the incoming rays (screen space)
	vec2 sp = (UV - u_bh_uv) * vec2(u_aspect, 1.0);
	float sr = length(sp);
	vec2 sdir = sp / max(sr, 1e-4);
	float front = u_ripple * exp(-pow((sr - u_ripple_r) / 0.045, 2.0)) * 0.035;
	float waves = u_waves * sin(sr * 46.0 - u_time * 7.0) * 0.0004 * smoothstep(0.05, 0.25, sr) * exp(-sr * 1.6);
	vec2 uv = UV + sdir / vec2(u_aspect, 1.0) * (front + waves);

	vec2 ndc = vec2(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0) - u_shift;
	vec3 rd = normalize(u_fwd + u_right * ndc.x * u_tan_half.x + u_up * ndc.y * u_tan_half.y);
	float pix_ang = 2.0 * u_tan_half.y / u_res.y;

	vec3 x = u_cam_pos;
	vec3 v = rd;
	vec3 hv = cross(x, v);
	float h2 = dot(hv, hv);

	vec3 col = vec3(0.0);
	float alpha = 0.0;
	float fg = 0.0;
	float travel = 0.0;
	float absorbed = 0.0;

	if (dot(x, x) < 1.0) {
		absorbed = 1.0;
	}
	float hca = cos(u_disk_time * 0.05);
	float hsa = sin(u_disk_time * 0.05);
	mat2 haze_rot = mat2(vec2(hca, -hsa), vec2(hsa, hca));

	for (int i = 0; i < 210; i++) {
		if (i >= u_steps) {
			break;
		}
		if (absorbed > 0.5) {
			break;
		}
		float r = length(x);
		if (r < 1.0) {
			absorbed = 1.0;
			break;
		}
		if (r > u_escape && dot(x, v) > 0.0) {
			break;
		}

		float dt = clamp(0.09 * r, 0.03, 1.8);
		dt *= mix(0.55, 1.0, smoothstep(1.4, 3.2, r));

		vec3 k1x = v;
		vec3 k1v = accel(x, h2);
		vec3 k2x = v + 0.5 * dt * k1v;
		vec3 k2v = accel(x + 0.5 * dt * k1x, h2);
		vec3 k3x = v + 0.5 * dt * k2v;
		vec3 k3v = accel(x + 0.5 * dt * k2x, h2);
		vec3 k4x = v + dt * k3v;
		vec3 k4v = accel(x + dt * k3x, h2);
		vec3 nx = x + dt / 6.0 * (k1x + 2.0 * k2x + 2.0 * k3x + k4x);
		vec3 nv = v + dt / 6.0 * (k1v + 2.0 * k2v + 2.0 * k3v + k4v);

		float seg_len = length(nx - x);

		// equatorial plane crossing -> accretion disk
		if (x.y * nx.y <= 0.0) {
			float f = x.y / (x.y - nx.y + 1e-9);
			vec3 hp = mix(x, nx, f);
			vec4 d = disk_sample(hp, normalize(mix(v, nv, f)), travel + f * seg_len, pix_ang);
			col += (1.0 - alpha) * d.rgb;
			if (dot(hp - u_cam_pos, u_fwd) < u_hole_depth) {
				fg += (1.0 - fg) * d.a;
			}
			alpha += (1.0 - alpha) * d.a;
		}

		// emissive haze slab above/below the disk: gives the disk thickness and glow
		float rc = length(nx.xz);
		float hh = 0.07 + 0.055 * rc;
		float slab = exp(-abs(nx.y) / hh) * pow(smoothstep(R_OUT * 0.9, R_IN * 1.1, rc), 2.0) * smoothstep(R_IN * 0.75, R_IN * 1.35, rc);
		if (slab > 0.12) {
			float hn = textureLod(noise_tex, haze_rot * nx.xz * 0.045 + vec2(nx.y * 0.05), 2.0).r;
			float hf = textureLod(noise_tex, haze_rot * nx.xz * 0.17 + vec2(nx.y * 0.2 + u_disk_time * 0.02), 1.0).g;
			// Filaments of vapour with a slow angular flicker: the glow boils instead of
			// forming perfect rings around the hole.
			float flicker = 0.65 + 0.5 * sin(atan(nx.z, nx.x) * 7.0 + u_disk_time * 0.9 + rc * 1.3);
			slab *= (0.2 + 1.7 * hn * hn) * (0.45 + 1.5 * pow(hf, 2.0)) * flicker;
		}
		float side = 1.0 + 0.55 * dot(vec3(-nx.z, 0.0, nx.x) / max(rc, 0.1), -normalize(nv));
		vec3 haze_col = mix(vec3(1.0, 0.55, 0.22), vec3(0.85, 0.22, 0.06), smoothstep(R_IN * 1.5, R_OUT * 0.8, rc));
		col += (1.0 - alpha) * haze_col * slab * seg_len * u_haze * 0.045 * side * side;

		// photon sphere glow (rays skimming r = 1.5 r_s)
		float graze = 1.0 - abs(dot(x / r, normalize(v)));
		float ps = exp(-pow((r - 1.5) / 0.07, 2.0)) * pow(graze, 10.0);
		col += (1.0 - alpha) * vec3(1.0, 0.8, 0.56) * ps * seg_len * u_ring_boost * 0.5;

		travel += seg_len;
		x = nx;
		v = nv;
		if (alpha > 0.985) {
			break;
		}
	}

	// Nothing is painted behind the hole: the page underneath the overlay is the sky. A
	// ray that never escapes is the shadow, and it must stay a solid black disc instead of
	// turning into a hole-shaped window onto the app.

	// alpha carries how much the observatory stands in front of the page here: the near
	// disk plus the shadow silhouette, so the page reads through the light but never
	// through the event horizon.
	COLOR = vec4(col, max(fg, absorbed));
}
