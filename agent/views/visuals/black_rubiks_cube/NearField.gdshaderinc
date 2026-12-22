// Short paths reflected in the cover glass. Work in the rail's local
// frame so the image stays on the right mount after a permutation.
uniform vec4 lock_pose;
uniform vec3 lock_axle;
uniform float pinion_radius;
uniform float pinion_teeth;
uniform mat3 to_shaft;
uniform vec3 shaft_origin;
uniform vec3 slab_angles;
uniform float ball_count;

float shoe_distance(vec2 p, vec2 extent) {
	float bevel = min(0.016, min(extent.x, extent.y) * 0.6);
	vec2 q = abs(p) - extent + bevel;
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - bevel;
}

float cover(float d, float w) {
	return 1.0 - smoothstep(-w, w, d);
}

vec3 lock_contact(vec3 color, vec2 p, vec3 ray, vec3 n, float aa, float rough) {
	vec2 along = face_grid;
	if (hub) {
		along = abs(p.x) > abs(p.y) ? vec2(sign(p.x), 0.0) : vec2(0.0, sign(p.y));
	} else if (abs(dot(along, along) - 1.0) > 0.01) {
		return color;
	}
	mat2 axes = mat2(vec2(along.x, -along.y), vec2(along.y, along.x));
	vec2 pos = axes * p;
	vec2 q = pos - vec2(hub ? 0.418 : -0.335, 0.0);
	if (abs(q.x) > 0.34 || abs(q.y) > 0.37) {
		return color;
	}
	vec2 extent = hub ? vec2(0.057, 0.093) : vec2(0.133, 0.079);
	float d = shoe_distance(q, extent);
	vec3 key = normalize(vec3(-0.61, 0.79, 0.58) - vec3(light_shift, 0.0));
	vec2 light = axes * vec2(dot(key, tangent_x), dot(key, tangent_y));
	float occluded = shoe_distance(q + light * 0.031, extent);
	float incidence = dot(ray, n);
	vec2 slope = axes * vec2(dot(ray, tangent_x), dot(ray, tangent_y)) / max(0.17, incidence);
	vec2 hit = q + slope * 0.027;
	float width = aa + 0.002 + rough * 0.004;
	float shadow = shoe_distance(hit, extent);
	float metal = cover(shadow, width);
	float spine = line(abs(hit.y) - 0.054, 0.008, width);
	vec3 silver = vec3(0.517, 0.621, 0.745);
	vec3 brass = vec3(0.83, 0.51, 0.247);
	vec3 image = vec3(0.049, 0.061, 0.083) + silver * 0.25 * spine;
	image += brass * 0.45 * line(shadow + 0.006, 0.004, width);
	if (!hub) {
		float travel = mix(lock_pose.x, lock_pose.y, abs(along.y));
		vec2 axle = pos - lock_axle.xy;
		vec2 bed = pos - vec2(lock_axle.x, 0.083);
		vec2 bar = pos - vec2(lock_axle.x - 0.064 + travel, 0.084);
		d = min(d, min(length(axle) - 0.064, shoe_distance(bed, vec2(0.157, 0.031))));
		occluded = min(occluded, length(axle + light * 0.034) - 0.061);
		occluded = min(occluded, shoe_distance(bar + light * 0.043, vec2(0.091, 0.014)));
		// The saddle, rack and pinion sit at three different heights.
		vec2 bed_hit = bed + slope * 0.018;
		float saddle = shoe_distance(bed_hit, vec2(0.156, 0.029));
		float bezel = length(axle + slope * 0.018) - 0.063;
		float base = min(saddle, bezel);
		float base_mask = cover(base, width);
		image = mix(image, silver * (0.097 + 0.29 * line(base + 0.005, 0.004, width)), base_mask);
		metal = max(metal, base_mask);
		vec2 wheel = axle + slope * (lock_axle.z - 0.018);
		float phase = atan(wheel.y, wheel.x + 0.000001) - travel / pinion_radius;
		float teeth = cos(pinion_teeth * phase);
		float r = length(wheel);
		float band = r - pinion_radius - 0.005 * teeth;
		float gear = cover(band, width);
		vec3 bronze = brass * (0.4 + 0.24 * smoothstep(-1.0, 1.0, teeth));
		bronze += silver * 0.45 * line(band + 0.003, 0.002, width);
		image = mix(image, mix(silver * 0.23, bronze, smoothstep(0.025, 0.034, r)), gear);
		vec2 rack = bar + slope * 0.041;
		float side = shoe_distance(rack, vec2(0.091, 0.013));
		float rack_mask = cover(side, width);
		image = mix(image, brass * (0.36 + 0.48 * line(side + 0.002, 0.002, width)), rack_mask);
		metal = max(metal, max(gear, rack_mask));
	} else {
		vec2 pin = pos - vec2(0.443, 0.0);
		float height = 0.048 + 0.019 * lock_pose.z;
		occluded = min(occluded, length(pin + light * height) - 0.035);
		vec2 lug = pin + slope * height;
		float a = PI * 0.5 * lock_pose.w;
		vec2 local = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * lug;
		float lip = min(length(lug) - 0.026, shoe_distance(local, vec2(0.014, 0.035)));
		float mask = cover(lip, width);
		image = mix(image, brass * (0.25 + 0.51 * line(lip + 0.004, 0.002, width)), mask);
		metal = max(metal, mask);
	}
	float ambient = exp(-max(0.0, d) * 72.0);
	float cast = cover(occluded, aa + 0.014) * smoothstep(-0.08, 0.46, dot(key, n));
	color *= (1.0 - 0.71 * ambient) * (1.0 - 0.46 * cast);
	float strength = (0.74 - 0.18 * rough) * smoothstep(0.0, 0.3, incidence);
	return mix(color, image, strength * metal);
}

