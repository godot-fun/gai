// Trace a ray in the ellipsoid's unit sphere. The gradient transformed
// back to world space gives both the actual limb and the surface normal.
vec3 unstretch(vec3 p, vec3 along, vec2 axes) {
	return p / axes.y + along * dot(p, along) * (1.0 / axes.x - 1.0 / axes.y);
}

// Return coverage, first intersection, altitude and view cosine.
vec4 tidal_surface(vec3 eye, vec3 ray, vec3 along, vec2 axes, float footprint, out vec3 normal) {
	vec3 origin = unstretch(eye, along, axes);
	vec3 local_ray = unstretch(ray, along, axes);
	float rate = length(local_ray);
	vec3 direction = local_ray / rate;
	float depth = -dot(origin, direction);
	float impact = length(cross(origin, direction));
	float mu = sqrt(max(0.0, 1.0 - impact * impact));
	float t = (depth - mu) / rate;
	normal = normalize(unstretch(origin + direction * (depth - mu), along, axes));
	float disc = 1.0 - smoothstep(1.0 - 0.72 * footprint, 1.0 + 0.72 * footprint, impact);
	if (t <= 0.0) {
		return vec4(0.0, 10000.0, 1000.0, 0.0);
	}
	return vec4(disc, t, max(0.0, impact - 1.0), clamp(-dot(normal, ray), 0.0, 1.0));
}

vec3 binary_corona(float altitude, float footprint, float heat) {
	vec3 rim = vec3(0.37, 0.89, 1.22) * gaussian(altitude / (0.013 + footprint));
	rim += vec3(0.044, 0.34, 1.0) * exp(-altitude * 8.2);
	rim += vec3(0.021, 0.082, 0.36) * exp(-altitude * 1.66);
	return rim + vec3(0.17, 0.44, 0.85) * heat * exp(-3.4 * altitude);
}

vec3 companion_color(vec3 emission) {
	return vec3(1.43 * emission.b, 0.57 * emission.g + 0.29 * emission.r, 0.41 * emission.r + 0.24 * emission.b);
}

// A second, oblique rotator. Offset the two crust maps as well as the
// magnetic poles so the bodies remain distinguishable at conjunction.
vec3 companion_crust(vec3 n, vec3 ray, float mu) {
	float motion = dot(cross(n, vec3(0.0, 1.0, 0.0)), ray);
	n.xz = spin(n.xz, -companion_spin());
	n.yz = spin(n.yz, 1.0);
	n.xy = spin(n.xy, 2.05);
	n.yz = spin(n.yz, -0.53);
	vec3 light = surface_light(n, motion, mu);
	light += vec3(0.12, 0.47, 1.14) * pow(1.0 - mu, 2.8);
	light += vec3(1.16, 1.34, 1.58) * pow(1.0 - mu, 10.0);
	return companion_color(light);
}

vec4 binary_light(vec3 ray, vec2 screen, float focal) {
	vec3 camera = eye_position() / stellar_radii.x;
	vec3 axis = orbital_axis(binary_orbit.z);
	vec3 eye_a = camera - primary_position();
	vec3 eye_b = eye_a + axis * binary_orbit.y;
	float footprint_a = max(0.001, length(eye_a) / (focal * render_size.y));
	float footprint_b = max(0.001, length(eye_b) / (focal * render_size.y));
	vec3 normal_a;
	vec3 normal_b;
	vec4 a = tidal_surface(eye_a, ray, axis, star_axes(1.0, 0.20), footprint_a, normal_a);
	vec4 b = tidal_surface(eye_b, ray, axis, star_axes(0.91, 0.17), footprint_b, normal_b);
	float t = binary_orbit.x;
	float heat = smoothstep(-8.0, 0.0, t);
	float reveal = pair_visibility();
	float limit = length(camera) + 128.0;
	if (a.x > 0.5) {
		limit = min(limit, a.y);
	}
	if (b.x > 0.5) {
		limit = min(limit, b.y);
	}
	vec3 blue = binary_corona(a.z, footprint_a, heat) * (1.0 - a.x);
	vec3 red = companion_color(binary_corona(b.z, footprint_b, heat)) * (1.0 - b.x);
	if (a.x > 0.0) {
		float facing = max(0.0, -dot(normal_a, axis));
		vec3 glow = vec3(0.34, 0.72, 1.11) * (0.21 + 2.91 * pow(facing, 6.0)) * heat;
		blue += (neutron_crust(normal_a, ray, a.w, footprint_a) + glow) * a.x;
	}
	if (b.x > 0.0) {
		float facing = max(0.0, dot(normal_b, axis));
		vec3 glow = vec3(1.22, 0.62, 0.36) * (0.21 + 2.56 * pow(facing, 6.0)) * heat;
		red += (companion_crust(normal_b, ray, b.w) + glow) * b.x;
	}
	vec3 light = blue * (1.0 - b.x * step(b.y, a.y));
	light += red * reveal * (1.0 - a.x * step(a.y, b.y));
	// Magnetic winds are sheared into the common spiral as the orbit tightens.
	float capture = smoothstep(-23.0, -13.5, t);
	if (t < -4.0) {
		light += magnetic_loops(eye_a, ray, length(cross(eye_a, ray)), limit, footprint_a) * (1.0 - capture);
		vec3 jets = polar_beam(eye_a, ray, magnetic_axis, limit, footprint_a);
		jets += polar_beam(eye_a, ray, -magnetic_axis, limit, footprint_a);
		light += jets * (1.0 - 0.93 * capture) * (1.0 - smoothstep(-12.0, -4.0, t));
		vec2 delta = screen - camera_path.yz * vec2(1.0, -1.0);
		light += beacon_sweep(eye_a, delta) * (1.0 - reveal);
		vec3 other = orbital_axis(companion_spin()) * cos(1.0);
		other.y = sin(1.0);
		vec3 twin = polar_beam(eye_b, ray, other, limit, footprint_b);
		twin += polar_beam(eye_b, ray, -other, limit, footprint_b);
		light += companion_color(twin) * 0.27 * reveal * (1.0 - 0.87 * capture) * (1.0 - smoothstep(-12.0, -4.0, t));
	}
	float fade = 1.0 - smoothstep(0.0, 0.35, t);
	return vec4((1.0 - exp(-1.34 * light)) * fade, max(a.x, b.x * reveal) * fade);
}
