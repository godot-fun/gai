// The same ribbon follows the window perimeter when the image lifts and
// when the last outward wave reaches it. It never warps the actual UI.
vec3 frame_echo(vec2 uv, vec3 color) {
	float arrival = 1.0 - smoothstep(0.16, 0.49, timing.x);
	float restore = smoothstep(0.856, 0.926, motion.w) * (1.0 - smoothstep(0.933, 1.0, motion.w));
	float gain = max(arrival, restore);
	if (gain < 0.001) {
		return color;
	}
	vec2 margin = min(uv, 1.0 - uv) * extent;
	float d = min(margin.x, margin.y);
	float a = atan(uv.y - 0.5, uv.x - 0.49999);
	float t = min(1.0, timing.x * 4.1) - restore * 0.38;
	float sweep = 0.43 + 0.57 * sq(cos(a - 4.4 * t));
	float line_px = 1.5 + 1.5 * sin(PI * t);
	float light = line(d - line_px, 0.83) + 0.29 * exp2(-0.112 * d);
	light += 0.31 * line(d - 3.0 * line_px, 0.35);
	// A small prismatic double image appears only along the perimeter.
	// The original text and hovered controls are restored by free_space.
	if (arrival > 0.0 && d < 42.0) {
		vec2 split = (uv - 0.5) * (5.4 + 3.5 * sweep) / extent;
		vec3 fringe = vec3(textureLod(ui, uv + split, 0.0).r, color.g, textureLod(ui, uv - split, 0.0).b);
		color = mix(color, fringe, arrival * sweep * (1.0 - smoothstep(0.0, 42.0, d)));
	}
	vec3 hue = spectrum(a - t, 0.0);
	return color + (night ? hue : hue - vec3(1.0)) * light * gain * sweep;
}

struct Brilliant {
	float front;
	float second;
	float back;
	vec3 normal;
	vec3 exit_normal;
};

// A convex gem bounded by two crowns, a girdle and a flat table. Clip one
// orthographic ray against its faces, retaining the entry and exit facets.
void clip_facet(inout Brilliant stone, vec3 o, vec3 ray, vec3 normal, float limit) {
	float axis = dot(ray, normal);
	float z = (limit - dot(o, normal)) / (axis < 0.0 ? min(axis, -0.00001) : max(axis, 0.00001));
	if (axis > 0.0) {
		if (z < stone.front) {
			stone.second = stone.front;
			stone.front = z;
			stone.normal = normal;
		} else {
			stone.second = min(stone.second, z);
		}
	} else if (z > stone.back) {
		stone.back = z;
		stone.exit_normal = normal;
	}
}

Brilliant intersect_brilliant(vec3 o, vec3 ray) {
	Brilliant stone = Brilliant(99.0, 99.0, -99.0, vec3(0.0, 0.0, 1.0), vec3(0.0, 0.0, -1.0));
	clip_facet(stone, o, ray, vec3(0.0, -1.0, 0.0), 0.68);
	for (int i = 0; i < 8; i++) {
		float a = float(i) * PI * 0.25;
		vec3 rim = vec3(cos(a), 0.0, sin(a));
		vec3 edge = vec3(cos(a + 0.392699), 0.0, sin(a + 0.392699));
		clip_facet(stone, o, ray, rim, 0.934);
		clip_facet(stone, o, ray, rim + vec3(0.0, -0.74, 0.0), 1.0);
		clip_facet(stone, o, ray, edge + vec3(0.0, 0.84, 0.0), 1.022);
	}
	return stone;
}

