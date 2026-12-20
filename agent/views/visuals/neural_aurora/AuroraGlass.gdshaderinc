// Each layer of tracery lives in its own rotating plane. Repeated sections
// are folded around a radial axis; signed distances form the lead cames.
vec4 vitreous(vec2 q, vec3 color, float d, float thickness, float aa) {
	float r = length(q);
	float t = voyage.x;
	float old_glass = turbulence(q * 21.0 + 0.173 * voyage.z);
	float rough = noise(q * 243.0);
	float rays = 0.47 + 0.53 * cos(6.41 * q.x + 8.16 * q.y + 1.743 * t + old_glass * 3.11);
	float shine = 0.054 + 0.28 * square(rays) + 0.23 * old_glass;
	float facet = 0.38 + 0.56 * smoothstep(0.013, 0.147, abs(d));
	float seams = filament(abs(d) - thickness, thickness * 0.31, aa);
	vec3 gold = mix(BRONZE, IVORY, 0.37 + 0.29 * cos(47.0 * r - 1.71 * t));
	vec3 pane = color * shine * facet * (0.61 + 0.54 * rough);
	pane += color * 0.23 * glow_line(old_glass - 0.47, 0.011) * rays;
	pane += color * glow_line(abs(d) - thickness * 2.41, 0.011) * 0.23;
	pane = mix(pane, INK_BLUE * 0.71, cover(abs(d) - thickness, aa));
	pane += gold * (0.51 * seams + 0.14 * filament(d, 0.003, aa));
	return vec4(pane, 0.919);
}

