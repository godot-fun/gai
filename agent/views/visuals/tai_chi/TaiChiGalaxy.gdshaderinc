// A tilted river of stars behind the compass. Work in units of the short
// side, with the same origin as the needle and its selected hexagram.
uniform float weaving;
uniform float spin;
uniform float impact_time;
uniform float ring_radius;
uniform vec2 focus_point;

vec2 orbit(vec2 v, float phi) {
	float c = cos(phi);
	float s = sin(phi);
	return vec2(v.x * c - v.y * s, v.y * c + v.x * s);
}


// Use a continuous Cartesian domain for the cloud. It can turn for several
// revolutions without a seam at the angular wrap of the spiral.
float cirrus(vec2 p) {
	float value = 0.0;
	float weight = 0.51;
	for (int i = 0; i < 5; i++) {
		value += cloud_noise(p) * weight;
		p = mat2(vec2(1.68, 1.18), vec2(-1.18, 1.68)) * p + vec2(7.3, 4.2);
		weight *= 0.496;
	}
	return value;
}


vec3 stellar_cloud(vec2 p, float side, float age, float collapse, float surge, vec3 night, vec3 blue, vec3 gold, vec3 white) {
	float r = length(p);
	float t = scroll_time - 70.0;
	float wind = age * 0.154 + 2.9 * spin * spin + collapse * 0.47;
	// The horizon tips as the camera looks up. The tilted outer disc
	// gradually comes face on while the inner arms wind more tightly.
	float tilt = -0.28 + 0.14 * sin(age * 0.36);
	vec2 plane = orbit(p, tilt);
	plane.y *= 1.48 - 0.29 * spin + 0.17 * cos(age * 0.32);
	float radius = length(plane);
	float curve = 2.18 * log(0.21 + radius) + 0.29 * radius - wind;
	vec2 q = orbit(plane, curve);
	vec2 gust = vec2(t * 0.027, -t * 0.034);
	vec2 uv = q * vec2(2.91, 6.31);
	float billows = cirrus(uv + gust);
	float weft = cirrus(uv * 3.71 + vec2(1.61, -1.34) * billows - gust);
	float grains = cloud_noise(q * 155.0 + 3.8 * weft);
	float n = billows * 0.79 + weft * 0.36 + grains * 0.12;
	float filaments = weft * 0.81 + grains * 0.19;
	// Two opposed arms. Large islands of gas are split by darker dust
	// lanes. One bank runs hot gold, the opposite bank cool turquoise.
	float warp = (billows - 0.5) * 0.26 + (weft - 0.5) * 0.095;
	float d = q.y + warp + 0.022 * sin(q.x * 11.0 + t * 0.6);
	float haze = exp(-abs(d) * 4.24);
	float lane = exp(-abs(d) * 13.0);
	float gap = exp(-abs(d - 0.065 + 0.021 * grains) * 46.0);
	float vein = exp(-abs(d + 0.043 + warp * 0.36) * 62.0);
	float light = smoothstep(0.36, 0.91, n);
	float cloud = haze * (0.24 + 0.84 * light) + lane * light * 0.76;
	float foam = smoothstep(0.43, 0.81, filaments);
	float lode = smoothstep(0.42, 0.92, n + 0.28 * foam);
	vec3 violet = mix(vec3(0.36, 0.31, 0.52), vec3(0.41, 0.33, 0.82), dark_theme);
	vec3 aqua = mix(vec3(0.016, 0.35, 0.35), vec3(0.16, 0.97, 0.91), dark_theme);
	float warm = smoothstep(-0.98, 0.67, q.x + 0.56 * sin(d * 17.0 + 0.34 * t));
	vec3 edge = mix(blue, violet, smoothstep(0.39, 0.68, billows));
	vec3 heart = mix(aqua, gold, warm);
	vec3 sky = mix(night, edge, clamp(0.02 + cloud * 0.64 + light * 0.083, 0.0, 0.96));
	sky = mix(sky, heart, min(0.93, haze * light * (0.28 + foam * 0.91) + vein * lode * 0.51));
	sky = mix(sky, night, gap * (0.30 + 0.54 * lode));
	sky = mix(sky, white, clamp((0.48 * lane + 0.37 * vein) * foam * lode + surge * 0.15 * haze, 0.0, 0.87));
	// A fainter secondary current with a different pitch, and sunlit ribs.
	vec2 arm = orbit(plane, curve * 1.09 + 1.13 + 0.28 * radius);
	float river = abs(arm.y + 0.74 * warp);
	float stream = exp(-river * 18.0);
	float fibers = 0.5 + 0.5 * cos(arm.y * 207.0 + 12.9 * weft + 3.4 * billows);
	sky = mix(sky, mix(blue, gold, 1.0 - warm), stream * (0.08 + 0.59 * lode + 0.36 * pow(fibers, 7.0)));
	// Near stars and distant clouds move at different angular velocities.
	vec2 rear = orbit(p, -0.013 * t) * side;
	vec2 middle = orbit(plane, -wind * 0.095) * side;
	float dust = star_dust(middle, 7.4, 0.92, t) * (haze + stream) * (0.28 + lode);
	float pin = star_dust(rear, 24.0, 0.61, t) * (0.54 + light);
	float glints = star_dust(middle, 48.0, 0.38, t) * 1.18;
	sky = mix(sky, mix(white, heart, 0.29), min(1.0, dust * 1.88 + pin + glints));
	return sky;
}


