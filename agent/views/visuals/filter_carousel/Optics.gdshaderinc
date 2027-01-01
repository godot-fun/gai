// A single continuous gyroid sheet. Trace from the open side of the
// slab, looking through the cut-outs at the glazed interior behind it.
float gyroid_distance(vec3 p, float thickness) {
	float surface = dot(sin(p), cos(p.yzx));
	float wall = sqrt(surface * surface + 0.005) - thickness;
	float face = 0.81 - 1.5 * p.z;
	const float fillet_width = 0.43;
	float seam = max(fillet_width - abs(wall - face), 0.0);
	return (max(wall, face) + 0.25 * seam * seam / fillet_width) * 0.55;
}

vec3 glaze_sample(vec2 q, float thickness, float change, vec3 ray, out float rim_distance) {
	vec3 origin = vec3(q + vec2(0.18, 0.39), 0.0);
	float depth = 0.0;
	float previous = 1.0;
	float step_size = 0.0;
	vec3 hit = origin;
	bool found = false;
	rim_distance = 1.0;
	for (int i = 0; i < 48; i++) {
		hit = origin + ray * depth;
		float dist = gyroid_distance(hit, thickness);
		if (dist < 0.0003) {
			float rate = max(0.016, (previous - dist) / max(step_size, 0.0001));
			depth += dist / rate;
			hit = origin + ray * depth;
			found = true;
			rim_distance = min(rim_distance, 0.34 * rate * rate);
			break;
		}
		if (depth >= 10.0) break;
		// Step through grazing minima instead of spending the whole budget
		// there. A secant correction above recovers the point of contact.
		if (dist > previous) rim_distance = min(rim_distance, previous);
		step_size = max(0.046, dist);
		previous = dist;
		depth += step_size;
	}
	vec3 ambient = stock(vec3(0.008, 0.016, 0.062), vec3(0.09, 0.175, 0.31));
	if (!found) return ambient;
	// Differentiate the rounded intersection at the hit.
	vec3 s = sin(hit);
	vec3 c = cos(hit);
	float wall = dot(s, c.yzx);
	float smooth_wall = sqrt(wall * wall + 0.005);
	float side = clamp(0.5 + (smooth_wall - thickness - 0.81 + 1.5 * hit.z) / 0.86, 0.0, 1.0);
	vec3 gradient = (c * c.yzx - s * s.zxy) * (wall / smooth_wall);
	vec3 normal = mix(vec3(0.0, 0.0, -1.5), gradient, side);
	normal *= inversesqrt(max(0.000001, dot(normal, normal)));
	vec3 light = normalize(vec3(-0.56, -0.75 + 0.14 * change, -0.58));
	vec3 half_light = normalize(light - ray);
	float ao = clamp(gyroid_distance(hit + normal * 0.49, thickness) * 2.5, 0.0, 1.0);
	float shade = clamp(0.39 + gyroid_distance(hit + light * 0.79, thickness) * 2.6, 0.0, 1.0);
	float diffuse = max(0.0, dot(normal, light));
	float spec = max(0.0, dot(normal, half_light));
	float coat = pow(spec, 17.0) * 0.29 + pow(spec, 142.0) * 0.76;
	float edge = abs(wall) / thickness;
	float gold = 1.0 - smoothstep(0.22, 0.41, edge);
	float fillet = exp(-abs(edge - 0.61) * 12.8);
	vec3 ivory = stock(vec3(0.91, 0.955, 0.95), vec3(1.0, 0.966, 0.90));
	vec3 cobalt = stock(vec3(0.023, 0.32, 0.71), vec3(0.052, 0.49, 0.84));
	vec3 porcelain = mix(cobalt, ivory, smoothstep(-0.059, 0.059, wall));
	vec3 sky = reflect(ray, normal);
	float window = dot(sky, normalize(vec3(-0.37, 0.78, -0.57)));
	float strip = exp(-abs(window - 0.63) * 19.0);
	float sheen = exp(-abs(window - 0.41) * 7.9) + 0.19 * sin(window * 19.0);
	float fresnel = pow(clamp(1.0 + dot(ray, normal), 0.0, 1.0), 3.0);
	vec3 rim = vec3(1.0, 0.55, 0.16) * (0.53 + 0.41 * sheen + 0.39 * diffuse - 0.31 * window);
	rim += vec3(0.84, 0.71, 0.46) * pow(max(0.0, 1.0 - abs(window - 0.38)), 11.0);
	vec3 sun = porcelain * (0.292 + 0.87 * diffuse * shade);
	sun += vec3(0.063, 0.21, 0.33) * max(0.0, -normal.y) + vec3(0.23, 0.12, 0.066) * max(0.0, normal.y);
	sun = mix(sun, rim, max(gold, fillet));
	sun += vec3(0.96, 0.95, 0.94) * (coat + 0.27 * strip + 0.19 * fresnel);
	float occlusion = exp(-0.49 * max(depth - 0.75, 0.0)) * (0.46 + 0.54 * ao);
	return mix(ambient, sun, occlusion);
}

