// Root, two branches, four branches, eight tips. The same mirrored forks
// continue below the pearl, crossing a rippled waterline. Heights and widths
// are those of the actual tree, not a second assumed aspect ratio.
uniform vec3 tree;
uniform vec4 growth;
uniform float lettering;
uniform vec4 wakes[3];
uniform float wake_phase;

float fork_distance(float x, float h, float span) {
	float a = clamp(h, 0.0, 1.0);
	float b = clamp(h - 1.0, 0.0, 1.0);
	float c = clamp(h - 2.0, 0.0, 1.0);
	// Start each new fork with a finite tangent. Otherwise the square
	// root creates a visible flat crease across the whole reflection.
	a *= smoothstep(0.0, 0.19, a);
	b *= smoothstep(0.0, 0.19, b);
	c *= smoothstep(0.0, 0.19, c);
	float d = abs(x);
	d = abs(d - 0.50 * span * sqrt(a * (2.0 - a)));
	d = abs(d - 0.25 * span * sqrt(b * (2.0 - b)));
	d = abs(d - 0.125 * span * sqrt(c * (2.0 - c)));
	return d;
}


vec4 canopy(vec4 base, vec2 p, float px) {
	float crown = interval(t, 8.53, 11.88, 22.06, 24.88);
	float rise = smoothstep(8.6, 11.81, t);
	float lower = smoothstep(-0.065, 0.065, p.y - jade.y);
	float width = tree.x;
	float x = p.x;
	float y = p.y - jade.y;
	float xnorm = x / width;
	float across = abs(xnorm);
	float bridge = 1.0 - smoothstep(0.11, 0.95, across);
	float column = clamp((horizon - jade.y), 0.16, 0.75);
	float surface = p.y - horizon;
	float under = smoothstep(0.0, 0.053, surface);
	vec2 cloud_uv = vec2(x * 4.7, y * 6.4 + t * 0.34);
	float f = fbm(cloud_uv + 0.46 * sin(cloud_uv.yx), -0.28);
	float drape = cloud_noise(cloud_uv * 3.65 + 3.28 * f);
	float fine = cloud_noise(vec2(73.0 * x, 49.0 * y) + 2.6 * drape + t * 0.22);
	float knot = f * 0.75 + 0.26 * drape - 0.47;
	// Capillary waves break the reflection into bands of gold leaf.
	float water = 0.0;
	if (surface > 0.0) {
		vec2 water_uv = vec2(29.0 * x, 223.0 * sqrt(surface) - t * 2.05);
		float glint = cloud_noise(water_uv);
		float grain = cloud_noise(water_uv * vec2(4.33, 2.68));
		water = glint * 0.77 + grain * 0.41 - 0.59;
	}
	// Each fish sheds a pair of capillary rings at its previous position.
	// Ground the ellipses in the same surface texture as the breaking light.
	float crest = 0.0;
	float cool = 0.0;
	if (t > 10.43 && t < 23.21 && p.y > 0.09) {
		float pond = interval(t, 10.43, 11.86, 22.29, 23.21);
		for (int j = 0; j < 3; j++) {
			float age = (wake_phase + float(j)) / 3.0;
			float radius = 0.025 + 0.21 * age * (2.0 - age);
			vec2 a = (p - wakes[j].xy) * vec2(1.0, 3.54);
			vec2 b = (p - wakes[j].zw) * vec2(1.0, 3.54);
			float d = min(length(a), length(b)) - radius + water * 0.024;
			float birth = interval(age, 0.0, 0.13, 0.16, 1.0);
			float face = peak(d, 0.0024 + 1.8 * px) + 0.46 * peak(d + 0.024, 0.0018 + 1.3 * px);
			crest += pond * birth * face * (0.66 + 0.38 * fine + 0.56 * water);
			cool += pond * birth * peak(d + 0.008, 0.0065);
		}
	}
	// The births flash along the root system before growing into the crown.
	float fork = growth.y + growth.z + growth.w;
	float bloom = sin(PI * fract(fork));
	float portion = 0.35 + 0.65 * growth.x;
	float growth_line = clamp(0.18 + fork * 0.94, 0.08, 3.1);
	float height = max(0.0, -y / tree.y) * 3.0;
	float depth = max(0.0, y / column);
	float ripple = 0.22 * sin(8.6 * x - 3.0 * t) + 0.25 * sin(17.0 * x + 1.9 * t);
	float root = depth * (0.84 + 0.74 * fork);
	float foot = (0.72 + 0.31 * sin(min(1.0, depth) * PI) - 0.17 * under);
	float root_y = root + under * water * 0.32 + 0.13 * knot * min(depth, 1.0);
	float plant = mix(height, root_y, lower);
	float wind = 0.012 * sin(y * 38.17 - 2.2 * t + x * 17.0) + 0.016 * ripple;
	float warp = (0.124 * knot + wind + under * water * 0.19) * (0.37 + 0.76 * lower);
	float arc = fork_distance(x + warp, plant, width * mix(1.0, foot * rise, lower));
	float edge = 1.0 - smoothstep(growth_line - 0.11, growth_line + 0.58, height);
	edge = mix(edge, rise * (1.0 - smoothstep(0.015, 0.26, surface)), lower);
	float raised = peak(plant - growth_line, 0.24) * bloom;
	float diameter = 0.017 + 0.018 * lower + 0.016 * abs(knot) + 0.017 * raised;
	float pulp = peak(arc, diameter);
	float dust = bell(arc, 0.093 + 0.08 * lower);
	float thread = 0.5 + 0.5 * cos(arc * 491.0 + drape * 3.26 + 3.3 * fine);
	float ping = sq(0.63 + 0.37 * cos(plant * 4.12 - t * 2.71 + f * 6.3));
	float leaves = 0.5 + 0.5 * sin(427.0 * y + 136.0 * x + 2.3 * fine);
	float flash = (0.63 + drape * 0.26 + 0.39 * thread) * (0.87 + 0.54 * raised + 0.26 * ping);
	float limb = edge * (pulp * flash + dust * 0.35 * (f + fine));
	float spray = spindrift(vec2(x + 0.04 * f, y + 0.042 * t - 0.023 * drape) * 87.0, vec2(0.103, 0.106), 7.0);
	float shoot = edge * (0.36 * peak(arc, 0.0029) + 1.83 * spray * dust + pulp * thread * thread * 0.56);
	// Tiered fans unfurl from the disc. The same sheet folds over into the lake.
	float phase = abs(y) / (tree.y + 0.09);
	float plume = across * (0.51 + 0.39 * lower) - sqrt(phase + 0.012) * (0.94 + 0.2 * sin(2.8 * phase + 0.36 * t));
	plume += 0.28 * knot + 0.074 * (drape - 0.5) + 0.064 * ripple;
	float folds = 0.5 + 0.5 * sin(plume * 118.0 - 3.1 * f + 1.85 * fine);
	float film = peak(plume, 0.186 + 0.057 * lower) * (0.33 + 0.81 * f + 0.37 * fine);
	film *= (0.47 + 0.53 * folds) * (1.0 - smoothstep(0.68, 1.39, phase)) * rise;
	float foam = (0.68 + 0.61 * under * water + 0.48 * leaves * under);
	float sheen = peak(surface, 0.005) * (0.19 + 0.7 * dust);
	// Separate the two colors all the way from the pupils to the outer shoots.
	float heat = smoothstep(-0.071, 0.071, -x + knot * 0.22);
	vec3 dye = mix(sea(), dawn(), heat);
	vec3 pearl = mix(frost(), ivory(), heat);
	vec3 shadow = mix(void_ink(), mix(sea(), dawn(), 1.0 - heat), 0.21);
	float sky = 1.0 - smoothstep(0.26, 0.57, y);
	float atmosphere = sky * (0.21 + 0.19 * f + 0.33 * bridge);
	float well = length(p - jade.xy) - jade.z;
	float ray = peak(well, 0.032) * (0.37 + 0.57 * ping);
	float wave = peak(well - 0.51 * fract(fork), 0.008) * sq(bloom) * 0.42;
	vec4 ink = wash(vec4(0.0), shadow, atmosphere);
	ink = wash(ink, dye, (0.82 * limb + 0.66 * film + sheen) * foam * portion);
	ink = wash(ink, pearl, (shoot + 0.31 * film * film * folds) * foam * portion);
	ink = wash(ink, ivory(), wave + ray * 0.94 + spray * 0.52 * sky);
	ink = wash(ink, void_ink(), cool * 0.59);
	ink = wash(ink, mix(pearl, ivory(), 0.44), crest * 0.84);
	// Leave clear air over the text. Clear the center of the lake only
	// while the corresponding verse is being written.
	float rest = bell(p.y - tree.z - 0.022, 0.075) * (1.0 - smoothstep(0.15, 0.36, abs(x)));
	ink = wash(ink, void_ink(), rest * 0.94 * lettering);
	ink = wash(ink, void_ink(), 0.56 * smoothstep(1.01, 1.13, across) * sky * (1.0 - lower));
	return mix(base, ink, crown);
}

