// Flight coordinates are in radii of the large central droplet.
// xy = impact in screen space, z = size, w = descent (-1..0) or rebound (0..1).
uniform vec4 splashes[4];
uniform int splash_count;
uniform vec2 splash_lead;

const vec3 VIEW = vec3(0.0, 0.8, 0.6);
const vec3 DOWN = vec3(0.0, 0.6, -0.8);

// The hollow pushes a fluted sheet of water up and away. It folds
// back into the pool as the central jet breaks through.
float crown_distance(vec3 p, float t) {
	float angle = atan(p.y, p.x + 0.00001);
	float growth = sin(PI * min(1.0, t / 0.31));
	float height = growth * (1.27 + 0.34 * sin(9.0 * angle) + 0.21 * sin(14.0 * angle + 0.8));
	vec2 edge = vec2(0.65 * height, height + 0.56);
	vec2 q = vec2(length(p.xy) - 1.55 - 8.4 * t, p.z + 0.56);
	float span = clamp(dot(q, edge) / dot(edge, edge), 0.0, 1.0);
	float width = 0.083 + 0.112 * span * span + 0.58 * pow(1.0 - span, 3.0);
	return length(q - span * edge) - width * growth;
}

// Smooth union of a tapered water column and the drop breaking free.
float jet_distance(vec3 p, vec4 motion) {
	float r = length(p.xy);
	float z = clamp(p.z, 0.0, motion.y);
	float radius = (0.36 + 1.96 * exp(-0.84 * z) + 0.039 * cos(3.6 * z + motion.w * 18.0)) * smoothstep(0.0, 1.0, motion.y);
	float jet = length(vec2(r, p.z - z)) - radius;
	float bead = length(vec2(r, (p.z - motion.x) / motion.z)) - 0.96;
	float blend = max(0.87 - abs(bead - jet), 0.0);
	float distance_to_surface = min(jet, bead) - (0.25 / 0.87) * blend * blend;
	if (motion.w < 0.31) {
		distance_to_surface = min(distance_to_surface, crown_distance(p, motion.w));
	}
	return distance_to_surface;
}

vec3 jet_normal(vec3 p, vec4 motion) {
	vec2 e = vec2(0.009, -0.009);
	return normalize(e.xyy * jet_distance(p + e.xyy, motion) + e.yyx * jet_distance(p + e.yyx, motion)
		+ e.yxy * jet_distance(p + e.yxy, motion) + e.xxx * jet_distance(p + e.xxx, motion));
}

// The upper surface reflects the sky. A bright crescent on the far side
// of the drop comes from light focused through the lens of water.
vec3 bead_light(vec3 normal, vec3 glass, vec3 blue) {
	vec3 ray = reflect(-VIEW, normal);
	float facing = max(0.0, dot(normal, VIEW));
	float rim = pow(1.0 - min(1.0, facing), 2.3);
	float sky = smoothstep(-0.05, 0.95, ray.z - 0.15 * ray.x);
	float window = bell((ray.x - 0.26 * ray.z - 0.3) * 5.2) * smoothstep(0.2, 0.98, ray.z);
	float edge = bell(15.0 * (ray.z + 0.17 * ray.x - 0.23)) * smoothstep(0.05, 0.91, -ray.y);
	float sun = pow(max(dot(ray, vec3(0.41, -0.73, 0.546)), 0.0), 40.0);
	float lower = dot(normal, DOWN);
	float lens = bell((length(vec2(normal.x, lower) + vec2(0.20, 0.19)) - 0.89) * 11.0);
	lens *= smoothstep(0.12, 0.58, lower - normal.x * 0.18);
	vec3 tint = mix(blue, glass, 0.41 + normal.x * 0.32);
	vec3 color = tint * (0.17 + 0.43 * sky + 0.27 * lens) + vec3(0.00, 0.016, 0.04);
	if (daylight) {
		color = mix(color, vec3(0.92, 0.99, 1.0), 0.26 + 0.46 * sky);
	}
	color *= 1.0 - 0.69 * bell((ray.z + 0.76) * 4.0);
	color += vec3(0.8, 0.98, 1.0) * (0.16 * sky + 0.75 * window + 0.79 * edge + 0.91 * rim);
	color += vec3(1.0, 0.83, 0.57) * (1.67 * sun + 0.94 * lens * bell(2.0 * (normal.x + 0.37)));
	return min(vec3(1.0), color);
}

