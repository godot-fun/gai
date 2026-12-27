// A river of stars behind the painted peaks. The long, tilted cloud resolves
// into a turning spiral as the two trigram rings separate.
float star_dust(vec2 p, float pitch, float density, float time) {
	vec2 tile = p / pitch;
	vec2 cell = floor(tile);
	vec3 grain = star_cell(cell);
	float id = grain.x;
	vec2 offset = grain.yz;
	vec2 point = (fract(tile) - mix(vec2(0.15), vec2(0.85), offset)) * pitch;
	float twinkle = 0.72 + 0.28 * sin(id * 78.0 + time * (0.8 + offset.y));
	float star = exp(-dot(point, point) * mix(2.2, 0.44, id));
	if (id > 0.965 && pitch > 20.0) {
		vec2 rays = abs(point);
		star += 0.65 * exp(-min(rays.x, rays.y) * 2.1 - max(rays.x, rays.y) * 0.34);
		star += 0.25 * exp(-dot(point, point) * 0.065);
	}
	return smoothstep(1.0 - density, 1.0, id) * star * twinkle;
}


vec4 heavens(vec4 base, vec2 uv, float clearance, vec3 gold) {
	float night = dome * (1.0 - 0.82 * closing);
	vec2 p = (uv - vec2(0.5)) * viewport_size / min(viewport_size.x, viewport_size.y);
	float radius = length(p);
	float t = scroll_time;
	float drift = 0.025 * sin(0.23 * t);
	vec2 river = vec2(p.x, p.y + 0.32 + 0.19 * p.x + 0.054 * sin(p.x * 6.0 + t * 0.15) + drift);
	float lane = river.y;
	if (night > 0.0) {
		float a = radius * 4.7 - t * 0.135;
		lane = mix(lane, dot(p, vec2(cos(a), sin(a))) - 0.045, night);
	}
	float upper = 1.0 - smoothstep(0.1, 0.50, uv.y);
	float sphere = smoothstep(0.125, 0.255, radius) * (1.0 - smoothstep(0.48, 0.85, radius));
	float gate = mix(upper, max(upper * 0.75, sphere), night);
	float mist = 0.0;
	float flecks = 0.0;
	if (abs(lane) < 0.26) {
		vec2 w = p * vec2(4.8, 8.4) + vec2(t * 0.033, -t * 0.019);
		float folds = cloud_noise(w) + 0.55 * cloud_noise(w * 2.8 + 4.4);
		float dust = cloud_noise(w * 7.1 + folds * 1.4);
		float gap = abs(lane + (folds - 0.8) * 0.104);
		float ribbon = exp(-gap * 17.0) * (1.0 - smoothstep(0.15, 0.26, abs(lane)));
		mist = ribbon * smoothstep(0.3, 1.47, folds + dust * 0.24);
		flecks = star_dust(uv * viewport_size + vec2(t * 0.95, t * 0.41), 9.0, 0.78, t) * ribbon;
	}
	float stars = star_dust(uv * viewport_size, 31.0, 0.62, t);
	gate *= clearance * (1.0 - opacity * 0.78);
	gate *= 1.0 - 0.74 * dial_reveal * (1.0 - dome) * (1.0 - smoothstep(0.39, 0.50, radius));
	vec3 lapis = mix(vec3(0.15, 0.35, 0.48), vec3(0.22, 0.55, 0.81), dark_theme);
	base = wash(base, lapis, mist * gate * mix(0.18, 0.54, night));
	base = wash(base, mix(lapis, gold, 0.83), gate * (stars * 0.9 + flecks * (0.64 + night)));
	return base;
}


// The lamp light follows the bevels of a thin, fluted instrument. Signed
// radial distances are measured in short-side units, independent of aspect.
float hairline(float distance_to_line, float pixel) {
	return 1.0 - smoothstep(0.0, pixel * 1.35, abs(distance_to_line));
}