// A spoke is a moving streak with a bright head, a tapered tail and a
// pseudorandom length. Wrap the spoke index before hashing across -pi / pi.
float star_streams(vec2 p, float time, float turns, float twist, float count, float span) {
	float r = max(0.0001, length(p));
	float a = (atan(p.y, p.x + 0.00001) + twist * log(r + 0.21) - turns) / TAU;
	vec2 cell = vec2(a * count, log(r + 0.042) * 3.1 + time);
	cell.y += paper_hash(vec2(mod(floor(cell.x), count), 19.0));
	vec2 id = floor(cell);
	id.x = mod(id.x, count);
	vec2 st = fract(cell);
	vec3 sample_id = star_cell(id);
	float seed_a = sample_id.y;
	float seed_b = sample_id.x;
	float along = st.y - 0.23 - seed_b * 0.26;
	float d = abs(st.x - 0.23 - 0.54 * seed_a) * r * TAU / count;
	float head = exp(-d * 627.0 - abs(along) * 53.0);
	float tail = exp(-d * 1120.0 - max(0.0, along) * (6.0 + 8.0 * seed_a) / span);
	tail *= smoothstep(-0.021, 0.02, along) * (1.0 - smoothstep(0.22, 0.48, along));
	return (head * 1.28 + tail) * smoothstep(0.38, 1.0, seed_b);
}