// See the falling bead and its softer reflection converge at the point
// of impact. Time is measured backwards from contact. Gravity accelerates
// the bead, while the apparent length increases with its speed.
vec3 incoming_drop(vec2 q, float remaining, float pixel, vec2 slope, vec3 glass, vec3 blue, vec3 water) {
	float height = 0.55 + remaining * (29.0 - 5.0 * remaining);
	bool mirror = q.y > 0.0;
	if (mirror) {
		q += clamp(2.0 * height * slope, vec2(-2.0), vec2(2.0));
		q.y = -q.y;
	}
	q += vec2(-0.34 * remaining, height);
	q.y /= 1.25 + 0.26 * (1.0 - remaining);
	q.x *= 1.0 - 0.13 * q.y;
	float d = length(q);
	float edge = mirror ? 0.27 + 0.07 * height : pixel + 0.075;
	float coverage = 1.0 - smoothstep(1.0 - edge, 1.0 + edge, d);
	if (coverage > 0.0) {
		vec3 n = vec3(q.x, 0.0, 0.0) + DOWN * q.y + VIEW * sqrt(max(0.0, 1.0 - d * d));
		vec3 surface = bead_light(normalize(n), glass, blue);
		if (mirror) {
			coverage *= 0.57 * bell(height * 0.079) * smoothstep(-0.31, 1.4, height);
		}
		water = mix(water, surface, coverage);
	}
	return water;
}

float drop_height(float time) {
	float t = (time - 0.12) / 0.88;
	return 36.8 * t * (1.0 - t) - 0.9;
}

// Cast only the few rays that can meet the column above the waterline.
vec3 water_jet(vec2 q, float time, float pixel, vec3 glass, vec3 blue, vec3 water) {
	float apex = drop_height(time);
	float trunk = max(0.0, apex) * (1.0 - smoothstep(0.30, 0.59, time));
	vec4 motion = vec4(apex, trunk, 1.0 + 0.33 * bell((time - 0.39) * 9.0) - 0.10 * bell((time - 0.62) * 9.0), time);
	vec3 point = vec3(q.x, q.y * DOWN.y, q.y * DOWN.z);
	point += VIEW * max(5.8, 2.6 + 0.6 * apex);
	float proximity = 10.0;
	vec3 nearest = point;
	for (int i = 0; i < 24; ++i) {
		float distance_to_jet = jet_distance(point, motion);
		if (distance_to_jet < proximity) {
			nearest = point;
			proximity = distance_to_jet;
		}
		if (distance_to_jet <= 0.008 || point.z < 0.0) {
			break;
		}
		point -= VIEW * max(0.012, distance_to_jet * 0.85);
	}
	point = nearest;
	float coverage = (1.0 - smoothstep(0.015, 0.015 + pixel, proximity)) * smoothstep(0.0, 0.52, point.z);
	if (motion.w < 0.31) {
		coverage *= 1.0 - 0.31 * smoothstep(1.5, 2.4, length(point.xy));
	}
	if (coverage > 0.001) {
		vec3 surface = bead_light(jet_normal(point, motion), glass, blue);
		water = mix(water, surface, coverage);
	}
	return water;
}