vec3 gemstone(vec3 under, vec2 p, vec2 screen, float size) {
	float spin = phase * 0.29 + 6.1 * motion.w;
	float tilt = 0.39 + 0.35 * cos(6.9 * motion.w);
	float bank = 0.28 + 0.66 * sin(8.3 * motion.w);
	float u = cos(spin);
	float v = sin(spin);
	float s = sin(tilt);
	float c = cos(tilt);
	vec3 x = vec3(u, 0.0, v);
	vec3 y = vec3(v * s, c, -u * s);
	vec3 ray = cross(x, y);
	vec2 q = p / size;
	vec2 pt = mat2(vec2(cos(bank), sin(bank)), vec2(-sin(bank), cos(bank))) * q;
	vec3 o = x * pt.x + y * pt.y;
	Brilliant stone = intersect_brilliant(o, ray);
	float depth = stone.front - stone.back;
	if (depth <= 0.0) {
		return under;
	}
	vec3 n = normalize(stone.normal);
	vec3 surface = o + ray * stone.front;
	vec3 inside = refract(-ray, n, 1.0 / 1.58);
	Brilliant exit_hit = intersect_brilliant(surface - n * 0.0002, inside);
	vec3 rear = normalize(exit_hit.normal);
	vec3 transmitted = refract(inside, -rear, 1.58);
	bool internal = dot(transmitted, transmitted) < 0.01;
	vec3 inner_ray = internal ? reflect(inside, rear) : transmitted;
	float inner_seam = exp2(-size * 0.38 * (exit_hit.second - exit_hit.front));
	if (internal && timing.w > 0.42) {
		// Trace one internal reflection to the next cut before sampling the
		// room, so the facets reveal each other as the gem turns.
		vec3 start = surface + inside * exit_hit.front - 0.0004 * rear;
		Brilliant bounce = intersect_brilliant(start, inner_ray);
		vec3 wall = normalize(bounce.normal);
		vec3 beyond = refract(inner_ray, -wall, 1.58);
		inner_ray = dot(beyond, beyond) > 0.01 ? beyond : reflect(inner_ray, wall);
		inner_seam += 0.48 * exp2(-size * 0.32 * (bounce.second - bounce.front));
	}
	vec2 slope = vec2(dot(n, x), dot(n, y));
	vec2 exit_slope = vec2(dot(rear, x), dot(rear, y));
	vec2 sample_ray = vec2(dot(inner_ray, x), dot(inner_ray, y));
	vec2 path = 0.54 * slope - 0.39 * exit_slope + 0.9 * sample_ray;
	vec2 sample_uv = clamp(screen + 0.094 * path, 0.0, 1.0);
	vec3 image = textureLod(ui, sample_uv, 1.45).rgb;
	image.rb = vec2(textureLod(ui, sample_uv + 0.011 * path, 1.2).r, textureLod(ui, sample_uv - 0.011 * path, 1.2).b);
	float cut = dot(rear, surface) * 2.6 + dot(n, ray) * 4.4 + 0.33 * dot(y, inner_ray);
	float split = abs(fract(cut) - 0.5);
	float facet = clamp(0.56 + 0.30 * dot(n, normalize(vec3(0.75, -0.64, 0.45))) + 0.23 * cos(5.8 * cut), 0.0, 1.0);
	vec3 hue = spectrum(atan(slope.y, slope.x + 0.0001) + 0.47 * cut, 1.0);
	float seam = exp2(-0.66 * (stone.second - stone.front) * size);
	float outline = exp2(-depth * size * 0.22);
	float spark = pow(max(0.0, dot(n, normalize(ray - 0.58 * y + 0.71 * x))), 21.0);
	float reflected = 0.5 + 0.5 * dot(inner_ray, normalize(x * 0.43 - y * 0.63 + ray));
	vec3 bounce_color = spectrum(atan(sample_ray.y, sample_ray.x + 0.0001) + 0.51 * cut, 0.72);
	vec3 body = mix(image * 0.42, hue, 0.28 + 0.55 * facet);
	body *= (0.18 + 0.79 * facet) * (internal ? 0.78 : 0.94);
	body += bounce_color * (0.36 * sq(reflected) + 0.43 * inner_seam);
	body += mix(bounce_color, vec3(1.0), 0.58) * 0.62 * exp2(-sq((reflected - 0.84 + 0.06 * dot(q, sample_ray)) * 19.0));
	body += mix(hue, vec3(1.0), 0.56) * (0.065 + 0.66 * seam + 0.84 * outline + 0.90 * spark);
	body += hue * exp2(-15.0 * split) * 0.42;
	body += mix(aqua.rgb, vec3(1.0), 0.79) * exp2(-6.35 * dot(q, q)) * (0.46 + 0.29 * sin(cut * 2.7));
	return mix(under, body, smoothstep(0.0, 1.1, depth * size));
}