vec3 porcelain_gyroid(vec2 uv, vec2 size) {
	float t = signal_time * 0.92;
	float ink = plate_at(uv, 4.22);
	vec2 q = turn((uv - 0.5) * size, -0.37) / 57.0;
	q += vec2(0.49 * sin(q.y * 0.59 + 0.58 * t), 0.415 * cos(q.x * 0.69 - 0.51 * t));
	float change = sin(0.91 * t + 0.38 * q.x + 0.45 * q.y);
	float thickness = 0.37 + 0.099 * change + 0.14 * ink;
	vec3 ray = normalize(vec3(0.29 + 0.16 * sin(0.68 * t), -0.34 + 0.19 * cos(0.51 * t), 1.0));
	vec2 dx = dFdx(q);
	vec2 dy = dFdy(q);
	float edge;
	vec3 surface = glaze_sample(q, thickness, change, ray, edge);
	float variation = fwidth(luminance(surface));
	if (edge < 0.016 / pattern_scale || variation > 0.082) {
		// Openings can reveal a much deeper layer. Average the light from
		// individual rays at silhouettes and along the gilded rim.
		surface = vec3(0.0);
		for (int i = 0; i < 4; i++) {
			vec2 loc = surface_sample(i);
			vec2 step_uv = 1.22 * (loc.x * dx + loc.y * dy);
			surface += glaze_sample(q + step_uv, thickness, change, ray, edge);
			surface += glaze_sample(q - step_uv, thickness, change, ray, edge);
		}
		surface *= 0.125;
	}
	return surface + stock(vec3(0.28, 0.34, 0.42), vec3(-0.4, -0.35, -0.32)) * ink;
}

// Intersect a ray with a fourfold family of facet planes. Keep the first
// exit, including the normal of the plane responsible for the cut. The
// crown and pavilion share one convex volume, cropped inside its girdle.
void facet_planes(vec3 origin, vec3 ray, vec3 n, float bound, inout float reach, inout vec3 face, inout float next_hit) {
	vec2 cross_axis = vec2(-n.y, n.x);
	vec2 a = vec2(dot(n.xy, origin.xy), dot(cross_axis, origin.xy));
	vec2 b = vec2(dot(n.xy, ray.xy), dot(cross_axis, ray.xy));
	vec4 slope = vec4(b, -b) + n.z * ray.z;
	vec4 gap = (bound - n.z * origin.z) - vec4(a, -a);
	vec4 distances = max(vec4(0.0), gap) / max(vec4(0.00001), slope);
	distances = mix(vec4(100.0), distances, step(vec4(0.00001), slope));
	vec2 pair = min(distances.xy, distances.zw);
	float first = min(pair.x, pair.y);
	vec2 far_pair = max(distances.xy, distances.zw);
	float second = min(max(pair.x, pair.y), min(far_pair.x, far_pair.y));
	next_hit = min(min(next_hit, second), max(reach, first));
	if (first < reach) {
		reach = first;
		vec2 side = first == pair.x ? n.xy : cross_axis;
		face = vec3((first == distances.x || first == distances.y) ? side : -side, n.z);
	}
}

vec3 crown_planes(vec3 origin, vec3 ray, out float reach, out float next_hit) {
	next_hit = 100.0;
	reach = ray.z > 0.00001 ? (0.33 - origin.z) / ray.z : 100.0;
	vec3 face = vec3(0.0, 0.0, 1.0);
	facet_planes(origin, ray, vec3(0.44, 0.0, 1.0), 0.49, reach, face, next_hit);
	facet_planes(origin, ray, vec3(0.31, 0.31, 1.0), 0.477, reach, face, next_hit);
	facet_planes(origin, ray, vec3(0.86, 0.0, 1.0), 0.782, reach, face, next_hit);
	facet_planes(origin, ray, vec3(0.588, 0.588, 1.0), 0.93, reach, face, next_hit);
	facet_planes(origin, ray, vec3(0.695, 0.273, 1.0), 0.717, reach, face, next_hit);
	facet_planes(origin, ray, vec3(0.695, -0.273, 1.0), 0.717, reach, face, next_hit);
	return face;
}

