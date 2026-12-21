#include "Magnetosphere.gdshaderinc"

// Evaluate the luminous belts and fissures in the co-rotating frame.
vec3 surface_light(vec3 n, float motion, float mu) {
	float time = pulsar_path.x;
	float alignment = n.y * magnetic_axis.y + length(magnetic_axis.xz) * n.z;
	float pole = sqrt(max(0.0, 1.0 - alignment * alignment));
	vec3 anchor = vec3(4.17, 13.1, 57.0 * fract(star_seed * 0.1373));
	// Twist around the magnetic axis. A ridge keeps its longitude as
	// the star turns, while smaller ripples propagate toward the poles.
	vec3 flux = vec3(n.x, length(magnetic_axis.xz) * n.y - magnetic_axis.y * n.z, alignment);
	flux.xy = spin(flux.xy, 1.04 * alignment + 0.074 * sin(6.9 * pole - 1.06 * time));
	vec3 p = flux * vec3(3.4, 3.4, 5.9) + anchor;
	float a = convection(p);
	float b = convection(p.zxy * 2.26 + 1.67 * a);
	float c = convection(p.yzx * 5.68 + 1.09 * b + 1.26 * a);
	float d = convection(p * 16.8 + c * 2.7 - 1.91 * b);
	float islands = 0.54 * a + 0.33 * b + 0.13 * c;
	float faults = gaussian((islands - 0.512 + (d - 0.5) * 0.044) * 74.0);
	float crust = gaussian((b + 0.31 * c - 0.664) * 49.0) + 0.56 * gaussian((c - 0.52) * 68.0);
	float fissure = (faults + crust * 0.46) * smoothstep(0.39, 0.76, c + (a - 0.5) * 0.45);
	float hot = smoothstep(0.37, 0.68, islands + 0.12 * (d - 0.5));
	float face = sqrt(mu) * (0.83 + 0.55 * motion);
	vec3 stone = mix(vec3(0.012, 0.018, 0.126), vec3(0.18, 0.65, 1.02), hot);
	vec3 light = stone * (0.14 + 0.92 * face) * (0.26 + 1.25 * d);
	float seam = alignment * 2.94 + 0.89 * a + 0.28 * b + 0.071 * c + 0.031 * d;
	float belt = abs(fract(seam) - 0.5);
	float thread = gaussian(belt * 48.0) + 0.42 * gaussian((belt - 0.084) * 63.0);
	float eddy = gaussian(belt * 9.0) * (0.27 + 1.61 * fissure);
	float heat = smoothstep(0.26, 0.78, b + (c - 0.5) * 0.67);
	vec3 tint = mix(vec3(0.39, 0.078, 0.89), vec3(0.17, 0.86, 1.14), hot);
	light += tint * (0.46 * eddy + 0.64 * thread) * (0.09 + 1.7 * heat * heat);
	light += mix(vec3(0.03, 0.29, 1.0), vec3(0.73, 1.0, 1.0), hot) * fissure * (0.27 + 1.01 * d);
	float margin = 0.275 + 0.12 * (b - 0.5) + 0.055 * (c - 0.5);
	float oval = gaussian((pole - margin - 0.014 * sin(12.0 * a + 1.37 * time)) * 39.0);
	float curtain = gaussian((pole - margin - 0.072) * 9.0) * (0.15 + 1.8 * crust);
	float ring = gaussian((pole - margin - 0.113 - 0.042 * a) * 82.0);
	light += vec3(0.16, 0.61, 1.08) * ring * (0.27 + 1.66 * heat);
	vec3 cap = vec3(0.14, 0.69, 1.0) * (oval + 0.42 * curtain + 1.12 * gaussian(pole / 0.42));
	cap += vec3(1.0, 1.28, 1.54) * (2.58 * gaussian(pole / 0.172) + 0.44 * oval * d);
	light += cap;
	return light;
}

// The angular remapping lets a little of the far hemisphere show at
// the limb. Sample the rapidly turning texture over a short exposure,
// leaving the silhouette and the lens itself perfectly sharp.
vec3 neutron_crust(vec3 normal, vec3 ray, float mu, float footprint) {
	float visible = clamp((mu - 0.235) / 0.765, -1.0, 1.0);
	vec3 tangent = normal + ray * mu;
	vec3 n = tangent * sqrt(max(0.0, 1.0 - visible * visible) / max(0.00001, dot(tangent, tangent))) - ray * visible;
	float motion = dot(cross(vec3(0.0, 1.0, 0.0), n), ray);
	n.xz = spin(n.xz, -pulsar_path.z);
	vec3 light = surface_light(n, motion, mu);
	float exposure = smoothstep(0.55, 1.89, angular_exposure * length(n.xz) / footprint);
	if (exposure > 0.0) {
		vec3 sample_normal = n;
		sample_normal.xz = spin(n.xz, angular_exposure * 0.35);
		vec3 sides = surface_light(sample_normal, motion, mu);
		sample_normal.xz = spin(n.xz, -angular_exposure * 0.35);
		sides += surface_light(sample_normal, motion, mu);
		light = mix(light, sides * 0.5, exposure * 0.46);
	}
	light += vec3(0.045, 0.34, 0.96) * pow(1.0 - mu, 2.8);
	light += vec3(0.85, 1.19, 1.41) * pow(1.0 - mu, 10.0);
	return light;
}

