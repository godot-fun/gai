// Map the visible hemisphere to a spinning globe. The projection is continuous
// across the date line, so a storm can move into the night without a seam.
vec3 planet_surface(vec4 cue, vec3 normal, float radius, vec3 sun) {
	float time = cue.y;
	float s = cue.z;
	float elevation = ring_elevation(cue);
	float cosine = sqrt(1.0 - elevation * elevation);
	vec3 pole = vec3(0.0, cosine, -elevation);
	vec3 p = normal;
	p.yz = turn(asin(elevation)) * p.yz;
	p.xz = turn(-time * 0.37) * p.xz;
	vec2 terrain = p.xy * 3.17 + p.z * vec2(1.18, -1.16) + s * 16.51;
	float wind = turbulence(terrain * 1.73 + time * 0.08);
	float jet = turbulence(terrain * 6.17 + (wind - 0.49) * vec2(3.18, 4.47));
	float storm = turbulence(vec2(p.x * 2.1 + p.z * 0.76, p.y * 13.76) + 1.73 * wind + 0.68 * jet);
	float cloud = turbulence(terrain * 14.23 + vec2(wind, storm) * 5.91);
	float flecks = noise(terrain * 58.0 + cloud * 0.87);
	float band = 0.53 * wind + 0.26 * jet + 0.21 * storm;
	float ridge = abs(band - 0.504 - 0.06 * (cloud - 0.5));
	float lava = exp(-ridge * 103.0) * (0.12 + 2.13 * pow(flecks, 3.0));
	float light = dot(sun, normal);
	float sunlight = smoothstep(-0.23, 0.82, light);
	// Intersect the ray to the sun with the equatorial plane for the shadow the rings cast.
	float along = -dot(normal, pole) / min(-0.02, dot(sun, pole));
	float orbit = length(normal + along * sun) * radius / orbit_scale();
	float bands = smoothstep(0.265, 0.311, orbit) * (1.0 - smoothstep(0.545, 0.682, orbit));
	float shadow = smoothstep(0.0, 0.013, along) * bands * (0.44 + 0.14 * sin(219.0 * orbit));
	vec3 sky = mix(vec3(0.068, 0.59, 1.0), vec3(0.327, 0.151, 1.0), s);
	vec3 amber = mix(vec3(1.0, 0.33, 0.052), vec3(1.0, 0.49, 0.19), s);
	vec3 sea = mix(vec3(0.018, 0.107, 0.29), sky, smoothstep(0.36, 0.61, band));
	vec3 ice = mix(sea, vec3(0.89, 0.97, 1.0), smoothstep(0.43, 0.76, storm) * cloud * 1.17);
	vec3 day = ice * (0.28 + 1.13 * storm + 1.61 * cloud * cloud + 0.19 * flecks);
	vec3 night = sea * (0.084 + 0.21 * storm * cloud);
	night += amber * (lava + 0.24 * exp(-ridge * 26.0)) * smoothstep(0.21, 0.64, jet);
	vec3 dawn = vec3(1.0, 0.42, 0.163) * smoothstep(-0.31, 0.17, light) * (1.0 - smoothstep(0.13, 0.62, light));
	vec3 world = mix(night, day, sunlight) + dawn * (0.21 + 0.75 * storm * jet);
	if (echo_kind == ORBIT) {
		vec2 window = normal.xy / (0.463 + 1.013 * normal.z);
		window = turn(-0.367 * sin(0.619 * time + s * 7.11)) * window;
		window.x += 0.129 * sin(0.973 * time + 1.731 * s);
		vec3 mirage = recall(window + 0.027 * (cloud - 0.5) + 0.046 * (wind - 0.5));
		float shroud = 0.391 + 0.55 * smoothstep(0.266, 0.71, storm);
		world = mix(world, world * (0.21 + 0.19 * normal.z) + mirage * (1.83 - shroud), echo_weight * smoothstep(0.12, 0.71, normal.z));
	}
	world *= 1.0 - shadow;
	world += sky * pow(1.0 - normal.z, 3.11) * (1.98 + 2.5 * light);
	return world;
}