float jewel_light(vec3 ray, float t) {
	vec2 v = turn(ray.xy, 0.47 * sin(0.64 * t) - 0.31);
	float strip = exp(-abs(v.x + 0.24 * ray.z + 0.32 * sin(0.81 * t)) * 12.6);
	float opening = smoothstep(0.43, 0.95, v.y + 0.41 * cos(t * 0.94));
	float cut = exp(-abs(v.y - v.x + 0.17 * ray.z - 0.25 * cos(t * 0.91)) * 14.5);
	return 0.051 + strip + 0.51 * opening + cut * 0.91;
}

vec3 crown_cut(vec2 uv, vec2 size) {
	float t = signal_time;
	float ink = plate_at(uv, 4.4);
	vec2 p = (uv - 0.5) * 1.57;
	float distance_to_face;
	float next_hit;
	vec3 facet = normalize(crown_planes(vec3(p, -0.10), vec3(0.0, 0.0, 1.0), distance_to_face, next_hit));
	float pixel = 1.57 / min(size.x, size.y);
	float edge = exp(-abs(next_hit - distance_to_face) / (0.0014 + 0.53 * pixel));
	vec3 pos = vec3(p, distance_to_face - 0.10);
	vec3 eye = normalize(vec3(0.11 * sin(0.43 * t) + 0.35 * p.x, 0.109 * cos(0.471 * t) + 0.35 * p.y, -1.0));
	vec3 path = refract(eye, facet, 0.568);
	vec3 sky = reflect(eye, facet);
	float polish = jewel_light(sky, t) + 0.28 * plate_at(uv + 0.076 * sky.xy, 4.6);
	float stripe = dot(sky, normalize(vec3(0.8, -0.53, -0.4))) + 0.21 * sin(0.78 * t);
	float fire = 0.0;
	float flash = 0.0;
	vec3 flux = vec3(1.0 + 0.27 * ink);
	vec3 ruby = vec3(0.012, 0.001, 0.025);
	for (int i = 0; i < 5; i++) {
		pos += 0.0001 * path;
		float reach = 100.0;
		next_hit = 100.0;
		vec3 plane = vec3(0.0);
		// Skip planes facing away even at their steepest slope.
		if (path.z > -0.68) plane = crown_planes(pos, path, reach, next_hit);
		if (path.z < 0.72) {
			facet_planes(pos, path, vec3(0.91, 0.0, -1.0), 1.06, reach, plane, next_hit);
			facet_planes(pos, path, vec3(0.66, 0.66, -1.0), 1.165, reach, plane, next_hit);
			facet_planes(pos, path, vec3(0.93, 0.348, -1.0), 1.145, reach, plane, next_hit);
			facet_planes(pos, path, vec3(0.93, -0.348, -1.0), 1.145, reach, plane, next_hit);
			facet_planes(pos, path, vec3(0.545, 0.545, -1.0), 0.966, reach, plane, next_hit);
			facet_planes(pos, path, vec3(0.727, 0.234, -1.0), 0.944, reach, plane, next_hit);
			facet_planes(pos, path, vec3(0.727, -0.234, -1.0), 0.944, reach, plane, next_hit);
		}
		if (reach >= 100.0) break;
		vec3 normal = normalize(plane);
		pos += reach * path;
		float incidence = dot(path, normal);
		float exitance = 0.085 + 0.79 * smoothstep(0.69, 0.94, incidence);
		vec3 branch = normal * (2.13 * incidence) - 1.21 * path + pos * 1.06;
		float reflection = jewel_light(branch, t);
		// A narrow footprint can straddle two faces. Its common edge
		// replaces the two incompatible reflection paths in that limit.
		float gap = abs(next_hit - reach);
		float span = (0.0039 + 1.37 * pixel) * (1.0 + 0.54 * float(i));
		float coverage = smoothstep(0.0, span, gap);
		float cut = exp(-gap * 114.0);
		float glint = dot(branch, vec3(0.25, 0.91, -0.55)) - 0.37 * cos(0.87 * t);
		flash += coverage * flux.r * exp(-abs(glint) * 22.0) * (0.3 + exitance);
		fire += flux.r * cut * (0.29 + 0.70 * reflection * coverage);
		ruby += flux * vec3(0.49, 0.14, 0.13) * (1.0 - coverage);
		flux *= coverage;
		flux *= exp(-reach * vec3(0.36, 1.68, 1.04));
		ruby += flux * (0.039 + 3.48 * reflection * reflection) * exitance;
		path = reflect(path, normal);
		flux *= 1.0 - 0.81 * exitance;
	}
	vec3 color = ruby * vec3(1.21, 0.55, 0.72) + polish * vec3(0.18, 0.019, 0.047);
	color += smoothstep(0.97, 1.43, polish) * vec3(0.64, 0.59, 0.54);
	color += vec3(0.96, 0.29, 0.26) * fire + vec3(1.0, 0.64, 0.51) * edge * (0.25 + polish);
	color += vec3(0.54, 0.36, 0.77) * flash + vec3(0.8, 0.77, 0.57) * exp(-abs(stripe - 0.48) * 71.0);
	color += vec3(0.08, 0.022, 0.26) * exp(-abs(stripe + 0.67) * 6.4);
	return color + stock(vec3(0.27, 0.31, 0.42), vec3(-0.36, -0.23, -0.24)) * ink;
}

