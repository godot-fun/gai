// Enter the returning tide of the kilonova. The radial coordinate is
// comoving with the same ejecta as the volumetric outflow and tracers.
// Resolve its thin, incandescent fronts separately from the broad gas.
vec4 ejecta_crossing(vec3 eye, vec3 ray, float strength) {
	vec3 camera = eye / (stellar_radii.x * ejecta_extent());
	float along = -dot(camera, ray);
	vec3 tangent = camera + along * ray;
	float d2 = dot(tangent, tangent);
	vec3 offset = vec3(seed_offset(), 0.074 * seed);
	float age = binary_orbit.x;
	float drift = log(1.0 + age);
	vec3 light = vec3(0.0);
	float clear = 1.0;
	for (int i = 0; i < 13; i++) {
		float index = float(i);
		float r = 1.55 * exp(-0.162 * index);
		float chord = r * r - d2;
		if (chord < 0.0 || clear < 0.015) {
			break;
		}
		float near_depth = (along - sqrt(chord)) / r;
		if (near_depth < 0.005 || near_depth > 1.47) {
			continue;
		}
		vec3 p = camera / r + ray * near_depth;
		p.xz = spin(p.xz, -binary_orbit.z + 1.94 * r - 0.34 * drift);
		vec3 q = p * (5.39 + 0.75 * sin(index)) + offset + index * 7.13;
		q.y *= 1.54;
		q.xy += vec2(0.43, 0.19) * sin(p.z * 5.83 + p.x * 2.72 + 0.32 * age);
		float a = cloud_sample(q) - 0.5;
		float b = cloud_sample(q.zxy * 2.37 + 1.71 * a) - 0.5;
		float c = cloud_sample(q.yzx * 5.69 + 1.37 * a + 1.63 * b) - 0.5;
		float d = cloud_sample(q * 13.41 + 2.17 * c + 1.37 * b) - 0.5;
		float e = cloud_sample(q.zxy * 31.83 + 1.36 * c + 2.13 * d) - 0.5;
		float g = cloud_sample(q.yzx * 89.36 + 1.67 * d + 2.12 * e) - 0.5;
		float f = a + 0.61 * b + 0.31 * c + 0.17 * d + 0.072 * e + 0.037 * g;
		float ridge = f - 0.21 + 0.12 * sin(4.91 * p.x + 2.64 * p.y + index);
		float curl = bell((ridge + 0.043 * e) * 23.2) + 0.36 * bell((ridge - 0.089 - 0.073 * d) * 38.64);
		float thread = bell((b + c * 0.43 + d * 0.22 + e * 0.096 - 0.149) * 26.17);
		float hot = smoothstep(0.01, 0.39, ridge + 0.43 * c + 0.21 * d + 0.12 * e);
		float ash = smoothstep(-0.27, 0.19, ridge - 0.48 * c - 0.19 * e);
		float density = 0.11 + 0.92 * smoothstep(-0.16, 0.38, f + 0.37 * d);
		float polar = smoothstep(0.24, 0.64, abs(p.y) + 0.31 * a + 0.25 * b);
		vec3 embers = mix(vec3(0.61, 0.019, 0.032), vec3(1.73, 0.61, 0.057), density);
		embers = mix(embers, vec3(0.084, 0.49, 1.44), polar);
		vec3 rim = mix(vec3(1.83, 0.91, 0.32), vec3(0.34, 1.31, 1.72), polar);
		float thin = 0.55 * curl * density + thread * (0.14 * density + 0.81 * hot);
		vec3 emission = embers * (0.041 * ash + hot * hot * 0.77) + rim * thin * (0.38 + 0.93 * hot);
		float depth = pulse_window(near_depth, vec4(0.029, 0.19, 0.57, 1.47)) * smoothstep(0.0, 0.27, chord / (r * r));
		float amount = strength * depth;
		light += emission * clear * amount;
		clear *= exp(-amount * (0.74 * ash + 0.38 * hot + 0.47 * curl));
	}
	return vec4(light, clear);
}

// On departure the disk is reduced to an unresolved amber point.
// The clock of the expanding shells slows during the close flyby.
// The same two coasting tidal tails now show through the older remnant.
vec4 cooling_tide(vec3 eye, vec3 ray, float strength) {
	float age = 19.0 + 0.34 * (horizon_path.x - 48.0);
	vec3 camera = eye / (stellar_radii.x * expanding_radius(age));
	vec3 offset = vec3(seed_offset(), 0.074 * seed);
	vec4 fans = equatorial_fans(camera, ray, offset, age);
	vec3 bubbles = polar_bubbles(camera, ray, offset, age - 5.1);
	float angle = length(cross(normalize(eye), ray));
	float glint = smoothstep(50.1, 53.3, horizon_path.x) * (0.52 * bell(angle * 176.0) + 0.27 * exp(-angle * 24.6));
	vec3 point = vec3(1.23, 0.57, 0.14) * glint;
	vec3 light = 0.89 * fans.rgb + fans.a * (0.79 * bubbles + point);
	return vec4(light * strength, mix(1.0, fans.a, strength));
}
