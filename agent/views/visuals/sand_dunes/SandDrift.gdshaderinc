// Section the crest in world space. At a given depth each sample traces
// back to its launch position and time instead of sliding over the screen.
vec3 blowing_sand(vec3 color, vec3 eye, vec3 ray, float distance_z, float px, float clock) {
	// The smaller horn only ejects a shallow veil at its crown.
	bool horn = ray.x > 0.26;
	float end = min(horn ? 5.19 : 8.25, eye.z + distance_z);
	if (end < 2.3 || ray.y > 0.096 || (horn && end < 3.64)) {
		return color;
	}
	if (horn) {
		clock += 4.6;
	} else {
		// The crest lies within 0.72 of its linear trend. Reject a whole
		// ray at once when even its nearest point stays upwind.
		float approach = (ray.x + 0.235) * (ray.x < -0.235 ? end : 2.3);
		if (eye.x - eye.z * ray.x + approach > 0.52) {
			return color;
		}
	}
	float start = horn ? 3.64 : 2.3;
	// Intersect the view ray with a conservative parabolic ceiling above
	// the launch line. Keep the section grid fixed when the camera moves.
	float apex = horn ? 4.15 : 6.0;
	float k = horn ? 0.21 : 0.058;
	float ceiling = horn ? 1.79 : 2.365;
	float mid = apex - ray.y / (2.0 * k);
	float extent2 = (ceiling - eye.y - ray.y * (apex - eye.z)) / k + (mid - apex) * (mid - apex);
	if (extent2 <= 0.0) {
		return color;
	}
	float extent = sqrt(extent2);
	float density = 0.0;
	float particles = 0.0;
	float fine = 0.0;
	float illuminated = 0.0;
	bool crossing = (phase > 0.4 && phase < 9.6) || (phase > 19.0 && phase < 29.2);
	const float DZ = 0.033;
	int first = int(max(0.0, floor((mid - extent - start) / DZ) - 1.0));
	float limit = min(end + DZ, mid + extent + DZ);
	for (int i = first; i < 181; i++) {
		float z = start + DZ * (float(i) + 0.19 * sin(float(i) * 2.4));
		if (z > limit) {
			break;
		}
		vec2 q = eye.xy + ray.xy * (z - eye.z);
		float d = (horn ? horn_x(z) : crest_x(z)) - q.x;
		if (d < -0.075 || d > (horn ? 0.79 : 2.35)) {
			continue;
		}
		float y = q.y - (horn ? horn_height(z) : crest_height(z));
		if (y < -0.64 || y > 0.43) {
			continue;
		}
		float travel = max(d, 0.0);
		float source = smoothstep(2.3, 3.28, z) * (1.0 - smoothstep(6.35, 8.2, z));
		if (horn) {
			source = smoothstep(0.26, 0.32, ray.x) * 0.64 * bell((z - 4.47) * 3.65) *
			         (1.0 - smoothstep(0.16, 0.79, travel));
		}
		float ramp = smoothstep(-0.075, 0.031, d) * (1.0 - smoothstep(1.38, 2.35, d));
		float clipping = smoothstep(-DZ, DZ, end - z);
		float path = travel - clock * DRIFT_SPEED;
		float launch = launch_wind(travel / DRIFT_SPEED);
		// The wave lifts a line of grains at the crest. Evaluate its arrival
		// where each grain left the ground so the burst drifts downwind.
		float surge = 0.0;
		if (crossing) {
			float age = wave_age(vec2(q.x + d, z)) - travel / DRIFT_SPEED;
			surge = bell((age - (phase > 19.0 ? RETURN_WAVE : FIRST_WAVE)) * 3.9);
		}
		float pulse = flow_packet(path, z);
		float eddy = noise2(vec2(path * 3.4 + z, z * 4.6 - 0.29 * clock));
		float lane = noise2(vec2(path * 4.1 + z * 1.3, z * 12.8 - 1.4 * pulse));
		float rise = 0.097 + 0.105 * launch + 0.121 * surge + 0.17 * pulse + 0.14 * (eddy - 0.5);
		float lift = travel * (rise + 0.074 * (lane - 0.5)) * (horn ? 0.48 : 1.0);
		float altitude = y - lift + 0.228 * travel * travel;
		float spread =
		    0.019 + 0.011 * (1.0 - smoothstep(3.3, 5.6, z)) + travel * (0.071 + 0.063 * pulse + 0.021 * surge);
		float h = altitude / spread;
		float opacity = source * ramp * smoothstep(-0.64, -0.48, y) * clipping * (1.0 - smoothstep(0.33, 0.43, y));
		if (abs(h) < 3.4) {
			// Loose fines roll over the lip in filaments. Slower, denser
			// cores break into faster strands at the upper shear layer.
			vec2 uv = vec2(path * 2.76 + z * 0.7, h * 1.04 + z * 0.85);
			uv.y += 1.32 * noise2(uv * 0.64 + clock * 0.15);
			float swirls = dust(uv);
			vec2 fibre =
			    vec2(path * 5.2 - 0.56 * clock + z * 0.44, (0.59 * altitude + 0.41 * q.y) * 111.0 + z * 7.3);
			fibre.y += 2.4 * swirls + 0.58 * sin(2.5 * fibre.x + clock) + 1.4 * eddy;
			float streak = smoothstep(0.42, 0.87, noise2(fibre));
			float mass = opacity * (0.85 + 0.59 * launch) * exp(-travel * 1.65) * (0.28 + 1.38 * lane);
			float strand = smoothstep(0.29, 0.8, swirls) * (0.092 + 0.84 * pulse * pulse);
			fine += mass * streak * bell(h - 0.85) * (0.08 + 0.82 * pulse) * smoothstep(3.42, 5.44, z);
			density += mass * bell(h) * strand * (0.58 + 0.98 * streak * smoothstep(3.0, 4.4, z));
			// Light grains trace the same warped streamlines as the plume.
			vec2 mote_uv = vec2(path * 43.0, altitude * 102.0) + z * 73.0;
			float motes = grains(mote_uv, clamp(px * (z - eye.z) * 74.0, 0.046, 0.132), clock,
			                     sand_shutter() * (DRIFT_SPEED * 43.0) / (HOP_SPEED * 29.0));
			float beads = mass * bell((h - 0.25) * 0.82) * motes * (0.38 + 0.6 * pulse);
			particles += beads;
			illuminated += surge * (6.0 * beads + 0.16 * mass * strand * bell(h - 0.61));
		}
		// Heavier grains leave more slowly and land on the lee slope.
		// Differentiate the ballistic arc from the longer suspended drift.
		if (travel < 0.98 && y < 0.21) {
			float saltation = travel - HOP_SPEED * clock;
			float jump = noise2(vec2(saltation * 4.7, z * 5.8));
			float strength = launch_wind(travel / HOP_SPEED);
			float fall = y - travel * (0.082 + 0.18 * jump + 0.092 * strength - 1.27 * travel);
			float low = fall / (0.026 + 0.078 * travel);
			if (abs(low) < 2.8) {
				vec2 cell = vec2(saltation * 29.0, fall * 95.0) + z * 41.0;
				float beads = grains(cell, clamp(px * (z - eye.z) * 65.0, 0.051, 0.128), clock, sand_shutter());
				float weight = (0.7 + 0.55 * strength) * opacity * bell(low) * exp(-travel * 1.68);
				particles += weight * (beads * 1.34 + 0.008 * jump);
			}
		}
	}
	float light = 0.73 * (1.0 - exp(-(density + 0.84 * fine) * DZ * 10.9));

	vec3 sheet = mix(vec3(1.37, 0.83, 0.43), vec3(0.135, 0.916, 1.42), tide);
	vec3 pinpoints = mix(vec3(1.0, 0.75, 0.43), vec3(1.43, 1.16, 0.79), tide);
	vec3 glints = phase > 19.0 ? vec3(1.51, 0.74, 0.18) : vec3(0.27, 0.94, 1.56);
	return mix(color, sheet, light) + (pinpoints * particles + glints * illuminated) * (15.0 * DZ);
}