// Sweep the eight sectors while the trigrams pair. At full speed a bright
// edge and a long wake follow the handle. Just before landing, all but a
// sliver of the rim goes dark, tracing a solar corona around the wheel.
vec3 coronagraph(vec3 sky, vec2 p, float px, float eclipse, vec3 gold, vec3 white, vec3 blue) {
	float r = length(p);
	vec2 axis = p / max(0.0001, r);
	float a = atan(p.y, p.x + 0.00001);
	float facing = dot(axis, bearing);
	float along = dot(p, bearing);
	float cross_track = p.x * bearing.y - p.y * bearing.x;
	float hot = smoothstep(-2.24, -0.12, impact_time) * (1.0 - smoothstep(0.0, 0.52, impact_time));
	float rise = smoothstep(0.12, 0.37, weaving) * (1.0 - smoothstep(0.19, 0.89, closing));
	float rim = r - ring_radius - 0.03;
	float rush = 8.0 * a - 0.48 * scroll_time;
	float scallop = 0.5 + 0.5 * cos(rush);
	float facets = 0.5 + 0.5 * cos(a * 64.0);
	float d = rim - 0.014 * pow(scallop, 4.0) * (1.0 - sweep);
	float thread = hairline(d, px) + 0.49 * hairline(d - 0.004, px);
	float gilding = 0.47 * thread + exp(-abs(d) * 92.0) * (0.33 + 0.36 * facets);
	float strength = rise * (0.19 + pow(scallop, 3.0) * 0.48 + 0.61 * hot);
	float crest = smoothstep(-0.056, 0.012, rim);
	float blaze = cloud_noise(axis * 79.0 + vec2(scroll_time * 0.82, 0.0));
	float rays = exp(-abs(rim) * (8.0 + 16.0 * blaze)) * pow(blaze, 3.0);
	float charge = max(hot, 0.43 * spin * eclipse) * crest * rise;
	sky = mix(sky, gold, clamp(gilding * strength + rays * charge * 1.47, 0.0, 0.93));
	if (sweep > 0.0) {
		float distance_to_tip = length(p - 0.388 * bearing);
		float aperture = smoothstep(0.146, 0.33, r) * (1.0 - smoothstep(0.49, 0.95, r));
		float wake = smoothstep(-0.036, 0.006, cross_track) * max(0.0, facing);
		wake *= exp(-abs(cross_track) * (4.5 + 18.0 * spin)) * exp(-abs(r - 0.385) * 17.0);
		float torch = exp(-distance_to_tip * 21.0);
		float line = exp(-abs(cross_track) * 490.0) + 0.42 * exp(-abs(cross_track) * 52.0);
		float shaft = exp(-abs(cross_track) * 13.0) * (0.5 + 0.5 * blaze) + 0.26 * line;
		float beam = smoothstep(0.178, 0.405, along) * shaft * (1.0 - smoothstep(0.48, 1.09, along));
		sky = mix(sky, gold, min(0.9, (0.67 * wake + 0.55 * torch + beam * hot * 0.78) * sweep));
		sky = mix(sky, white, min(0.92, (0.58 * line * hot * aperture * max(0.0, facing) + 0.36 * torch) * sweep));
		// Narrow rings at the hub are seen only behind the question.
		float inner = r - 0.162;
		float flute = hairline(inner - 0.004 * cos(8.0 * a + scroll_time * 0.63), px);
		flute += 0.57 * hairline(inner - 0.006, px);
		float points = pow(facets, 8.0) * exp(-abs(inner + 0.008) * 241.0);
		sky = mix(sky, mix(blue, gold, scallop), (0.38 * flute + 0.23 * points) * sweep);
	}
	return sky;
}