// The reflected view of the neighbouring slab changes during a turn.
// Intersect its two exposed faces in its own frame. The nearest surface
// is normally the underside of a projecting corner, occasionally the
// machined lip on the side. A larger ray footprint softens distant cuts.
vec3 slab_reflection(vec3 env, vec3 p, vec3 ray, vec3 normal, float rough, float aa) {
	if (joint.x < 0.003 || abs(dot(normal, joint_axis)) > 0.9) {
		return env;
	}
	vec3 origin = to_shaft * (p - shaft_origin);
	vec3 direction = to_shaft * ray;
	float cut = 0.5 + joint.x * 0.5;
	bool outer = abs(origin.y) > cut;
	float side = outer ? sign(origin.y) : sign(direction.y);
	if ((side > 0.0 ? joint.z : joint.w) < 0.5) {
		return env;
	}
	float target = outer ? 0.0 : side * (1.0 + joint.x);
	float angle = outer ? slab_angles.y : (side > 0.0 ? slab_angles.z : slab_angles.x);
	float c = cos(angle);
	float s = sin(angle);
	mat2 to_local = mat2(vec2(c, s), vec2(-s, c));
	origin.xz = to_local * origin.xz;
	direction.xz = to_local * direction.xz;
	origin.y -= target;
	vec2 box = abs(origin.xz) - vec2(1.482);
	float border = max(box.x, box.y);
	float h = abs(origin.y) - 0.48;
	float approach = 1.0 - smoothstep(-0.12, 0.21, border);
	float facing = smoothstep(0.0, 0.21, joint.x);
	// Adjacent corners act as flags even when a reflected ray misses.
	env *= 1.0 - 0.52 * approach * facing * exp(-max(h - joint.x, 0.0) * 5.2);
	if (direction.y * sign(origin.y) > -0.02) {
		return env;
	}
	vec3 inv = mix(vec3(-1.0), vec3(1.0), step(vec3(0.0), direction)) / max(abs(direction), vec3(0.00001));
	vec3 near_faces = -origin * inv - abs(inv) * vec3(1.482, 0.48, 1.482);
	vec3 far_faces = -origin * inv + abs(inv) * vec3(1.482, 0.48, 1.482);
	float t = max(near_faces.x, max(near_faces.y, near_faces.z));
	float out_t = min(far_faces.x, min(far_faces.y, far_faces.z));
	if (t < 0.0 || t > 2.35 || out_t < t) {
		return env;
	}
	vec3 hit = origin + direction * t;
	bool deck = near_faces.y >= max(near_faces.x, near_faces.z);
	vec2 plane = deck ? hit.xz : vec2(near_faces.x > near_faces.z ? hit.z : hit.x, hit.y);
	vec2 plate = plane - round(plane);
	float width = min(0.075, aa + 0.003 + (0.015 + 0.036 * rough) * t);
	float lip_dist = shoe_distance(plate, vec2(0.432));
	float lip = line(lip_dist, 0.013, width);
	vec3 silver = vec3(0.57, 0.696, 0.86);
	vec3 brass = vec3(0.81, 0.459, 0.19);
	vec3 mirror = silver * 0.067;
	if (deck) {
		// The deck, cage windows and dog sets pass at different speeds.
		// Offset the window phase by the average of the two race angles.
		float radius = length(plane);
		float azimuth = atan(plane.x, plane.y + 0.00001);
		float cage = 0.5 * (slab_angles.y + (side > 0.0 ? slab_angles.z : slab_angles.x));
		float theta = azimuth + angle - cage;
		float phase = theta * ball_count / TAU;
		vec2 window = vec2((phase - round(phase)) * TAU * 1.315 / ball_count, radius - 1.315);
		float port = cover(length(window) - 0.084, width);
		float ball = line(window.y + window.x * 0.42 - 0.023, 0.035, width);
		float marks = 0.5 + 0.5 * cos(96.0 * azimuth);
		mirror += brass * (0.16 + 0.43 * marks) * line(radius - 1.48, 0.046, width);
		mirror += silver * (0.086 + 0.67 * ball) * port;
		mirror += brass * 0.54 * line(radius - 1.358, 0.023, width);
		vec2 seat = abs(plane) - vec2(1.174);
		vec2 pad = vec2(seat.x + seat.y, seat.x - seat.y) * 0.707107;
		float dogs = cover(shoe_distance(pad, vec2(0.092, 0.181)), width);
		float slots = 0.5 + 0.5 * cos(49.087 * pad.y);
		mirror += brass * (0.18 + 0.49 * slots) * dogs;
	} else {
		// A second specular bounce from the projecting side of a tile.
		// Rotate its normal back out of the adjacent slab's own frame.
		vec2 side_n = near_faces.x > near_faces.z ? vec2(sign(hit.x), 0.0) : vec2(0.0, sign(hit.z));
		side_n = transpose(to_local) * side_n;
		vec3 adjacent = transpose(to_shaft) * vec3(side_n.x, 0.0, side_n.y);
		vec3 second = studio(reflect(ray, adjacent), p + t * ray, min(1.0, rough + 0.24 + 0.12 * t));
		plane.y += sign(target);
		float radius = length(plane);
		float angle_mark = atan(plane.y, plane.x + 0.00001);
		float marks = 0.5 + 0.5 * cos(120.0 * angle_mark);
		float arc = line(radius - 1.181, 0.072, width);
		float head = length(abs(plate) - vec2(0.329));
		float rim = line(head - 0.036, 0.009, width);
		mirror += second * cover(lip_dist, width) * (0.73 - 0.37 * arc);
		mirror += brass * (0.16 + 0.51 * marks) * arc;
		mirror += silver * (lip + rim) * (0.33 + second * 0.76);
		mirror += brass * line(lip_dist + 0.028, 0.004, width) * 0.33;
		mirror *= 0.18 + 0.82 * cover(lip_dist - 0.029, width);
	}
	float mask = smoothstep(0.0, 2.0 * width, out_t - t) * (1.0 - smoothstep(1.05, 2.35, t));
	return mix(env, mirror, 0.89 * mask * facing);
}