// Ballistic spray projected into the same tilted camera as the jet.
vec3 spray(vec2 q, float t, float pixel, float phase, vec3 glass, vec3 blue, vec3 water) {
	for (int i = 0; i < 12; ++i) {
		float seed = float(i);
		vec3 random = seeds(vec2(seed + 0.1, phase));
		float angle = phase + (seed + random.x * 0.6) * (TAU / 12.0);
		vec2 axis = vec2(cos(angle), sin(angle) * DOWN.y);
		float flight = t / (0.48 + random.y * 0.33);
		float h = 4.0 * flight * (1.0 - flight) * (1.6 + random.y * 4.5);
		float radius = 0.072 + 0.23 * random.z * random.z;
		vec2 rel = q - axis * (1.86 + flight * (3.9 + random.y * 3.2)) + vec2(0.0, 0.8 * h);
		float dist = length(rel);
		float opacity = smoothstep(0.0, 0.62, h);
		if (dist < radius + pixel && opacity > 0.0) {
			vec2 n = rel / radius;
			vec3 normal = normalize(vec3(n.x, 0.0, 0.0) + DOWN * n.y + VIEW * sqrt(max(0.0, 1.0 - dot(n, n))));
			float alpha = 1.0 - smoothstep(radius - pixel * 0.65, radius + pixel * 0.65, dist);
			vec3 color = bead_light(normal, glass, blue);
			if (!daylight) {
				color += vec3(0.27, 0.32, 0.34);
			}
			water = mix(water, color, alpha * opacity);
		}
	}
	return water;
}

vec3 splash_water(vec2 uv, vec2 px, vec2 slope, vec3 glass, vec3 blue, vec3 water) {
	for (int i = 0; i < splash_count; ++i) {
		vec4 hit = splashes[i];
		vec2 lead_time = splash_lead * inversesqrt(hit.z);
		hit.w = hit.w < 0.0 ? min(0.0, hit.w + lead_time.x) : min(1.0, hit.w + lead_time.y);
		float unit = 0.018 * hit.z;
		vec2 q = (uv - hit.xy) * vec2(px.y / px.x, 1.0) / unit;
		float pixel = px.y / unit;
		if (hit.w < 0.038 && abs(q.x) < 6.0) {
			float arrival = hit.w < 0.0 ? -hit.w : -2.16 * hit.w;
			water = incoming_drop(q, arrival, pixel, slope, glass, blue, water);
		}
		if (hit.w < 0.0) {
			continue;
		}
		if (max(abs(q.x), abs(q.y)) > 10.0) {
			continue;
		}
		if (hit.w > 0.38 && q.y > 0.0) {
			// Reflect the flying bead in the moving, tilted water plane.
			float projection = 0.8 * drop_height(hit.w);
			vec2 reflected = q - vec2(0.0, projection) + clamp(slope * (1.8 * projection), vec2(-1.9), vec2(1.9));
			reflected.y *= -1.08;
			float d = length(reflected);
			float gain = smoothstep(0.0, 0.9, q.y) * (1.0 - smoothstep(0.59, 1.4, d));
			vec3 normal = vec3(reflected.x, 0.0, 0.0) + DOWN * reflected.y + VIEW * sqrt(max(0.0, 1.0 - d * d));
			water = mix(water, bead_light(normalize(normal), glass, blue), gain * 0.48 * smoothstep(0.38, 0.55, hit.w));
		}
		// Only the small region containing the fluted rim needs four
		// subpixel rays. The smooth column can use the distance estimate.
		bool crown = hit.w < 0.31;
		if (abs(q.x) < (crown ? 5.3 : 2.6) && q.y < (crown ? 3.6 : 1.9)) {
			if (crown && q.y > -4.8) {
				vec3 sum = vec3(0.0);
				vec2 sub = vec2(0.125, 0.375) * pixel;
				for (int k = 0; k < 4; ++k) {
					sum += water_jet(q + sub, hit.w, 0.5 * pixel, glass, blue, water);
					sub = vec2(-sub.y, sub.x);
				}
				water = sum * 0.25;
			} else {
				water = water_jet(q, hit.w, pixel, glass, blue, water);
			}
		}
		if (hit.w < 0.81) {
			water = spray(q, hit.w, pixel, hit.x * 17.0 + hit.y, glass, blue, water);
		}
	}
	return water;
}