// One outward wave, centered at the chosen hexagram. Its light first
// catches the compass, then the distant cloud. The camera stays steady.
vec3 nova(vec3 sky, vec2 ray, float wave, float surge, float px, vec3 gold, vec3 white) {
	float t = max(0.0, impact_time);
	float r = length(ray);
	vec2 v = ray / max(0.0001, r);
	float a = atan(v.y, v.x + 0.00001);
	float ridges = cloud_noise(v * 35.0 + t);
	float fine = cloud_noise(v * 172.0 + vec2(t, 0.0));
	float streak = pow(max(0.0, fine), 3.0) * 0.7 + 0.71 * pow(ridges, 2.0);
	float spokes = pow(abs(cos(8.0 * a)), 74.0);
	float fade = smoothstep(0.0, 0.056, t) * (1.0 - smoothstep(0.49, 1.38, t));
	float crest = wave + (ridges - 0.5) * 0.016 * (0.22 + r);
	float contour = exp(-abs(crest) * 138.0) + 0.65 * hairline(crest, 1.74 * px);
	float echo = exp(-abs(crest + 0.072) * 79.0) * 0.49 + exp(-abs(crest + 0.106) * 125.0) * 0.24;
	float heat = exp(-abs(wave) * 10.0) * (0.39 + streak * 0.82);
	float ring = fade * (contour * 0.76 + echo + heat);
	float sun = exp(-r * 5.3);
	float corona = streak * exp(-r * 2.58) * (1.0 + 0.31 * cos(6.0 * a));
	float iris = exp(-abs(ray.y) * 116.0 - abs(ray.x) * 2.38);
	iris += exp(-abs(ray.x) * 273.0 - abs(ray.y) * 5.2) * 0.72;
	float foil = star_streams(ray, -t * 4.83, 0.22 * t, 0.22, 269.0, 1.8);
	float flash = surge * (0.40 * sun + 1.94 * corona + 0.73 * iris + spokes * sun);
	vec3 core = mix(vec3(0.94, 0.34, 0.046), gold, dark_theme);
	vec3 fire = mix(vec3(0.98, 0.63, 0.18), white, dark_theme);
	float filigree = (contour + 0.41 * echo) * fade;
	sky = mix(sky, core, clamp(0.79 * ring + flash, 0.0, 0.96));
	sky = mix(sky, fire, clamp(0.51 * ring + flash * 0.58, 0.0, 0.98));
	sky = mix(sky, white, min(1.0, foil * fade + 0.39 * filigree * (1.0 - dark_theme)));
	return sky;
}


// Follow the actual symbol during its flight, opening the corona into a
// six-fold flower. The last halo is kept under the inlaid result medallion.
vec4 seal_light(vec4 base, vec2 p, float px, vec3 gold, vec3 white) {
	vec2 q = p - focus_point;
	float r = length(q);
	float f = closing;
	float a = atan(q.y, q.x + 0.00001) + 1.34 * (1.0 - f);
	float shift = 0.5 + 0.5 * cos(a * 6.0);
	float rise = smoothstep(-0.08, 0.12, impact_time);
	float pause = smoothstep(1.21, 2.35, impact_time);
	float settle = smoothstep(2.21, 2.93, impact_time);
	float lift = sin(PI * f);
	float shell = 0.041 + 0.071 * f;
	float d = r - shell;
	float petals = d - (0.006 + 0.036 * shift) * (1.0 - 0.72 * settle);
	float braid = hairline(petals, px) + hairline(petals - 0.004, px) * 0.54;
	float circlet = exp(-abs(d) * 97.0) + 0.81 * hairline(d, px);
	float light = exp(-abs(d) * 29.0) * (0.64 + 0.26 * cos(12.0 * a)) + circlet;
	float strand = exp(-abs(petals) * 167.0);
	float amount = rise * (1.0 - 0.73 * settle);
	float gap = 1.0 - smoothstep(shell - 0.009, shell + 0.012, r);
	vec3 ink = mix(vec3(0.99, 0.96, 0.89), vec3(0.045, 0.059, 0.095), dark_theme);
	base = wash(base, ink, 0.985 * gap * max(amount, (1.0 - settle) * smoothstep(-0.16, -0.005, impact_time)));
	base = wash(base, gold, amount * (light * 0.51 + (0.38 * braid + strand * 0.46) * (lift + 0.52 * pause)));
	float star = exp(-abs(d) * 124.0) * pow(shift, 21.0);
	base = wash(base, white, amount * star);
	return base;
}