// The falling lights briefly unfold into a solid and a divided ray.
// Each jet strikes its own seal and sends the energy back up to the
// next generation. Decay is time based, even after a stroke settles.
vec4 meridians(vec4 base, vec2 p, float px) {
	bool sun = p.x < 0.0;
	float age = t - (sun ? 12.95 : 13.655);
	float appear = interval(age, -0.51, -0.036, 0.62, 1.61);
	if (appear < 0.001) {
		return base;
	}
	vec2 q = vec2(abs(p.x) - 0.5 * tree.x, p.y - jade.y + tree.y / 3.0);
	float r = length(q);
	float x = abs(q.x);
	float beam = interval(age, -0.14, 0.059, 0.18, 0.83);
	float flare = interval(age, -0.47, 0.013, 0.17, 0.59);
	float extension = 1.0 - exp(-4.13 * max(0.0, age + 0.069));
	float falloff = 1.0 - smoothstep(0.109, 0.31, abs(q.y));
	float spacing = smoothstep(0.008, 0.113, abs(p.x));
	float names = bell(q.y + 0.052, 0.019) * bell(q.x, 0.041);
	float row = bell(abs(p.x) - 1.197 * tree.x, 0.074) * bell(q.y, 0.047);
	float visible = appear * falloff * spacing * (1.0 - 0.96 * max(names, row));
	vec2 axis = q / (r + EPSILON);
	float flicker = cloud_noise(axis * 63.6 + t * 0.33);
	float fan = cloud_noise(axis * 18.7 - 0.56 * t);
	float spoke = peak(r - 0.037, 0.057 + 0.093 * sq(flicker) + 0.033 * fan);
	float rays = (0.18 + 0.71 * sq(flicker) + 0.41 * sq(fan)) * spoke;
	float shock = r - 0.031 - 0.73 * max(0.0, age);
	float crown = peak(shock, 0.0081) + 0.53 * peak(shock + 0.029, 0.0032);
	vec3 tint = sun ? dawn() : sea();
	vec3 light = sun ? ivory() : frost();
	float speed = x * 9.6 - age * 2.96;
	float fog = cloud_noise(vec2(speed, 13.72 * q.y));
	float sweep = q.y + (0.5 - fog) * 0.075 + 0.032 * sin(speed * 2.23) * sin(x * 12.1);
	float filament = peak(sweep, 0.037) * (0.32 + 0.83 * fog);
	float head = 0.513 * extension - x;
	float reach = smoothstep(-0.036, 0.022, head - 0.37 * abs(q.y));
	float line = peak(q.y, px + 0.0026) + 0.59 * peak(q.y, 0.016);
	float divided = sun ? 1.0 : smoothstep(0.045, 0.058, x);
	float spark = spindrift(vec2(speed * 4.73, sweep * 56.0), vec2(0.147, 0.093), 57.0);
	float flow = visible * reach;
	float fill = 0.27 + 0.67 * night;
	float tip = peak(head, 0.063) * peak(q.y, 0.013 + 0.052 * sq(fog));
	float jet = beam * (1.18 * tip + 0.46 * filament);
	base = wash(base, tint, visible * (rays * (0.41 + 1.26 * flare) + 0.32 * crown * beam));
	base = wash(base, light, visible * flare * (0.81 * sq(rays) + 0.56 * crown));
	base = wash(base, tint, flow * (0.76 * filament + 0.47 * jet * falloff) * fill);
	return wash(base, light, flow * (line * beam * divided + 2.76 * spark * filament + 0.48 * jet * filament));
}