// Integrate a widening cone only where the ray approaches its axis.
// Clip the interval against the polar cap and the first visible surface,
// so the far pole cannot shine through the body. The line integral also
// covers the brief shot from *inside* the beam, looking back at its root.
vec3 polar_beam(vec3 eye, vec3 ray, vec3 axis, float limit, float footprint) {
	float z = dot(eye, axis);
	float dz = dot(ray, axis);
	float lo = 0.0;
	float hi = limit;
	if (dz > 0.00001) {
		lo = max(0.0, (0.92 - z) / dz);
	} else if (dz < -0.00001) {
		hi = min(hi, (0.92 - z) / dz);
	} else if (z < 0.92) {
		return vec3(0.0);
	}
	if (hi <= lo) {
		return vec3(0.0);
	}
	vec3 q = eye - z * axis;
	vec3 v = ray - dz * axis;
	float speed2 = dot(v, v);
	float centre = clamp(-dot(q, v) / max(speed2, 0.00001), lo, hi);
	float height = max(0.0, z + centre * dz - 1.0);
	float opening = 0.079 + height * 0.067 + 0.66 * footprint;
	float miss = length(q + centre * v) / opening;
	if (miss > 6.2) {
		return vec3(0.0);
	}
	float speed = sqrt(speed2);
	float extent = max(4.5, length(eye)) * 1.41;
	// As the magnetospheres meet, confine the visible jet to the
	// vicinity of each star. The orbital wind takes over farther out.
	extent = mix(extent, 4.1, smoothstep(-24.0, -17.0, binary_orbit.x));
	float receding = 1.0 - 0.89 * smoothstep(0.16, 0.99, dz);
	float view_gain = 0.26 + 0.74 * smoothstep(0.02, 0.92, speed);
	float span = 3.55 * opening / max(0.062, speed);
	lo = max(lo, centre - span);
	hi = min(hi, centre + span);
	vec3 across = normalize(cross(axis, vec3(0.0, 1.0, 0.0)));
	vec3 up = cross(axis, across);
	float time = pulsar_path.x;
	float ds = (hi - lo) / 16.0;
	vec3 color = vec3(0.0);
	for (int i = 0; i < 16; i++) {
		float t = lo + (float(i) + 0.5) * ds;
		float h = max(0.0, z + t * dz - 1.0);
		float w = 0.079 + 0.067 * h;
		float width = w + 0.66 * footprint;
		vec3 p = (q + t * v) / width;
		float r = length(p);
		float travel = log(1.0 + h);
		vec2 uv = vec2(dot(p, across), dot(p, up));
		uv = spin(uv, -jet_longitude(travel));
		float a = plasma(vec3(uv * 1.39, travel * 5.6 - time * 6.5));
		float b = plasma(vec3(uv * 3.84, travel * 13.0 - time * 12.1) + a * 1.31);
		float c = plasma(vec3(uv * 8.4, travel * 22.0 - time * 19.8) + b * 2.29);
		float jet = gaussian(r / 0.39);
		float wind = gaussian(r / 1.04);
		float strand = gaussian((r - 0.86 - 0.34 * (a - 0.5)) / 0.124);
		float spiral = gaussian((length(uv - vec2(1.19, 0.0)) - 0.14 * b) / 0.21);
		// A pair of cooler streamers carry the outline beyond the hot
		// column. The twisting ridges are resolved by the same ray march.
		float helix = dot(uv, vec2(0.8, 0.6));
		float sheath = gaussian((r - 1.46 - 0.26 * (a - 0.5)) * 7.8);
		sheath *= smoothstep(0.11, 1.42, abs(helix)) * (0.16 + 0.94 * b);
		float knots = gaussian((b + c * 0.33 - 0.73) * 9.1);
		float waves = 0.55 + 0.45 * cos(21.7 * travel - time * 14.2 + a * 2.4);
		float glow = (0.17 + 1.41 * a * b + 0.56 * knots) * (0.76 + 0.39 * waves);
		float energy = pow(1.0 + h * 0.43, -0.34) * ds * w / (width * width);
		energy *= gaussian(h / extent);
		vec3 hot = vec3(1.46, 1.92, 2.18) * jet * (1.08 + 0.95 * waves);
		vec3 blue = vec3(0.006, 0.16, 0.89) * wind * glow;
		vec3 threads = vec3(0.077, 0.53, 1.28) * (1.02 * strand + 1.34 * spiral) * glow;
		threads += vec3(0.081, 0.28, 1.37) * sheath * (0.37 + glow);
		color += (hot + blue + threads) * energy;
	}
	color *= receding * view_gain;
	color += vec3(0.001, 0.031, 0.21) * gaussian(miss / 2.6) * min(1.0, (hi - lo) / opening) * gaussian(height / extent);
	// When the cone envelops the eye, let the scattered blue sheath
	// spread to the edges but reserve white for the narrow axial core.
	float inside = gaussian(length(q) / (0.16 + 0.079 * max(z, 0.0))) * step(0.0, z);
	color *= mix(vec3(1.0), vec3(0.054, 0.22, 0.49), inside * smoothstep(0.11, 0.52, speed));
	return color * (1.0 - smoothstep(4.0, 6.2, miss));
}