// Orbiting satellites share the direction of the primary's light. Keep the
// leading limb sharp even when the moon is several dozen pixels across.
vec3 satellite(vec3 behind, vec2 p, vec3 sun, float radius, float t, float px) {
	float d = length(p) - radius;
	vec3 snow = vec3(0.37, 0.68, 1.0);
	float lit = 0.5 + 0.5 * dot(p / max(length(p), 0.0001), normalize(sun.xy));
	if (d < px) {
		vec2 n = p / radius;
		vec3 rock = vec3(n, sqrt(max(0.0, 1.0 - dot(n, n))));
		float day = max(0.0, dot(rock, sun));
		float field = turbulence(n * 4.73 + rock.z + vec2(t * 0.19, 0.0));
		vec3 moon = mix(vec3(0.87, 0.43, 0.27), snow, field) * (0.057 + 2.86 * day * field);
		behind = mix(behind, moon, 1.0 - smoothstep(-px, px, d));
	}
	vec3 fringe = mix(snow, vec3(1.0, 0.68, 0.31), lit);
	float halo = exp(-abs(d) / max(px, 0.0013)) + 0.13 * exp(-abs(d) * 122.0);
	return behind + fringe * (0.14 + 1.65 * lit * lit) * halo;
}

vec3 planet_light(vec4 cue, vec2 p, float radius, float z, float px, vec3 rings) {
	float r = length(p);
	float d = r - radius;
	vec2 q = turn(-ring_tilt(cue)) * p;
	vec3 sun = ring_sun(cue);
	vec2 rim = normalize(sun.xy);
	float scale = ring_elevation(cue);
	vec2 n = q / max(0.00001, r);
	float phase = max(0.0, dot(rim, n));
	vec3 atmosphere = mix(vec3(0.071, 0.425, 1.0), vec3(1.0, 0.45, 0.11), phase * phase);
	vec3 color = rings;
	if (d < px) {
		vec3 globe = planet_surface(cue, vec3(q / radius, z), radius, sun);
		// Only the nearer half of the illuminated belt passes in front of the disk.
		float foreground = smoothstep(0.0, 0.035, q.y) * smoothstep(0.16, 0.244, length(q / vec2(1.0, scale)) / orbit_scale());
		globe += rings * foreground;
		color = mix(rings, globe, 1.0 - smoothstep(-px, px, d));
	}
	float halo = exp(-abs(d) * 61.0) * smoothstep(-0.008, 0.011, d);
	halo += 1.9 * exp(-abs(d) / max(px, 0.0029));
	color += atmosphere * halo * (0.44 + 1.41 * phase);
	float dawn = 0.17 + 0.89 * exp(-abs(cue.y - 4.91) * 1.13);
	vec2 sunrise = turn(ring_tilt(cue)) * (q - rim * (radius + 0.001));
	color += dawn * (flare(sunrise, 2.93, vec3(1.0, 0.58, 0.18)) + atmosphere * exp(-length(sunrise) * 10.7));
	for (int i = 0; i < 2; i++) {
		float moon = float(i);
		float phase_angle = (0.22 + 0.12 * moon) * cue.y + 2.75 * moon + cue.z * 1.1;
		vec2 altitude = axis(phase_angle) * vec2(0.604, 0.323) * orbit_scale();
		vec2 delta = q - turn(0.455 - 0.59 * moon) * altitude;
		if (dot(delta, delta) < 0.0144) {
			color = satellite(color, delta, sun, 0.035 - 0.013 * moon, cue.y, px);
		}
	}
	color *= 1.0 - tool_presence * (1.0 - smoothstep(0.081, 0.158, r)) * 0.95;
	return color;
}