vec2 film_flow(vec2 v) {
	float tide = 0.61 * sin(0.74 * signal_time + 1.4 * v.x - 2.3 * v.y);
	float shear = cos(1.3 * v.x + 0.55 * v.y - 0.69 * signal_time);
	return vec2(tide, shear);
}

// Backtrace through counter-flowing layers of the film. The broad drain
// sets the optical thickness, while each smaller eddy stretches the very
// same film into fine borders. No independent texture layer is translated.
vec3 thin_film(vec2 uv, vec2 size) {
	float t = signal_time;
	vec2 p = (uv - 0.5) * size / 194.0;
	float soak = plate_at(uv, 4.8);
	vec2 v = turn(p, -0.64);
	vec2 flow = film_flow(v);
	float tide = flow.x;
	float shear = flow.y;
	v += vec2(0.40 * tide, 0.32 * shear);
	float eddy = 1.52;
	float phase = 0.151 * t;
	for (int i = 0; i < 7; i++) {
		float k = float(i);
		v.x += eddy * 0.56 * sin(v.y * (1.74 / eddy) + phase + k * 2.5);
		v.y -= eddy * 0.54 * cos(v.x * (1.78 / eddy) - 0.91 * phase + k * 1.94);
		v = turn(v, 1.17);
		eddy *= 0.588;
		phase = 0.32 * sin(0.39 * t + k * 1.3) - 0.19 * phase;
	}
	float basin = 0.51 + 0.31 * sin(0.76 * v.x + 0.32 * v.y + 0.67 * shear + 0.163 * t);
	basin += 0.17 * sin(1.59 * v.y - 0.177 * t) + 0.085 * tide;
	float path = 0.026 + 1.29 * smoothstep(0.107, 1.165, basin + 0.111 * soak);
	vec3 phase_rgb = 6.283185 * path / vec3(0.633, 0.542, 0.471);
	// The integral over each finite wavelength band damps the contrast
	// of the higher orders. Also integrate over the projected pixel.
	vec3 bandwidth = 0.063 * phase_rgb;
	float footprint = length(vec2(dFdx(path), dFdy(path))) * pattern_scale;
	vec3 coherence = exp(-0.5 * bandwidth * bandwidth - 9.0 * footprint * footprint);
	vec3 film = 0.5 - 0.5 * cos(phase_rgb) * coherence;
	float pearl = 0.5 + 0.5 * sin(1.3 * p.x - 1.9 * p.y + 1.03 * tide + 0.39 * t);
	vec3 reflection = mix(film * film, film, 0.47);
	float exposure_mask = 0.69 + 0.411 * pearl + 0.155 * shear;
	vec3 polar = vec3(1.06, 0.97, 1.13) * reflection;
	polar += vec3(film.g, film.b, film.r) * 0.104;
	// A film approaching destructive interference turns almost black.
	float lip = exp(-abs(path - 0.158) * 28.0);
	float lamellae = 0.5 + 0.5 * sin(98.0 * path) * exp(-560.0 * footprint * footprint);
	float ridge = smoothstep(0.003, 0.044, footprint) * (0.41 + 0.45 * lamellae);
	vec3 veil = polar * exposure_mask + vec3(0.165, 0.18, 0.218) * ridge;
	veil = mix(veil, vec3(1.0, 0.97, 0.84), lip * 0.34);
	vec3 night = vec3(0.009, 0.018, 0.042) + veil;
	vec3 day = vec3(0.787, 0.84, 0.975) - vec3(0.69, 0.83, 0.71) * veil.gbr + 0.28 * veil;
	return stock(night, day) + stock(vec3(0.33, 0.26, 0.41), vec3(-0.36, -0.31, -0.32)) * soak;
}