// Scattering and lens response depend on the angle between the real
// magnetic pole and the observer. A strip of light leads the narrow core.
vec3 beacon_sweep(vec3 eye, vec2 p) {
	vec3 direction = normalize(eye);
	vec3 pole = magnetic_axis * sign(dot(magnetic_axis, direction));
	vec3 transverse = camera_space(pole - direction * dot(direction, pole));
	float separation = length(transverse);
	float crossing = gaussian(separation / 0.099);
	float penumbra = gaussian(separation / 0.236);
	float rise = 1.0 - smoothstep(5.7, 19.0, length(eye));
	float radius = length(p);
	vec2 delta = p - 1.92 * transverse.xy * vec2(1.0, -1.0);
	float sheet = gaussian(length(delta) * 2.6);
	float streak = exp(-154.0 * abs(p.y) - 1.6 * abs(p.x));
	vec3 blue = vec3(0.009, 0.17, 0.77) * penumbra * (0.08 + 0.64 * sheet);
	vec3 light = vec3(0.44, 0.79, 1.0) * crossing * (0.076 + 1.33 * streak + 0.81 * exp(-4.1 * radius));
	light += vec3(0.24, 0.46, 1.0) * penumbra * gaussian((radius - 0.392) * 57.0) * 0.089;
	return (light + blue) * rise;
}

// The limb and the magnetic caps are drawn in the display pass. Their
// sub-pixel light hands off continuously to a resolved luminous sphere.
vec4 pulsar_light(vec3 ray, vec2 screen, float focal) {
	vec3 eye = eye_position() / stellar_radii.x;
	float distance_to_star = length(eye);
	float center = -dot(eye, ray);
	float impact = length(cross(eye, ray));
	float mu = sqrt(max(0.0, 1.0 - impact * impact));
	float footprint = max(0.001, distance_to_star / (focal * render_size.y));
	float disc = 1.0 - smoothstep(1.0 - footprint * 0.72, 1.0 + footprint * 0.72, impact);
	float limit = impact < 1.0 ? center - mu : center + 128.0;
	vec2 delta = screen - camera_path.yz * vec2(1.0, -1.0);
	vec3 light = vec3(0.0);
	if (disc > 0.0) {
		vec3 normal = normalize(eye + ray * (center - mu));
		light += neutron_crust(normal, ray, mu, footprint) * disc;
	}
	float altitude = max(0.0, impact - 1.0);
	float edge = gaussian(altitude / (0.013 + footprint));
	vec3 corona = vec3(0.37, 0.89, 1.22) * edge;
	corona += vec3(0.044, 0.34, 1.0) * exp(-altitude * 8.2);
	corona += vec3(0.021, 0.082, 0.36) * exp(-altitude * 1.66);
	light += corona * (1.0 - disc);
	float unresolved = smoothstep(0.049, 0.78, footprint);
	light += stellar_point(delta * 0.49) * unresolved * 1.16;
	float active = 1.0 - smoothstep(135.0, 590.0, distance_to_star);
	if (active > 0.0) {
		light += magnetic_loops(eye, ray, impact, limit, footprint) * active;
		light += polar_beam(eye, ray, magnetic_axis, limit, footprint) * active;
		light += polar_beam(eye, ray, -magnetic_axis, limit, footprint) * active;
		light += beacon_sweep(eye, delta) * active;
	}
	return vec4(1.0 - exp(-light * 1.34), disc);
}
