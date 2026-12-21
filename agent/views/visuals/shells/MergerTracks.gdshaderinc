// Positions and velocities in neutron-star radii. Hand each slot over
// independently so tracers already in flight can finish their arcs.
float tracer_turnover(float id) {
	return -23.5 + 5.8 * hash_value(vec2(id, 108.0));
}

void merger_track(float id, vec2 uv, out vec2 vertex_position, out vec3 light, out vec2 shape) {
	vertex_position = vec2(-10.0);
	light = vec3(0.0);
	shape = vec2(0.0);
	float t = binary_orbit.x;
	float mass = hash_value(vec2(id, 81.0));
	float kind = hash_value(vec2(id, 57.0));
	float lane = hash_value(vec2(id, 2.0));
	vec3 u = vec3(hash_value(vec2(id, 39.0)), hash_value(vec2(id, 35.0)), hash_value(vec2(id, 41.0)));
	float side = u.x > 0.5 ? 1.0 : -1.0;
	float rare = pow(mass, 4.3);
	float fade = smoothstep(0.0, 0.72, t - tracer_turnover(id)) * remnant_visibility() * (1.0 - horizon_path.z);
	vec3 p;
	vec3 v;
	vec3 tint;
	float exposure = 0.012;
	float weight = 1.0;
	float release = 0.036 + 0.24 * u.z;
	if (horizon_path.x >= 11.0) {
		// Only nearby knots can sit in front of a lensed background.
		// Move in and out of the atmosphere on the disk's orbital clock.
		float r = 3.19 + 9.11 * pow(u.y, 1.36);
		float omega = 4.85 / (r * sqrt(r));
		float phi = TAU * u.x + omega * horizon_path.x;
		float bob = 0.79 * horizon_path.x + 5.32 * u.z;
		vec3 direction = orbital_axis(phi);
		direction.y = 0.039 + 0.161 * lane * lane * (0.5 + 0.5 * sin(bob));
		float scale = camera_path.x / (stellar_radii.x * horizon_path.y);
		p = direction * (r * scale);
		float turn = clamp((horizon_path.x - 20.0) / 36.0, 0.0, 1.0);
		float orbit_speed = (TAU / 6.0) * turn * (1.0 - turn);
		v = vec3(-p.z, 0.0, p.x) * (omega - orbit_speed);
		v.y = 0.0636 * r * scale * lane * lane * cos(bob);
		float depth = -camera_space(p - eye_position() / stellar_radii.x).z * stellar_radii.x / camera_path.x;
		fade = pulse_window(horizon_path.x, vec4(11.0, 16.0, 39.0, 47.0)) * pulse_window(depth, vec4(0.0, 0.084, 0.33, 0.66));
		fade *= smoothstep(0.039, 0.064, direction.y) * (0.65 + 0.94 * rare);
		tint = mix(vec3(1.61, 0.31, 0.05), vec3(1.61, 1.23, 0.81), u.z);
		exposure = 0.027;
		weight = 0.62;
	} else if (t < release) {
		// Spiral arms ahead of contact. Differentiate the angular lag
		// so a streak is tangent to the same stream that carries it.
		float speed = 0.105 + 0.226 * lane;
		float progress = fract(u.y + speed * t);
		float r = 0.98 + (2.65 + u.z) * progress * progress;
		float dr = 2.0 * (2.65 + u.z) * progress * speed;
		float theta = binary_orbit.z - tail_lag(r) + 0.46 * (u.z - 0.5);
		float angular = binary_orbit.w - tail_gradient(r) * dr;
		vec3 direction = orbital_axis(theta) * side;
		direction.y = 0.27 * (kind - 0.5) + 0.038 * sin(2.14 * t + 3.7 * r);
		p = direction * (r * tail_radius());
		v = direction * (dr * tail_radius()) + vec3(-p.z, 0.0, p.x) * angular;
		p += binary_centre();
		tint = mix(vec3(1.52, 0.43, 0.084), vec3(0.093, 0.64, 1.33), step(0.0, side));
		fade *= pulse_window(progress, vec4(0.0, 0.17, 0.68, 1.0)) * (1.0 - smoothstep(-0.11, 0.0, t - release));
		fade *= 0.64 + 0.98 * smoothstep(-14.0, -0.3, t);
	} else if (kind < 0.31 && t > 8.0) {
		// Slow fragments in the lee of the first shock. The camera
		// meets progressively smaller and hotter shells on the way in.
		float r = 0.18 + 1.47 * u.y;
		float latitude = 0.41 - 0.29 * r + (u.z - 0.5) * 1.24;
		float theta = 4.76 - 0.78 * r + (u.x - 0.5) * 2.28;
		vec3 direction = orbital_axis(theta) * cos(latitude);
		direction.y = sin(latitude);
		p = direction * (r * ejecta_extent());
		v = p * (0.134 + 1.35 / (0.63 + 1.35 * t));
		tint = mix(vec3(1.61, 0.33, 0.061), vec3(1.56, 1.22, 0.74), lane);
		if (lane > 0.87) {
			tint = vec3(0.21, 0.93, 1.61);
		}
		float close = length(p - eye_position() / stellar_radii.x) * stellar_radii.x / camera_path.x;
		fade *= pulse_window(t, vec4(8.0, 11.7, 16.71, 18.92)) * (1.0 - smoothstep(0.31, 1.13, close));
		fade *= 1.71 + 1.46 * rare;
		weight = 1.07 + 1.04 * (1.0 - smoothstep(0.04, 0.28, close));
		exposure = 0.048;
	} else if (kind < 0.31) {
		// Fast knots overtake the first expanding front. Broad inclinations
		// let a few graze the lens instead of staying in the orbital plane.
		float dt = t - release;
		float latitude = 2.0 * u.y - 1.0;
		float phi = TAU * u.x + 0.34 * u.z;
		vec3 direction = orbital_axis(phi) * sqrt(max(0.0, 1.0 - latitude * latitude));
		direction.y = latitude;
		float launch = 1.79 + 13.8 * pow(lane, 1.61);
		v = launch * direction;
		p = v * (dt + 0.021) + vec3(-direction.z, 0.0, direction.x) * 0.45;
		tint = mix(vec3(1.47, 0.51, 0.09), vec3(0.21, 0.82, 1.48), smoothstep(0.26, 0.81, abs(latitude)));
		fade *= pulse_window(dt, vec4(0.0, 0.084, 0.91, 3.53)) * (1.63 + rare * 2.71);
		exposure = 0.053;
		weight = 1.34;
	} else if (kind < 0.79) {
		// Slower, gold-rich clumps coasting along the corrugated wings.
		float dt = t - release;
		float r = 0.26 + 1.26 * sqrt(u.y);
		float angle = binary_orbit.z - 1.94 * r + 0.34 * log(1.0 + t) + 1.56 * (lane - 0.5);
		vec3 direction = vec3(cos(angle) * side, 0.34 * (u.z - 0.5), sin(angle) * side);
		p = direction * r * ejecta_extent();
		v = p / (0.36 + t) + vec3(-p.z, 0.0, p.x) * (binary_orbit.w + 0.34 / (1.0 + t));
		tint = mix(vec3(1.4, 0.12, 0.094), vec3(1.62, 0.84, 0.23), lane);
		fade *= pulse_window(dt, vec4(0.0, 0.64, 7.8, 23.4)) * (1.03 + 0.68 * cos(t * 2.7 + 17.1 * u.z));
		weight = 0.98;
	} else {
		// Successive packets of ionized gas accelerate up either funnel.
		float dt = t - release;
		float progress = fract(lane + log(1.0 + 1.14 * dt) * (0.79 + u.z));
		float height = 0.084 + 3.1 * progress * progress;
		float angle = u.y * TAU + 1.73 * dt - 3.2 * log(1.0 + height);
		vec3 axis = orbital_axis(angle) * (0.04 + 0.38 * u.z * u.z);
		axis.y = side;
		p = axis * (height * ejecta_extent());
		v = axis * (1.9 + height) * ejecta_extent();
		tint = mix(vec3(0.51, 0.18, 1.2), vec3(0.17, 0.91, 1.56), mass);
		fade *= pulse_window(progress, vec4(0.0, 0.13, 0.61, 1.0)) * pulse_window(dt, vec4(0.0, 0.76, 6.7, 16.0));
		weight = 0.98;
	}
	if (fade <= 0.0) {
		return;
	}
	vec3 view = camera_space(p - eye_position() / stellar_radii.x);
	float depth = -view.z;
	if (depth < 0.16) {
		return;
	}
	float focal = focal_length(render_size.x / render_size.y);
	vec2 projected = view.xy / depth;
	vec2 centre = (camera_path.yz + projected * focal) * vec2(1.0, -1.0);
	vec3 drift = camera_space(v);
	vec2 speed = (drift.xy + projected * drift.z) * vec2(1.0, -1.0) * focal * render_size.y / depth;
	vec2 along = speed / max(0.00001, length(speed));
	vec2 across = vec2(-along.y, along.x);
	float close = 1.0 - smoothstep(0.21, 2.49, depth);
	// A small viewport concentrates the same number of tracers in a
	// much narrower tail. Keep its strands visible between the sparks.
	float coverage = clamp(min(render_size.x, render_size.y) / (810.0 * particle_scale), 0.42, 1.0);
	weight *= sqrt(coverage);
	fade *= 0.26 + 0.74 * coverage;
	float size = particle_scale * weight * (0.45 + 0.53 * mass + 0.54 * rare) * (1.0 + 2.16 * close);
	float span = size + min(size * 22.0, length(speed) * exposure * 0.38);
	vec2 pixel = (uv - 0.5) * 7.0;
	vertex_position = render_size * 0.5 + centre * render_size.y + along * pixel.x * span + across * pixel.y * size;
	fade *= smoothstep(0.16, 1.18, depth);
	tint = mix(tint, vec3(1.51, 1.33, 1.02), 0.54 * rare);
	light = tint * fade * (0.078 + 1.07 * rare) * pow(size / span, 0.31);
	shape.x = -smoothstep(1.0, 3.28, span / size);
}
