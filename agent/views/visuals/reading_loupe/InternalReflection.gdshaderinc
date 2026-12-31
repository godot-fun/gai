// The glass is bounded by the intersection of two spheres and a cylinder.
// Follow a ray to the first exit, including a ray that turns at the sidewall.
const float CELL_R = GLASS + 0.002;

vec3 cylinder_hit(vec3 origin, vec3 ray) {
	float a = max(0.0000001, dot(ray.xy, ray.xy));
	float b = dot(ray.xy, origin.xy);
	float c = max(0.0, CELL_R * CELL_R - dot(origin.xy, origin.xy));
	return origin + ray * ((sqrt(b * b + a * c) - b) / a);
}

// The rim is looking into a narrow annular gap. Two sloped shoulders
// of the retainer are visible above a recessed, almost black spacer.
vec3 retainer(vec3 point, vec3 ray, float nz, float blur, vec3 bounce) {
	vec2 radial = normalize(point.xy);
	float cos_theta = max(dot(radial, ray.xy), 0.065);
	float z = point.z + cell_extension() + 0.009 * ray.z / cos_theta;
	float cut = band(z, -0.073, -0.041, blur);
	float top = smoothstep(-0.026 - blur, -0.019 + blur, z);
	float slope = 0.37 * cut + 0.88 * top;
	vec3 normal = to_room(normalize(vec3(-radial, slope)), nz);
	vec3 v = -to_room(ray, nz);
	vec3 origin = studio_origin(to_room(point, nz));
	vec3 polished = polish(v, normal, origin, SILVER * 0.79, 0.038 + blur);
	float groove = strip(z + 0.056, 0.005 + blur);
	float seat = (0.018 + 0.84 * cut + 0.51 * top) * (1.0 - 0.89 * groove);
	return (polished + 0.135 * bounce + 0.024 * SILVER) * seat;
}

// Trace the return from the rear interface. A glancing ray may visit
// several walls before it emerges. Each exit gets only its transmitted
// share, leaving the complementary power to the next reflection.
vec3 rear_image(GlassPath path, float nz, float aa, vec3 bounce) {
	vec3 p = path.rear;
	vec3 ray = reflect(path.inside, path.back_normal);
	vec3 energy = vec3(1.0);
	vec3 sum = vec3(0.0);
	for (int i = 0; i < 5; i++) {
		vec3 front = hit_cap(p, ray, front_center(), FRONT_R, 1.0);
		vec3 back = hit_cap(p, ray, rear_center(), REAR_R, 1.0);
		bool upper = dot(front - back, ray) < 0.0;
		vec3 q = upper ? front : back;
		bool wall = dot(q.xy, q.xy) > CELL_R * CELL_R;
		vec3 inward;
		if (wall) {
			q = cylinder_hit(p, ray);
			inward = vec3(-q.xy / CELL_R, 0.0);
		} else {
			float center = upper ? front_center() : rear_center();
			inward = (vec3(0.0, 0.0, center) - q) / (upper ? FRONT_R : REAR_R);
		}
		vec3 air = refract(ray, inward, IOR);
		float ci = max(-dot(ray, inward), 0.0);
		float ct = max(-dot(air, inward), 0.0);
		vec3 reflection = vec3(1.0);
		if (ct > 0.0) {
			float blur = 0.009 + 0.016 * float(i) + aa * 1.86;
			vec3 exit_light;
			if (wall) {
				reflection = vec3(dielectric(ci, ct, 1.0 / IOR));
				exit_light = retainer(q, air, nz, blur, bounce);
			} else {
				reflection = coating(ct, upper ? 1.0 : 0.961);
				if (upper) {
					vec3 outgoing = to_room(air, nz);
					vec3 origin = studio_origin(to_room(q, nz));
					exit_light = studio(outgoing, origin, blur).rgb * smoothstep(-0.1, 0.15, outgoing.z);
				} else {
					exit_light = bounce;
				}
			}
			sum += energy * (1.0 - reflection) * exit_light;
		}
		energy *= reflection;
		if (visual_peak(energy) < 0.000016) {
			break;
		}
		p = q;
		ray = reflect(ray, inward);
	}
	return sum;
}