vec4 cathedral(vec2 world, float px) {
	float t = voyage.x;
	float spin = 0.136 * t + 0.21 * sin(1.11 * t);
	float radius = 0.329 + 0.021 * sin(t * 0.69) + 0.021 * track();
	vec2 p = instrument(world / radius, 0.167 * sin(t * 0.67), 0.183 * cos(0.791 * t));
	float r = length(p);
	float a = bearing(p);
	float aa = px / radius;
	float seed = fract(voyage.z + float(variant_id) * 0.373);
	float n = 5.0 + 2.0 * float(variant_id);
	float unit = TAU / n;
	vec3 warm = mix(daystar.rgb, BRONZE, 0.47);
	float shine = 0.64 + 0.34 * cos(3.141 * r * 4.0 - 1.41 * t);
	float lights = abs(sin(a * n * 0.5 + spin * n));
	vec3 spill = mix(air.rgb, jewel.rgb, lights);
	float fan = 0.11 + 0.71 * square(sin(2.0 * n * a + 4.63 * r - t));
	vec4 layer = vec4(spill * fan * (0.14 * exp(-abs(r - 0.927) * 1.81)), 0.0);
	if (r > 1.69) { return layer; }
	// Sometimes the tracery expands into a circular rose window, sometimes
	// it is suspended from a lacelike star. The rotor hides the joins.
	if (variant_id == 2 || variant_id == 4) {
		float stone = 1.224 - r;
		vec2 cell = sector(p, 2.0 * n, -spin * 0.331);
		float bead = length(cell - vec2(1.091, 0.0));
		float lozenge = abs(cell.y) + 0.63 * abs(cell.x - 1.061);
		float lead = min(abs(lozenge - 0.143), abs(bead - 0.086));
		lead = min(lead, min(abs(cell.y), abs(stone)));
		vec3 dye = mix(vec3(0.037, 0.056, 1.0), vec3(0.027, 0.71, 1.0), step(0.086, bead));
		vec4 glass = vitreous(cell, dye, lead, 0.0091, aa);
		float band = filament(r - 1.26, 0.006, aa) + filament(r - 1.223, 0.011, aa);
		float strand = filament(r - 1.286 - 0.021 * cos(4.0 * n * a + t), 0.0041, aa);
		glass.rgb += IVORY * (0.56 * band + 0.33 * strand);
		glass.rgb += point_light(cell - vec2(1.091, 0.0), 0.053);
		layer = over(glass * cover(r - 1.318, aa), layer);
	} else if (variant_id == 0 || variant_id == 3) {
		vec2 lace = sector(p, n, -spin * 0.637);
		float arc = length(vec2(lace.x - 0.731, abs(lace.y) - 0.23));
		float d = abs(arc - 0.457);
		float curl = filament(d, 0.006, aa) + 0.47 * filament(d - 0.05, 0.004, aa);
		layer.rgb += warm * 0.53 * curl;
		layer.rgb += point_light(lace - vec2(1.134, 0.0), 0.087);
	}
	// The outer lancets. Their facets change colour at the lead, never in
	// the middle of an unbroken pane.
	vec2 q = sector(p, n, spin);
	q.y = abs(q.y);
	float aperture = 0.52 + 0.48 * sin(0.77 * t - seed * TAU);
	float wide = 0.91 * sin(unit * 0.5);
	vec2 ogive = (q - vec2(0.63, 0.0)) / vec2(0.614 + 0.083 * aperture, wide);
	float pane = length(ogive + vec2(0.0, 0.374)) - 1.139;
	float lead = abs(ogive.x * 0.71 + ogive.y) - 0.47;
	float orb = length((q - vec2(0.946, 0.0)) * vec2(1.0, 1.77)) - 0.129;
	float dist = min(abs(pane) * wide, abs(lead) * wide);
	dist = min(dist, min(q.y, abs(orb)));
	float dye = seed + 0.24 * step(0.0, lead) + 0.09 * step(0.0, orb) + 0.22 * step(0.0, ogive.x);
	vec3 hue = mix(spectrum(dye + 0.027 * t), air.rgb, 0.16);
	hue = mix(hue, jewel.rgb, 0.37 * step(0.0, lead));
	vec4 petal = vitreous(q, hue, dist, 0.0091, aa);
	float pane_mask = cover(pane * wide - 0.004, aa);
	petal.rgb += warm * filament(pane, 0.014, aa / wide) * 0.471;
	petal.rgb += point_light((q - vec2(0.946, 0.0)), 0.066) * 0.77;
	layer = over(petal * pane_mask, layer);
	// Counter-rotating quatrefoils behind a fixed gold band.
	vec2 foil = sector(p, 2.0 * n, -0.67 * spin) - vec2(0.679, 0.0);
	float inner = 0.183 + 0.031 * sin(t + 8.1 * seed);
	float b = bearing(foil);
	float f = length(foil) - inner * (0.791 + 0.19 * cos(4.0 * b + 1.41 * t));
	float filigree = abs(cos(2.0 * b + 0.71 * t)) * length(foil);
	float delta = min(abs(f), min(abs(length(foil) - 0.086), filigree));
	vec3 jewel_color = mix(spectrum(0.73 + seed), mix(warm, air.rgb, 0.621), step(0.086, length(foil)));
	vec4 gem = vitreous(foil, jewel_color, delta, 0.0081, aa);
	gem.rgb += point_light(foil, 0.046);
	layer = over(gem * cover(f, aa), layer);
	float rim = filament(r - 0.818, 0.0051, aa) + 0.74 * filament(r - 0.846, 0.0031, aa);
	layer.rgb += IVORY * 0.59 * rim;
	// The central rose blossoms outwards after the window has assembled.
	float scale = 0.54 + 0.079 * sin(t * 1.41) + 0.163 * smoothstep(0.34, 0.843, voyage.y);
	vec2 core = sector(p, n, -spin * 1.49 + unit * 0.5);
	vec2 cone = core / scale;
	float heart = length(cone * vec2(1.0, 0.633 / wide) - vec2(0.414, 0.0)) - 0.637;
	float loop = abs(length(cone - vec2(0.614, 0.0)) - 0.174);
	float body = min(abs(heart), min(abs(cone.y), loop)) * scale;
	vec4 rose = vitreous(core, mix(jewel.rgb, daystar.rgb, step(0.0, cone.y)), body, 0.009, aa);
	rose.rgb += warm * filament(heart, 0.017, aa / scale) * 0.44;
	rose.rgb += point_light(cone - vec2(0.614, 0.0), 0.091);
	layer = over(rose * cover(heart, aa / scale), layer);
	float spindle = min(abs(r - 0.156), abs(r - 0.224));
	float star = abs(cos(4.0 * a - 2.3 * t)) * r;
	vec4 jewel_core = vitreous(p, air.rgb, min(spindle, star), 0.011, aa);
	layer = over(jewel_core * cover(r - 0.243, aa), layer);
	layer.rgb += point_light(p, 0.197);
	// The beams cast by the window sweep in the opposite direction.
	layer.rgb += spill * 0.173 * pow(lights, 11.0) * exp(-abs(r - 0.89) * 4.14) * shine;
	return layer;
}