// Project a folded curtain onto the screen. Its lower boundary is
// sharp, but its light decays over a long column above it. The three
// colour channels have different emission profiles along that column.
vec3 aurora_sheet(vec2 p, float t, float offset) {
	float drift = 0.42 * t + 0.28 * sin(0.63 * t + offset);
	float x = p.x * (1.0 - 0.29 * p.y) + 0.21 * p.y + offset;
	float sway = sin(3.8 * x + 0.19 * t + 1.14 * cos(1.91 * x - 0.49 * t));
	float fan = x + 0.07 * sin(4.9 * x + drift) + 0.019 * sway;
	float rib = value_noise(vec2(fan * 197.0, 0.54 * t));
	float threads = value_noise(vec2(fan * 462.0 + 1.54 * sway, 0.46 * t));
	float u = fan + 0.264 * sin(2.1 * x - 5.06 * p.y + drift) + 0.044 * cos(7.21 * x + 2.48 * p.y - 0.51 * t);
	float fold = sin(7.4 * u + 1.32 * sin(4.86 * u + drift) + drift);
	float fringe = 0.013 * sin(29.0 * u - 1.38 * drift) + 0.003 * sin(67.0 * u - 0.84 * t);
	float height = -p.y + 0.176 * sway + 0.11 * fold + fringe;
	float horizon = smoothstep(-0.018, 0.048, height);
	float tail = exp(-4.61 * abs(height));
	float beam = horizon * tail;
	float streaks = (0.57 + 0.57 * rib + 0.24 * threads) * (0.92 + 0.32 * fold);
	float curtain = (0.12 * tail + beam) * streaks;
	vec3 glow = mix(vec3(0.025, 1.24, 0.58), vec3(0.014, 0.79, 1.11), smoothstep(0.019, 0.24, height));
	glow = mix(glow, vec3(0.676, 0.099, 1.23), smoothstep(0.14, 0.41, height));
	glow += vec3(0.34, 0.63, 0.39) * exp(-abs(height - 0.023) * 64.0);
	return curtain * glow;
}

vec2 aurora_current(vec2 p) {
	return vec2(cos(4.5 * p.y + 0.79 * signal_time), sin(4.91 * p.x + 0.64 * signal_time - 1.31 * p.y));
}

vec3 aurora_veil(vec2 uv, vec2 size) {
	float t = signal_time;
	float ink = plate_at(uv, 4.7);
	vec2 p = (uv - 0.5) * vec2(max(1.07, size.x / size.y), 1.0);
	float a = aurora_current(p).y;
	p.y += 0.018 * ink * a;
	vec3 front = aurora_sheet(p - vec2(0.0, 0.12), t, 0.0);
	vec3 back = aurora_sheet(p * vec2(-0.84, 1.19) + vec2(0.17, 0.148), 0.81 * t, 1.45);
	vec3 lower = aurora_sheet(p * vec2(1.3, 1.15) - vec2(0.16, 0.461), 0.93 * t, -2.1);
	vec3 light = 1.57 * front + vec3(0.32, 0.42, 0.78) * back.brg + vec3(0.38, 0.19, 0.74) * lower.grg;
	float calm = smoothstep(-0.58, 0.42, p.y + 0.17 * a);
	vec3 sky = mix(vec3(0.032, 0.026, 0.176), vec3(0.015, 0.027, 0.145), calm);
	vec3 glow = 1.0 - exp(-light * (1.0 + 0.32 * ink));
	vec3 night = sky + glow * vec3(0.95, 1.09, 0.98);
	vec3 day = vec3(0.91, 0.88, 1.0) - glow.gbr * vec3(0.85, 0.71, 0.32) + glow * vec3(0.106, 0.145, 0.056);
	return stock(night, day) + stock(vec3(0.3, 0.37, 0.42), vec3(-0.32, -0.42, -0.39)) * ink;
}
