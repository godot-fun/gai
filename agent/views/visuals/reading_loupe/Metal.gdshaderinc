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
	vec3 image = studio(ray, origin, blur).rgb;
	float grazing = 1.0 - clamp(dot(normal, view_dir), 0.0, 1.0);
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

// Feed rates are in micrometres on a nominal 2.6 mm wide annulus.
// Below a pixel they contribute to the satin lobe, not moving stripes.
float cut_feed(float t, float angle, float feather, float microns, float arcs) {
	float count = 2600.0 / microns;
	float weight = 1.0 - smoothstep(0.26, 0.87, feather * count);
	if (weight <= 0.0) {
		return 0.0;
	}
	return weight * tool_marks(t * count, angle, arcs);
}

// Surface slope, local roughness and the very slight burnish left by
// the tool. Integrate short scratches before the angular seam wraps.
vec3 lathe(float t, float angle, float feather) {
	float wobble = 0.0011 * sin(3.0 * angle) + 0.0006 * sin(8.0 * angle);
	float feed = t + wobble;
	float burnish = tool_marks(feed * 4.7, angle, 17.0);
	float broad = cut_feed(feed, angle, feather, 168.0, 47.0);
	float satin = cut_feed(feed, angle, feather, 73.0, 115.0);
	float silk = cut_feed(feed, angle, feather, 34.0, 321.0);
	float fine = cut_feed(feed, angle, feather, 16.0, 537.0);
	float line = sin(feed * 66.0 + 0.35 * sin(angle * 7.0)) * (1.0 - smoothstep(0.016, 0.043, feather));
	float radial = 0.036 * broad + 0.069 * satin + 0.089 * silk + 0.086 * fine;
	float rough = 0.021 * burnish + 0.101 * broad + 0.223 * satin + 0.239 * silk + 0.21 * fine;
	float patina = 0.025 * burnish + 0.025 * line + 0.063 * broad + 0.078 * satin + 0.12 * silk;
	return vec3(radial + 0.009 * line, rough, patina);
}

// A slightly dished turned metal track. The reflection follows the
// lamp as the barrel leans. Only the machining travels with the dial.
vec3 turned_dial(vec3 v, vec2 radial, float nz, float t, float angle, float feather,
		vec3 origin, vec3 bounce, float seal) {
	vec3 grain = lathe(t, angle, feather);
	float slope = 0.184 * (t - 0.505) + grain.x;
	vec3 tangent = to_room(vec3(-radial.y, radial.x, 0.0), nz);
	vec3 normal = to_room(normalize(vec3(radial * slope, 1.0)), nz);
	vec2 alpha = vec2(0.022, 0.308) * (1.0 + grain.y);
	vec3 spec = brushed_power(v, tangent, normal, origin, alpha);
	vec3 alloy = light_theme ? vec3(0.319, 0.343, 0.36) : vec3(0.008, 0.012, 0.018);
	vec3 body = alloy + 0.042 * bounce + (light_theme ? 0.54 : 0.368) * spec;
	return expose(body * (1.0 + grain.z) * (1.0 - seal));
}
