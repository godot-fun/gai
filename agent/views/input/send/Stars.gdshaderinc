// A loose star returns to the visor. Three pairs of glints bounce off the rim.
vec4 falling_star(vec2 p, float aa) {
	float life = smoothstep(0.0, 0.12, star_time) * (1.0 - smoothstep(STAR_LAND - 0.04, STAR_FADE_END, star_time));
	vec2 q = rotation(0.28 * sin(star_time * 12.0)) * (p - star_position);
	float d = star_distance(q * vec2(1.05, 0.85));
	float size = (0.39 + 0.06 * sin(21.0 * star_time)) * life;
	float core = cover(d - size, aa);
	float glow = exp(-4.6 * length(q));
	float tail = 0.84 * cover(distance(p, star_tail.xy) - 0.081, aa);
	tail += 0.54 * cover(distance(p, star_tail.zw) - 0.052, aa);
	glow = max(glow, tail * smoothstep(0.12, 0.20, star_time));
	vec3 amber = light_theme ? vec3(0.98, 0.49, 0.04) : vec3(1.0, 0.75, 0.18);
	vec3 gold = mix(amber, vec3(1.0, 0.99, 0.79), cover(d - size * 0.53, aa));
	return vec4(gold * core + amber * glow * (1.0 - core), mix(glow, 1.0, core)) * life * pose.y;
}

vec4 crown(vec2 p, float aa) {
	float t = (star_time - STAR_LAND + 0.018) / 0.47;
	vec3 gold = light_theme ? vec3(1.0, 0.48, 0.04) : vec3(1.0, 0.73, 0.18);
	float body = 0.0;
	float shine = 0.0;
	float side_sign = sign(p.x);
	p.x = abs(p.x);
	for (int i = 0; i < 3; i++) {
		float k = float(i);
		float u = clamp((t - 0.06 * k - 0.029 * side_sign) / (1.0 - 0.1 * k), 0.0, 1.0);
		float show = smoothstep(0.0, 0.13, u) * (1.0 - smoothstep(0.44, 1.0, u));
		float v = 1.0 - (1.0 - u) * (1.0 - u);
		float width = i == 0 ? 1.61 : (i == 1 ? 0.72 : 1.94);
		float high = i == 0 ? 0.65 : (i == 1 ? 1.02 : 0.26);
		float arc = (high + 0.064 * side_sign) * 4.0 * u * (1.0 - u);
		vec2 dest = vec2(0.05 + (width + 0.095 * side_sign) * v, -0.87 - arc + (0.24 + 0.11 * k) * u);
		vec2 q = p - dest;
		float size = i == 0 ? 0.265 : (i == 1 ? 0.175 : 0.067);
		float twinkle = 0.78 + 0.22 * cos(15.0 * u + side_sign * 0.85 + 0.83 * k);
		float d = i == 2 ? length(q) : star_distance(rotation(0.16 - 0.55 * u) * q * vec2(1.05, 0.86));
		body += show * cover(d - size * twinkle * show, aa * 1.4);
		shine += show * twinkle * exp(-8.4 * length(q)) * (1.0 - 0.21 * k);
	}
	float opacity = min(1.0, body + 0.79 * shine);
	vec3 white = vec3(1.0, 0.99, 0.78);
	return vec4(mix(gold, white, min(1.0, shine * 1.25)), 1.0) * opacity * pose.y;
}

// Occasional constellations. The path is picked once for each launch.
float sky_link(vec2 p, vec2 a, vec2 b, float t, float aa) {
	float progress = smoothstep(0.0, 0.09, t);
	float d = side(p, a, mix(a, b, max(progress, 0.002)));
	return smoothstep(0.0, 0.05, t) * (0.76 * cover(d - 0.011, aa) + 0.25 * exp(-32.0 * d));
}

float sky_point(vec2 p, float t, float size, float aa) {
	float on = smoothstep(-0.065, 0.02, t);
	float s = 0.65 + 0.35 * cos(15.0 * t);
	float d = length(p);
	float star = cover(star_distance(p) - size * s * on, aa * 1.3);
	return on * (max(star, cover(d - 0.044, aa)) + (0.59 + 0.23 * s) * exp(-14.0 * d));
}

vec4 chart(vec2 p, float aa) {
	float t = (dissolve - 0.49) / 0.46;
	float strength = 0.85 * smoothstep(0.0, 0.13, t) * (1.0 - smoothstep(0.63, 0.99, t));
	float scale = min(2.78, exit_distance * 0.21);
	vec2 side_axis = vec2(-heading.y, heading.x);
	vec2 center = launch_pose.xy + heading * (exit_distance * 0.53 + 1.48 * t) - side_axis * (1.71 + 0.75 * t);
	vec2 q = rotation(launch_pose.z) * (p - center) / scale;
	aa /= scale;
	if (dot(q, q) > 1.44) {
		return vec4(0.0);
	}
	float loose = 0.28 * (1.0 - smoothstep(0.0, 0.25, t)) + 0.54 * smoothstep(0.72, 1.03, t);
	float links = 0.0;
	float stars = 0.0;
	float tip = 0.0;
	vec2 previous = vec2(0.0);
	for (int i = 0; i < star_count; i++) {
		vec2 node = star_path_points[i];
		// Each star moves outward again when the lines evaporate.
		node += loose * (node + 0.17 * sin(node.yx * 13.0));
		float start = 0.41 * float(i) / float(star_count);
		if (i == 0) {
			tip = sky_point(q - node, t - 0.07, 0.17, aa);
		} else {
			links = max(links, sky_link(q, previous, node, t - start, aa));
			stars = max(stars, sky_point(q - node, t - start - 0.055, 0.106, aa));
		}
		previous = node;
	}
	if (star_visor) {
		vec2 eye = vec2(abs(q.x) - 0.226, q.y - 0.046);
		stars = max(stars, cover(rounded_box(eye, vec2(0.049, 0.105), 0.049), aa) * smoothstep(0.30, 0.52, t));
	} else if (star_circle.z > 0.0) {
		float circle = abs(length(q - star_circle.xy) - star_circle.z);
		stars = max(stars, cover(circle - 0.036, aa) * smoothstep(0.30, 0.52, t));
	}
	links *= 1.0 - smoothstep(0.67, 0.87, t);
	vec3 star_hue = light_theme ? vec3(0.30, 0.19, 0.81) : vec3(0.93, 0.96, 1.0);
	vec3 line_hue = light_theme ? accent.rgb : vec3(0.53, 0.82, 1.0);
	vec3 gold = light_theme ? vec3(0.99, 0.47, 0.03) : vec3(1.0, 0.81, 0.35);
	gold = mix(gold, vec3(1.0, 0.98, 0.82), smoothstep(1.02, 1.60, tip));
	vec3 color = mix(mix(line_hue, star_hue, min(1.0, stars)), gold, min(1.0, tip));
	return vec4(color, 1.0) * min(1.0, links + stars + tip) * strength;
}