vec4 astrolabe(vec4 base, vec2 uv) {
	float side = min(viewport_size.x, viewport_size.y);
	vec2 p = (uv - vec2(0.5)) * viewport_size / side;
	float r = length(p);
	vec2 axis = p / max(0.0001, r);
	float t = scroll_time;
	float angle = atan(axis.y, axis.x + 0.00001);
	float azimuth = fract(angle / TAU + 0.25);
	float reveal = smoothstep(azimuth * 0.9, azimuth * 0.9 + 0.1, dial_reveal);
	float px = 1.0 / side;
	float fade = reveal * (1.0 - 0.81 * closing);
	float detail = smoothstep(260.0, 680.0, side);
	float metallic = pow(abs(dot(axis, vec2(cos(0.26 * t), sin(0.26 * t)))), 8.0);
	vec3 gilt = mix(vec3(0.56, 0.29, 0.09), vec3(0.97, 0.68, 0.30), dark_theme);
	vec3 shine = mix(vec3(0.82, 0.54, 0.17), vec3(1.0, 0.94, 0.7), dark_theme);
	vec3 copper = mix(gilt, shine, metallic);
	vec3 jade = mix(vec3(0.09, 0.32, 0.36), vec3(0.21, 0.72, 0.75), dark_theme);
	jade = mix(jade, mix(accent_color.rgb, incoming_color.rgb, smoothstep(0.14, 0.86, crossing)), opacity * 0.74);
	float focus = smoothstep(0.927, 1.0, dot(axis, active_axis)) * opacity;
	float radial_light = exp(-abs(r - 0.34) * 15.0);
	float halo = exp(-abs(r - 0.438) * 48.0);
	float core = exp(-abs(r - 0.214) * 53.0);
	base = wash(base, jade, fade * (0.18 * halo + 0.14 * core + 0.24 * focus * radial_light) * (1.0 - dome * 0.58));
	// A pair of counterposed ink currents inherits the two koi's orbit. Their
	// brightness falls to zero before the next character has been written.
	if (currents > 0.0 && r < 0.21) {
		float spin = t * 1.87;
		vec2 axis_a = vec2(cos(spin), sin(spin));
		float orbit = 0.07 + 0.014 * sin(t * 3.5);
		float offset = r - orbit;
		float phi = angle - spin + offset * 24.0;
		float st = sin(phi) * max(r, 0.036);
		float twist = 0.005 * sin(3.0 * phi + t) * smoothstep(0.0, 0.04, abs(offset));
		float cloud = exp(-abs(st + twist) * 73.0);
		float wire = hairline(st + twist, px) + 0.46 * hairline(st * 0.72 + twist - 0.007, px);
		float haze = exp(-abs(st - twist) * 40.0) * (0.5 + 0.5 * cos(st * 810.0 + 3.0 * phi));
		float body = (0.47 * cloud + 0.49 * wire + 0.29 * haze * detail) * smoothstep(-0.024, 0.012, offset);
		float dist = min(length(p - axis_a * orbit), length(p + axis_a * orbit));
		float eyes = exp(-dist * 96.0) + 1.0 - smoothstep(0.002, 0.006 + px, dist);
		float pressure = 1.0 - smoothstep(orbit + 0.012, 0.202, r);
		vec3 color = mix(jade, shine, smoothstep(-0.38, 0.38, cos(phi)));
		base = wash(base, color, currents * pressure * (body + eyes));
	}
	if (r > 0.2 && r < 0.49) {
		// Eight scallops between the inscribed and circumscribed rings.
		float petal = cos(angle * 8.0);
		float fold = mix(0.249, 0.302, 0.5 + 0.5 * petal);
		float arch = hairline(r - fold, px) + 0.56 * hairline(r - fold - 0.006, px);
		float inner = r - wheel_radii.x;
		float outer = r - wheel_radii.y;
		float rail = hairline(inner, px) + 0.62 * hairline(inner - 0.004, px) * (1.0 - dome);
		float rim = hairline(outer, px * 1.28) + 0.46 * hairline(outer - 0.004, px);
		float facets = smoothstep(0.003, 0.006, inner) * (1.0 - smoothstep(0.011, 0.018, inner));
		float teeth = smoothstep(0.68, 0.92, cos(angle * 128.0)) * facets;
		float lattice = (arch * 0.29 + teeth * 0.61) * (1.0 - dome) * detail;
		base = wash(base, copper, (lattice + rail * 0.5 + rim * 0.84) * fade * (0.58 + 0.42 * metallic));
		float silk = exp(-abs(outer) * 130.0) + 0.67 * exp(-abs(inner) * 126.0);
		base = wash(base, shine, silk * fade * (0.072 + 0.28 * metallic + 0.24 * focus));
	}
	if (sweep > 0.0) {
		// Use the very same direction as the handle, including its deceleration.
		float facing = max(0.0, dot(axis, bearing));
		float cross_track = axis.x * bearing.y - axis.y * bearing.x;
		float beam = pow(facing, 94.0) * smoothstep(0.155, 0.395, r) * (1.0 - smoothstep(0.43, 0.48, r));
		float trail = exp(-max(cross_track, 0.0) * 6.0) * smoothstep(-0.012, 0.018, cross_track);
		trail *= facing * exp(-abs(r - 0.388) * 92.0);
		base = wash(base, shine, (beam * 0.41 + trail * 0.49) * sweep);
	}
	return base;
}
