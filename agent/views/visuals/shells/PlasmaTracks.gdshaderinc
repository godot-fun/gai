// A stream of cool condensations drains down the inner faces of the
// magnetic arch. Others rise and fall in short arcs over the convection
// cells, or travel with the faster eruption on the left of the flight.
vec3 coronal_path(float kind, float side, float age, vec3 randoms, float time) {
	float lift = 4.0 * age * (1.0 - age);
	vec3 p;
	if (kind < 0.38) {
		float opening = (0.34 + 0.76 * randoms.x) * 0.159;
		float arc = 0.5 * PI * (1.0 - age * age);
		float width = cos(arc) * opening;
		float height = 0.107 + 0.078 * smoothstep(29.0, 39.0, time) + 0.012 * sin(time * 0.81);
		float h = sin(arc) * (0.37 + 0.69 * randoms.x);
		float twist = 5.7 * arc + 3.1 * randoms.y + 0.61 * time;
		p.x = side * width + 0.159 * (-0.19 * h + 0.095 * sin(h * 4.4 + 0.43 * time));
		p.y = 0.07 * (randoms.z - 0.5) + 0.009 * cos(twist);
		p.z = 0.976 + height * h + 0.009 * sin(twist);
	} else if (kind < 0.63) {
		float scatter = (0.009 + 0.071 * age) * randoms.z;
		float angle = randoms.x * TAU + age * 2.5;
		float height = 0.027 + 0.104 * smoothstep(37.0, 43.5, time);
		p = vec3(cos(angle) * scatter, sin(angle) * scatter, 1.0 + height * lift * (0.44 + 0.73 * randoms.y));
		p.x += age * age * 0.13;
		p.xz = spin(p.xz, 0.061);
		p.yz = spin(p.yz, -0.076);
	} else {
		float longitude = (randoms.x - 0.5) * 0.54 + age * 0.029;
		float latitude = randoms.y * 0.92 - 0.39 + 0.053 * (age - 0.5);
		float altitude = lift * (0.006 + 0.056 * pow(randoms.z, 4.0));
		p = vec3(0.0, 0.0, 1.0 + altitude);
		p.xz = spin(p.xz, longitude);
		p.yz = spin(p.yz, latitude);
	}
	return p;
}

