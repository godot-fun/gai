// Resolved stellar flyby. All coordinates in this pass are in view space,
// with +Z forward. Reconstruct the visible hemisphere at each pixel.

vec3 spin_surface(vec3 p) {
	float a = uTime * 0.115;
	float c = cos(a);
	float s = sin(a);
	return vec3(c * p.x + s * p.z, p.y, c * p.z - s * p.x);
}

// Broad convection cells, broken bright ridges and smaller granules. Rotate
// the sphere beneath a slowly changing field and filter unresolved octaves.
vec3 photosphere(vec3 normal, float mu, float pixel) {
	vec3 p = spin_surface(normal);
	vec3 drift = vec3(7.3, uTime * 0.086, -2.4);
	float broad = snoise(p * 2.7 + drift);
	float flow = snoise(p * 6.4 + broad * 0.88 - drift);
	vec3 surface = p * 12.0 + 0.23 * flow + 0.39 * broad;
	float cells = fbm(surface + drift, pixel * 10.0);
	float grain = fbm(p * 68.0 + 1.7 * flow - drift * 2.5, pixel * 68.0);
	float floc = fbm(p * 139.0 + 1.4 * cells + drift, pixel * 139.0);
	float lace = 1.0 - smoothstep(0.0, 0.17, abs(cells - 0.48));
	float active = smoothstep(0.16, 0.76, flow + 0.56 * broad);
	float spot = (1.0 - smoothstep(0.13, 0.36, cells)) * active;
	float heat = 0.16 * broad + 0.17 * flow + 0.37 * cells + 0.54 * grain;
	heat += 0.22 * lace * active - 0.29 * spot + 0.16 * mu;
	vec3 dark = mix(vec3(0.39, 0.022, 0.003), vec3(0.04, 0.17, 0.51), giant_heat);
	vec3 hot = mix(vec3(1.05, 0.43, 0.025), vec3(0.19, 0.67, 1.03), giant_heat);
	vec3 white = mix(vec3(1.26, 0.96, 0.5), vec3(0.84, 1.1, 1.29), giant_heat);
	vec3 fire = mix(dark, hot, smoothstep(0.05, 0.57, heat));
	fire = mix(fire, white, smoothstep(0.52, 1.02, heat));
	return fire * (0.46 + 0.47 * mu) * (1.0 - 0.55 * spot) * (0.73 + 0.54 * floc);
}

// A tilted bundle of magnetic arches rooted at the limb. Intersect the ray
// with the arch plane, then bend and split the field into finer strands.
float prominence(vec3 ray, vec3 origin, float azimuth, float size, float seed, float pixel) {
	vec3 front = -normalize(origin);
	vec3 right = normalize(cross(front, vec3(0.0, 1.0, 0.0)));
	vec3 down = cross(right, front);
	vec3 pole = right * cos(azimuth) + down * sin(azimuth);
	float sin_angle = 1.0 / length(origin);
	vec3 radial = pole * sqrt(1.0 - sin_angle * sin_angle) + front * sin_angle;
	vec3 across = cross(front, pole);
	vec3 axis = normalize(cross(across, radial) + 0.31 * across);
	float angle = dot(axis, ray);
	if (abs(angle) < 0.12) {
		return 0.0;
	}
	vec3 root = origin + radial * (1.0 - size * 0.23);
	float t = dot(axis, root) / angle;
	vec3 delta = (t * ray - root) / size;
	if (dot(delta, delta) > 3.3 || t < 0.0) {
		return 0.0;
	}
	vec2 uv = vec2(dot(delta, across), dot(delta, radial));
	uv.x += uv.y * (0.25 + 0.11 * sin(seed + uTime * 0.52));
	uv.y *= 0.88;
	float phase = atan(uv.y, uv.x + 0.00001);
	float pulse = uTime * 0.34 + seed;
	vec3 field = vec3(uv * 2.7, pulse);
	float broad = snoise(field);
	float fine = snoise(3.5 * field + broad * 0.52);
	float arc = length(uv) - 0.8 + broad * 0.061 + fine * 0.023;
	float flux = 0.62 + 0.23 * sin(phase * 7.0 + pulse * 3.0 + 1.3 * fine) + 0.24 * fine;
	float width = 0.022 + pixel / size;
	float filaments = gaussian(arc / width) + 0.62 * gaussian((arc - 0.072 + 0.03 * fine) / width);
	filaments += 0.31 * gaussian((arc + 0.091 + 0.05 * broad) / width);
	float veil = gaussian(arc * 5.2) * (0.29 + 0.12 * fine);
	return (filaments * 0.022 / width + veil) * flux * smoothstep(0.03, 0.2, uv.y);
}

// Diffraction happens in the lens. Map the apparent limb back to a circle
// in the image plane so the struts remain straight at large view angles.
vec2 lens_offset(vec2 plane, vec3 origin) {
	float tangent_distance = sqrt(max(0.0, dot(origin, origin) - 1.0));
	return plane * (0.5 * (tangent_distance + origin.z)) - origin.xy;
}

