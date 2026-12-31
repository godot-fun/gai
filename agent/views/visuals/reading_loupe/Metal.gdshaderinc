// Anisotropic GGX for the satin tracks. Tangent follows the lathe cut,
// bitangent crosses it. The four source footprints broaden the highlights.
float brushed_specular(vec3 v, vec3 l, vec3 tangent, vec3 across, vec3 normal, vec2 alpha) {
	float nl = max(dot(normal, l), 0.0);
	float nv = max(dot(normal, v), 0.001);
	vec3 h = normalize(l + v);
	vec2 slopes = vec2(dot(tangent, h), dot(across, h)) / alpha;
	float nh = max(dot(normal, h), 0.0);
	float inv = nh * nh + dot(slopes, slopes);
	float d = 1.0 / max(0.00001, PI * alpha.x * alpha.y * inv * inv);
	vec2 vl = vec2(dot(v, tangent), dot(v, across)) * alpha;
	vec2 ll = vec2(dot(l, tangent), dot(l, across)) * alpha;
	float gv = sqrt(nv * nv + dot(vl, vl));
	float gl = sqrt(nl * nl + dot(ll, ll));
	return nl * d / max(0.0001, 2.0 * (nl * gv + nv * gl));
}

// An area-light approximation of the same sources that reflect in the
// lens and in the mirror facets. All directions are in the room frame.
vec3 brushed_power(vec3 v, vec3 tangent, vec3 normal, vec3 origin, vec2 roughness) {
	vec3 across = cross(tangent, normal);
	vec3 main_dir = normalize(lamp_point(KEY_PANEL) - origin);
	vec3 side_dir = normalize(lamp_point(SIDE_PANEL) - origin);
	vec3 warm_dir = normalize(lamp_point(WARM_PANEL) - origin);
	vec3 low_dir = normalize(strip_point() - origin);
	float key = brushed_specular(v, main_dir, tangent, across, normal, roughness + vec2(0.065, 0.051));
	float rim = brushed_specular(v, side_dir, tangent, across, normal, roughness + vec2(0.029, 0.057));
	float warm = brushed_specular(v, warm_dir, tangent, across, normal, roughness + vec2(0.07, 0.071));
	float low = brushed_specular(v, low_dir, tangent, across, normal, roughness + vec2(0.04, 0.032));
	return KEY_RGB * (0.86 * key + 0.37 * low) + RIM_RGB * (0.66 * rim) + CARD_RGB * (0.55 * warm);
}

// Mirror-polished cuts. Their normals point out of the dial or back
// towards the glass. Each facet sees a different piece of the same set.
vec3 polish(vec3 view_dir, vec3 normal, vec3 origin, vec3 substrate, float blur) {
	vec3 ray = reflect(-view_dir, normal);
	vec3 hit = studio_hit(ray, origin);
	vec3 image = studio(hit, blur).rgb;
	float grazing = 1.0 - max(0.0, dot(normal, view_dir));
	vec3 f = mix(substrate, vec3(0.97), pow(grazing, 5.0));
	return f * (image + vec3(0.012, 0.015, 0.018));
}

// Fine, broken striations in dial coordinates. Wrap the angular cell ID
// before hashing so even a scratch that crosses the seam remains attached.
float tool_marks(float radius, float angle, float cells) {
	vec2 p = vec2(radius, angle * (cells / TAU));
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec2 arc = mod(cell.yy + vec2(0.0, 1.0), cells);
	vec4 ids = vec4(cell.x) + vec4(0.0, 1.0, 0.0, 1.0) + arc.xxyy * 37.0;
	vec4 h = fract((ids + 0.37) * 0.12937);
	h = fract(h * h * (43.71 + h) * 13.3);
	vec2 pair = mix(h.xz, h.yw, f.x);
	return mix(pair.x, pair.y, f.y) * 2.0 - 1.0;
}

// Band-limit the feed marks in the object's radial coordinates. Every
// revolution is integral so the machining has no seam at six o'clock.
float lathe(float t, float angle, float feather) {
	float rings = sin(24.0 * t + 0.55 * sin(3.0 * angle));
	float fine = sin(51.0 * t + 0.30 * cos(7.0 * angle));
	float micro = cos(109.0 * t + 0.92 * sin(2.0 * angle));
	float satin = tool_marks(t * 16.0, angle, 56.0) * (1.0 - smoothstep(0.029, 0.048, feather));
	float polish = tool_marks(t * 38.0, angle, 111.0) * (1.0 - smoothstep(0.011, 0.022, feather));
	float silk = tool_marks(t * 78.0, angle, 343.0) * (1.0 - smoothstep(0.005, 0.012, feather));
	return 0.52 * satin + 0.52 * polish + 0.54 * silk + 0.18 * rings * (1.0 - smoothstep(0.046, 0.085, feather))
		+ 0.21 * fine * (1.0 - smoothstep(0.020, 0.039, feather))
		+ 0.19 * micro * (1.0 - smoothstep(0.009, 0.018, feather));
}