void plasma_track(float id, vec2 uv, out vec2 vertex_position, out vec3 light, out vec2 knot) {
	vertex_position = vec2(-10.0);
	light = vec3(0.0);
	knot = vec2(0.0);
	float time = stellar_cycle * STELLAR_SECONDS;
	float surface = near_surface();
	float shell = pulse_window(blast_age, vec4(0.03, 0.68, 13.6, 17.5));
	if (surface + shell <= 0.0) {
		return;
	}
	float kind = hash_value(vec2(id, 87.0));
	float mass = hash_value(vec2(id, 91.0));
	float start = hash_value(vec2(id, 96.0));
	vec3 u = vec3(hash_value(vec2(id, 22.0)), hash_value(vec2(id, 27.0)), hash_value(vec2(id, 34.0)));
	vec3 p;
	vec3 velocity;
	float opacity;
	vec3 hue;
	float unit;
	float rush = 0.0;
	if (surface > 0.0) {
		unit = stellar_radii.x;
		float side = mod(id, 2.0) < 1.0 ? 1.0 : -1.0;
		float age = fract(start + time * (0.18 + 0.36 * mass));
		p = coronal_path(kind, side, age, u, time);
		velocity = coronal_path(kind, side, age + 0.004, u, time) - p;
		vec3 eye = eye_position() / unit;
		vec3 path = p - eye;
		float closest = clamp(-dot(eye, path) / max(0.00001, dot(path, path)), 0.0, 1.0);
		float clear = smoothstep(1.0, 1.004, length(eye + closest * path));
		opacity = clear * surface * pulse_window(age, vec4(0.0, 0.15, 0.79, 1.0));
		if (kind >= 0.38 && kind < 0.63) {
			opacity *= pulse_window(time, vec4(36.3, 40.7, 43.8, 47.5));
		}
		hue = mix(vec3(1.0, 0.18, 0.012), vec3(1.0, 0.89, 0.4), mass * mass);
	} else {
		// The same clumps outrun the fireball, pass the observer, then
		// resolve into strands on the cooling shell during the outward turn.
		unit = stellar_radii.y;
		float phi = u.x * TAU;
		float theta = kind < 0.53 ? acos(2.0 * u.y - 1.0) : 0.008 + 0.45 * pow(u.y, 0.75);
		vec3 normal = vec3(sin(theta) * cos(phi), sin(theta) * sin(phi), cos(theta));
		float spray = 0.5 + 0.5 * sin(phi * 9.0 + theta * 3.0 + 0.36 * cos(phi * 17.0));
		float speed = kind < 0.53 ? 0.61 + 1.37 * pow(u.z, 3.0) + 0.27 * spray : 0.77 + 0.42 * u.z;
		if (kind > 0.963) {
			speed = 0.64 + 0.74 * u.z;
		}
		speed = mix(speed, 0.774 + 0.39 * u.z, smoothstep(4.0, 8.5, blast_age));
		p = normal * speed;
		velocity = normal;
		rush = pulse_window(blast_age, vec4(0.13, 0.97, 4.12, 6.87));
		float near_eye = smoothstep(0.11, 0.35, theta);
		float visibility = mix(1.0, near_eye + 0.51 * smoothstep(1.7, 3.0, blast_age), rush);
		opacity = shell * visibility * (0.67 + 0.25 * sin(time * 2.0 + start * 37.0));
		vec3 hot = mix(vec3(1.0, 0.22, 0.036), vec3(1.0, 0.89, 0.56), mass * mass);
		vec3 cold = mix(vec3(0.28, 0.82, 1.0), vec3(1.0, 0.53, 0.17), smoothstep(-0.072, 0.04, -p.y + p.x * 0.55));
		hue = mix(hot, cold, smoothstep(4.12, 8.1, blast_age));
	}
	vec3 local = camera_space(p - eye_position() / unit);
	float depth = -local.z;
	if (depth <= 0.006 || opacity <= 0.0) {
		return;
	}
	vec3 drift = camera_space(velocity);
	vec2 projected = local.xy / depth;
	float focal = focal_length(render_size.x / render_size.y);
	vec2 center = (camera_path.yz + projected * focal) * vec2(1.0, -1.0);
	vec2 tangent = (drift.xy + projected * drift.z) * vec2(1.0, -1.0);
	vec2 axis = tangent / max(0.000001, length(tangent));
	vec2 across = vec2(-axis.y, axis.x);
	float distance_fade = smoothstep(0.006, 0.048, depth);
	float size = clamp(render_size.y * focal * 0.000175 / depth, 0.68 * particle_scale, 2.5 * particle_scale) * (0.59 + mass * 0.76);
	float stretch = surface > 0.0 ? 1.9 + mass * 1.4 : 1.08 + 1.81 * (1.0 - smoothstep(0.025, 0.22, depth));
	float blur = 1.0 - smoothstep(0.012, 0.39, depth);
	size *= 1.0 + rush * (0.95 * blur + 0.35 * mass);
	stretch += rush * (1.2 + 2.4 * mass + 4.1 * blur) * smoothstep(0.1, 0.62, length(tangent));
	if (kind > 0.963 && rush > 0.0) {
		// Resolve a few large fragments into opaque heads and curling
		// wakes as they approach, preserving the projected flight axis.
		float resolve = rush * (1.0 - smoothstep(0.35, 1.13, depth));
		size *= 1.0 + resolve * (1.9 + 2.1 * start);
		size = min(size, max(3.0, render_size.y * 0.017));
		stretch = mix(stretch, 1.54 + mass + 1.1 * blur, resolve);
		knot = vec2(resolve * smoothstep(0.012, 0.074, depth), start * 37.0 + 5.6 * blast_age);
	}
	vec2 pixel = (uv - 0.5) * 7.0 * size;
	vertex_position = 0.5 * render_size + center * render_size.y + axis * pixel.x * stretch + across * pixel.y;
	light = hue * opacity * distance_fade * (0.071 + 0.88 * pow(mass, 4.0)) * (1.0 + 1.32 * rush);
}