// A smaller white-gold disk. Draw it first so the primary occults
// both its photosphere and the near part of its corona during conjunction.
vec3 companion_light(vec2 plane, vec3 ray, vec3 background) {
	vec3 origin = companion_body.xyz / companion_body.w;
	float along = dot(ray, origin);
	vec3 p = ray * along - origin;
	float r = length(p);
	if (along <= 0.0 || r > 12.0) {
		return background;
	}
	float pixel = along / focal;
	float disk = 1.0 - smoothstep(1.0 - pixel, 1.0 + pixel, r);
	vec3 warm = vec3(1.0, 0.57, 0.21);
	vec3 light = background;
	if (disk > 0.0) {
		float mu = sqrt(max(0.0, 1.0 - r * r));
		vec3 normal = spin_surface(p - ray * mu);
		float cells = fbm(normal * 6.5 + uTime * 0.15, pixel * 6.5);
		vec3 surface = mix(warm, vec3(1.24, 1.04, 0.76), 0.67 * mu + 0.33 * cells);
		light = mix(light, surface * (0.45 + 0.91 * cells), disk);
	}
	float height = max(0.0, r - 1.0);
	vec2 u = lens_offset(plane, origin);
	float streak = exp(-abs(u.y) * 38.0) + exp(-abs(u.x) * 46.0);
	light += warm * (0.41 * exp(-height * 3.9) + 0.17 * exp(-height * 0.79)) * smoothstep(0.74, 1.03, r);
	light += vec3(1.0, 0.9, 0.68) * streak * 0.49 * exp(-height * 0.82) * smoothstep(0.86, 1.0, r);
	return mix(background, light, smoothstep(0.0, 1.0, along) * smoothstep(0.001, 0.045, companion_body.w));
}

vec3 stellar_encounter(vec2 plane, vec3 ray, vec3 background) {
	vec3 origin = giant_body.xyz / giant_body.w;
	float along = dot(ray, origin);
	if (along <= 0.0) {
		return background;
	}
	vec3 tangent = ray * along - origin;
	float r = length(tangent);
	float pixel = max(0.0003, along / focal);
	float height = max(0.0, r - 1.0);
	float limb = 1.0 - smoothstep(1.0 - pixel, 1.0 + pixel, r);
#ifdef GALAXY_INK
	float glare = 1.0 - smoothstep(0.016, 0.086, 1.0 / length(origin));
#else
	float glare = 1.0 - smoothstep(0.04, 0.183, 1.0 / length(origin));
#endif
	vec3 amber = mix(vec3(1.0, 0.27, 0.045), vec3(0.11, 0.5, 1.0), giant_heat);
	vec3 light = mix(vec3(1.0, 0.59, 0.15), vec3(0.34, 0.84, 1.0), giant_heat);
	vec3 fire = vec3(0.0);
	if (limb > 0.0 && glare < 1.0) {
		float mu = sqrt(max(0.0, 1.0 - r * r));
		vec3 normal = normalize(tangent - ray * mu);
		fire = photosphere(normal, mu, pixel / max(0.25, mu));
	}
	// A narrow chromosphere resolves into wind-blown rays, with an extended
	// envelope that still lights the edge of the frame after the disk passes.
	vec3 corona = amber * (0.24 * exp(-height * 2.25) + 0.057 * exp(-height * 0.94));
	if (r < 2.55 && r > 0.91 && glare < 1.0) {
		vec3 radial = tangent / r;
		vec3 drift = vec3(0.0, 0.0, uTime * 0.16);
		float current = snoise(5.5 * radial + drift + height * 2.0);
		float wind = fbm(radial * 18.0 + current * 0.91 - drift, pixel * 18.0);
		float plume = smoothstep(0.23, 0.79, wind + 0.18 * current);
		float tongues = (0.14 + 0.86 * plume) * exp(-height / (0.018 + 0.079 * plume * plume));
		float hair = gaussian((r - 1.0 - 0.006 * current) / (0.005 + pixel));
		corona += amber * (0.49 * tongues + 0.21 * plume * plume * exp(-height * 4.0));
		corona += light * (0.63 * hair + 0.18 * exp(-height * 26.0));
		float turn = 0.21 * sin(uTime * 0.24) + 2.76 * giant_heat;
		float arches = prominence(ray, origin, turn + 2.81, 0.46, 0.7, pixel);
		arches += prominence(ray, origin, turn - 2.02, 0.19, 3.8, pixel);
		arches += prominence(ray, origin, turn + 1.12, 0.27, 7.5, pixel);
		corona += (light + amber * 0.4) * arches * 1.47;
	}
	vec3 star = mix(background, fire, limb);
	star += corona * smoothstep(0.956, 1.005, r);
	if (glare > 0.0) {
		vec3 white = mix(vec3(1.0, 0.91, 0.73), vec3(0.71, 0.94, 1.0), giant_heat);
		vec2 u = lens_offset(plane, origin);
		float spikes = exp(-abs(u.y) * 25.0) + exp(-abs(u.x) * 26.0);
		float glow = 1.82 * gaussian(1.32 * r) + 0.48 * spikes * exp(-0.5 * r);
		vec3 haze = light * (0.79 * gaussian(0.61 * r) + 0.19 * exp(-0.4 * r));
		star = mix(star, background * (1.0 - limb) + white * glow + haze, glare);
	}
	return mix(background, star, smoothstep(0.0, 0.8, along));
}
