// Intersect a camera ray with a rotating brilliant-cut crystal. The nearest
// two planes give the facet and its border. Entry and exit depth determine
// the displacement of the earlier view behind the glass.
struct Crystal {
	float near_z;
	float far_z;
	float second;
	vec3 normal;
};

Crystal facet(Crystal hit, vec3 ray, vec3 eye, vec3 n, float h) {
	float denom = dot(n, ray);
	float t = (h - dot(n, eye)) / (denom < 0.0 ? min(-0.00001, denom) : max(0.00001, denom));
	if (denom < 0.0) {
		if (t > hit.near_z) {
			hit.second = hit.near_z;
			hit.near_z = t;
			hit.normal = normalize(n);
		} else {
			hit.second = max(t, hit.second);
		}
	} else {
		hit.far_z = min(hit.far_z, t);
	}
	return hit;
}

vec3 glass_pendant(vec2 q, float t, float pixel, vec3 sky, float fade) {
	float n = 5.0 + mod(float(variant_id), 4.0);
	float angle = 0.777 * t + 6.13 * voyage.z;
	float pitch = -0.261 + 0.63 * sin(0.667 * t);
	float tilt = 0.436 * sin(0.517 * t + 1.1);
	vec3 eye = vec3(turn(tilt) * q, 3.7);
	vec3 ray = vec3(0.0, 0.0, -1.0);
	eye.yz = turn(pitch) * eye.yz;
	ray.yz = turn(pitch) * ray.yz;
	Crystal hit = Crystal(-100.0, 100.0, -100.0, vec3(0.0, 0.0, 1.0));
	for (int i = 0; i < 8; i++) {
		if (float(i) >= n) { break; }
		float azimuth = angle + TAU * float(i) / n;
		vec2 axis_xz = axis(azimuth);
		vec3 base = vec3(axis_xz.x, 0.0, axis_xz.y);
		hit = facet(hit, ray, eye, base + vec3(0.0, 0.694, 0.0), 0.777);
		hit = facet(hit, ray, eye, base - vec3(0.0, 0.713, 0.0), 0.761);
		vec2 band = axis(azimuth + PI / n);
		hit = facet(hit, ray, eye, vec3(band.x, 0.0, band.y), 0.639);
	}
	vec3 normal = hit.normal;
	normal.yz = turn(-pitch) * normal.yz;
	normal.xy = turn(-tilt) * normal.xy;
	float length_z = max(0.0, hit.far_z - hit.near_z);
	float inside = smoothstep(-pixel * 1.73, pixel * 1.73, hit.far_z - hit.near_z);
	float width = hit.near_z - hit.second;
	float line = exp(-abs(width) / max(0.019, 1.63 * pixel));
	float fresnel = pow(1.0 - abs(normal.z), 2.0);
	vec2 surface = q * 0.57 - (0.074 + length_z * 0.071) * normal.xy;
	vec3 memory = recall(surface);
	vec3 sun = normalize(vec3(cos(1.33 * t), -0.87, 0.51));
	float s = max(0.0, dot(normal, sun));
	float white = pow(max(0.0, dot(normal, normalize(sun + vec3(0.0, 0.0, 1.0)))), 27.0);
	vec3 pearl = vec3(1.0, 0.849, 0.58);
	vec3 hue = mix(jewel.rgb, air.rgb, 0.5 + 0.5 * normal.y);
	vec3 crystal = memory * (1.31 - fresnel) + hue * (0.11 + 0.317 * s + 0.61 * fresnel);
	crystal += mix(air.rgb, pearl, s) * line + pearl * white * 0.814;
	crystal += pearl * exp(-length_z * 16.4) * 0.69;
	sky = mix(sky, crystal, inside * fade);
	float rim = length(vec2(q.x, (q.y + 0.279 * q.x) * 4.37));
	float halo = exp(-abs(rim - 1.377) / max(0.021, pixel * 2.62));
	sky += pearl * halo * fade * (1.0 - inside * (1.0 - step(0.0, q.y + 0.279 * q.x)));
	sky += hue * 0.081 * exp(-abs(length(q) - 0.766) * 3.74) * fade;
	return sky;
}

vec3 crystal_window(vec3 sky, vec2 p, float t, float px) {
	float width = min(0.5 * extent.x - 0.213, 0.621);
	vec2 center = vec2(-width * mirror_x(), -0.154 + 0.109 * sin(1.073 * t));
	center.x += 0.051 * cos(0.67 * t);
	center.y -= 0.261 * smoothstep(1.1, 1.48, extent.y);
	float radius = (0.126 + 0.083 * sin(PI * voyage.y)) * (0.71 + 0.29 * echo_weight);
	vec2 q = (p - center) / radius;
	float fade = echo_weight * (1.0 - smoothstep(1.41, 1.68, length(q)));
	if (fade > 0.0) {
		sky = glass_pendant(q, t, px / radius, sky, fade);
	}
	return sky;
}