vec4 firmament(vec4 base, vec2 uv) {
	float side = min(viewport_size.x, viewport_size.y);
	vec2 p = (uv - 0.5) * viewport_size / side;
	float r = length(p);
	float px = 1.0 / side;
	float hit = impact_time;
	float collapse = smoothstep(-2.8, -0.12, hit);
	float inhale = smoothstep(-1.11, -0.17, hit);
	float surge = smoothstep(0.0, 0.061, hit) * (1.0 - smoothstep(0.061, 0.91, hit));
	float strength = 0.22 + 0.54 * weaving + 0.24 * smoothstep(0.0, 0.41, spin);
	float age = scroll_time - 70.0;
	vec3 night = mix(vec3(0.994, 0.965, 0.885), vec3(0.011, 0.023, 0.063), dark_theme);
	vec3 blue = mix(vec3(0.052, 0.29, 0.45), vec3(0.10, 0.39, 0.79), dark_theme);
	vec3 gold = mix(vec3(0.76, 0.245, 0.036), vec3(1.0, 0.58, 0.17), dark_theme);
	vec3 white = mix(vec3(0.073, 0.16, 0.21), vec3(1.0, 0.971, 0.824), dark_theme);
	float sweep_up = clamp((uv.x + 1.0 - uv.y) * 0.5 + 0.24 * (cloud_noise(p * 3.1) - 0.5), 0.0, 1.0);
	float veil = smoothstep(sweep_up * 0.45, 0.55 + sweep_up * 0.45, dome);
	float eclipse = 1.0 - 0.86 * inhale * (1.0 - smoothstep(0.0, 0.16, hit));
	float return_to_earth = smoothstep(0.58, 2.52, hit);
	float reveal = veil * (1.0 - 0.96 * return_to_earth);
	float zoom = 1.0 + collapse * 0.72 - 0.69 * smoothstep(0.0, 0.57, hit);
	vec2 ray = p - bearing * ring_radius;
	float wave = length(ray) - 1.72 * (1.0 - exp(-max(hit, 0.0) * 1.586));
	float ripple = exp(-abs(wave) * 32.0) * surge;
	vec2 warp = ray / max(0.001, length(ray)) * ripple * 0.052;
	vec3 sky = stellar_cloud((p - warp) * zoom, side, age, collapse, surge, night, blue, gold, white);
	float pinch = smoothstep(-1.55, -0.12, hit) * (1.0 - smoothstep(0.0, 0.59, hit));
	vec2 well = p - bearing * ring_radius * pinch;
	float spokes = star_streams(well, age * 1.15 + spin * 2.18 + 1.8 * collapse, 0.29 * age, 0.93 - 0.81 * collapse, 181.0, 0.98);
	spokes += star_streams(well, age * 1.8 + 2.71 * collapse, 0.22 * age, 1.68 - 1.24 * collapse, 353.0, 0.68);
	sky = mix(sky, white, min(0.97, spokes * (0.31 + spin + 0.23 * collapse) * (1.0 - smoothstep(0.64, 2.15, hit))));
	float band = 1.0 - smoothstep(0.027, 0.077, abs(r - ring_radius));
	float center = smoothstep(0.152, 0.243, r);
	float clarity = (0.051 + 0.29 * center + 0.66 * smoothstep(0.43, 0.61, r)) * (1.0 - 0.77 * band);
	float vault = smoothstep(0.095, 0.24, r) * (1.0 - smoothstep(0.38, 0.49, r));
	clarity += vault * sweep * (0.21 + 0.16 * spin);
	clarity *= eclipse * (0.56 + 0.44 * strength);
	vec3 result = mix(night, sky, clamp(clarity, 0.0, 1.0));
	result = coronagraph(result, p, px, eclipse, gold, white, blue);
	if (hit > -1.2 && hit < 0.0) {
		float sun = exp(-length(ray) * 27.0) * inhale;
		result = mix(result, gold, min(0.91, sun + spokes * inhale * 0.48));
	}
	if (hit >= 0.0 && hit < 1.38) {
		result = nova(result, ray, wave, surge, px, gold, white);
	}
	base = wash(base, result, reveal);
	float screen_ring = smoothstep(-0.62, -0.21, hit) * (1.0 - smoothstep(0.48, 1.48, hit));
	base = wash(base, night, band * (0.64 * surge + screen_ring * 0.23));
	if (hit > -0.16) {
		base = seal_light(base, p, px, gold, white);
	}
	return base;
}