vec3 convergence(vec3 color, vec2 p, vec2 screen, float amount) {
	float span = min(extent.x, extent.y);
	float scale = clamp(span / 900.0, 0.72, 2.5);
	float c = motion.w;
	float r = length(p);
	float concentrate = brilliance(c);
	float jewel = gem_radius(c);
	float glow = concentrate * (1.0 - smoothstep(0.70, 0.775, c));
	float pulse = smoothstep(0.788, 0.813, c) * (1.0 - smoothstep(0.822, 0.945, c));
	vec2 q = p / scale;
	vec3 prism = mix(aqua.rgb, indigo.rgb, smoothstep(-72.0, 72.0, q.x));
	color += (night ? prism : prism - vec3(1.0)) * glow * 0.46 * exp2(-r * 1.18 / max(jewel, 0.005 * span));
	if (jewel > 0.7 && r < jewel * 1.36) {
		int samples = timing.w > 0.61 ? 4 : 1;
		vec3 sum = vec3(0.0);
		for (int k = 0; k < samples; k++) {
			vec2 offset = vec2(0.0);
			if (samples > 1) {
				float phi = 0.45 + float(k) * PI * 0.5;
				offset = vec2(cos(phi), sin(phi)) * 0.39;
			}
			sum += gemstone(color, p + offset, screen + offset / extent, jewel);
		}
		color = sum / float(samples);
	}
	float vertical = exp2(-abs(q.x + q.y * 0.23) * 1.36 - abs(q.y) * 0.063);
	float horizontal = exp2(-abs(q.y) * 0.97 - abs(q.x) * 0.014);
	float rays = horizontal + vertical * 0.60;
	float core = 0.79 * exp2(-r * 26.0 / max(radius, 1.0)) + 0.24 * rays;
	float bloom = exp2(-length(q) * 0.048);
	float pin = 3.1 * exp2(-r * 1.03) * smoothstep(0.73, 0.761, c) * (1.0 - smoothstep(0.797, 0.864, c));
	float flare = pulse * (1.26 * rays + 0.92 * bloom) + pin;
	if (night) {
		color += mix(aqua.rgb, vec3(1.0), 0.65) * core * amount * (1.0 - concentrate);
		color += mix(prism, vec3(1.0), 0.39 + 0.56 * bloom) * flare;
	} else {
		color += vec3(core * amount * (1.0 - concentrate));
		color = mix(color, prism * 0.57, min(0.96, flare * 0.88));
		color += vec3(pulse * exp2(-0.33 * length(q)) * 1.56);
	}
	// One expanding wave. Its leading edge splits into two thin colors.
	if (c > 0.793) {
		float t = clamp((c - 0.793) / 0.207, 0.0, 1.0);
		float offset = (r - span * 0.92 * (1.0 - sq(1.0 - t))) / scale;
		float envelope = smoothstep(0.0, 0.061, t) * (1.0 - smoothstep(0.14, 0.94, t));
		float crest = line(offset, 0.66) + 0.23 * exp2(-abs(offset) * 0.104);
		float ghost = line(offset + 2.3 + 4.5 * t, 0.61) * 0.37;
		vec3 arc = spectrum(atan(p.y, p.x + 0.0001), 2.0);
		vec3 light = mix(arc, vec3(1.0), 0.43) * crest + amber.rgb * ghost;
		color += (night ? light : light - vec3(1.17 * (crest + ghost))) * envelope * 0.62;
	}
	return color;
}
