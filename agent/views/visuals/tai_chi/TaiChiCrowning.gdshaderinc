// Four constellations shine through differently coloured celestial vapour.
// Their height and width come from the animated shoulders of the drawings.
uniform vec4 auras[4];
uniform vec4 heralds[4];
uniform vec4 elements[8];
uniform vec4 bearings[8];
uniform float scroll_end;


vec4 four_skies(vec4 base, vec2 p, float px) {
	float step_x = auras[1].x - auras[0].x;
	int quadrant = int(clamp(floor(p.x / step_x + 2.0), 0.0, 3.0));
	vec4 star = auras[quadrant];
	if (star.w < 0.0001 || abs(p.y - star.y) > star.z * 1.5) {
		return base;
	}
	vec2 q = (p - star.xy) / star.z;
	float r = length(q);
	float fade = (1.0 - smoothstep(0.37, 0.50, abs(q.x) * star.z / step_x)) * (1.0 - smoothstep(1.0, 1.48, abs(q.y)));
	float glow = star.w * fade;
	vec3 tint = heralds[quadrant].rgb;
	vec3 shine = mix(tint, ivory(), 0.66);
	vec2 axis = q / (r + EPSILON);
	vec2 scroll = vec2(q.x * 1.7 + 0.65 * sin(q.y * 3.67 + t), q.y * 2.14 + t * 0.57);
	float cloud = fbm(scroll, 1.34);
	float silk = cloud_noise(4.18 * scroll + 3.14 * cloud);
	float arm = (r - 0.71) + 0.66 * (cloud - 0.5) + 0.21 * (silk - 0.5);
	float threads = 0.5 + 0.5 * cos(arm * 67.7 + 7.63 * silk - 2.22 * t);
	float spiral = peak(arm, 0.182) * (0.26 + 0.42 * cloud + 0.27 * threads);
	float beam = cloud_noise(axis * 30.0 + 0.18 * t);
	float flare = bell(arm, 0.48) * (0.42 + 0.48 * beam) * sq(beam);
	float astrolabe = peak(r - 0.737, px / star.z);
	astrolabe += peak(r - 0.77, px * 0.61 / star.z) * smoothstep(-0.37, 0.66, sin(atan(q.y, q.x + EPSILON) * 48.0 + 2.6 * t));
	float ink = bell(length(q * vec2(0.83, 1.52)), 0.81);
	base = wash(base, tint, glow * (0.67 * spiral + 0.54 * flare + 0.23 * ink));
	base = wash(base, shine, glow * (0.39 * astrolabe + 0.91 * sq(flare)));
	return wash(base, void_ink(), glow * ink * 0.79);
}


// The heavens are mirrored in a much wider basin. The four reflected
// currents split at the same place on the water as their parent, then
// fan into eight. Each arrival leaves a separate expanding ripple.
vec4 waterways(vec4 base, vec2 p, float px) {
	float surface = p.y - horizon;
	float bottom = 0.5 * view.y / min(view.x, view.y) - horizon;
	float h = (p.y - jade.y) / (horizon - jade.y);
	if (h < 0.0) {
		return base;
	}
	float water = smoothstep(-0.014, 0.027, surface);
	float zenith = clamp(h, 0.0, 1.0);
	float flutter = cloud_noise(vec2(p.x * 9.0 + 2.83 * sin(4.0 * h - t), h * 6.0 - t * 1.08));
	vec2 uv = vec2(21.0 * p.x, 173.0 * sqrt(abs(surface)) - 2.63 * t);
	float wave = cloud_noise(uv);
	float chop = cloud_noise(uv * vec2(5.79, 2.89));
	float ripples = 0.8 * wave + 0.48 * chop - 0.65;
	float under = max(surface, 0.0) / bottom;
	float spread = 0.39 + 1.01 * sin(zenith * 1.48) + 0.36 * under;
	float extent = tree.x * spread;
	float position = p.x / extent;
	float x = position + 0.11 * (flutter - 0.51) + 0.17 * water * ripples;
	x += 0.046 * sin(h * 5.1 - t * 2.66) * cos(h * PI * 0.5);
	float index = clamp(floor(x * 2.0 + 2.0), 0.0, 3.0);
	float lane = x - (index - 1.5) * 0.5;
	float gate = index * 2.0 + step(0.0, lane);
	float age = t - (14.21 + index * 0.287);
	float arrival = t - (18.17 + gate * 0.295);
	float branch = smoothstep(17.23 + index * 0.53, 18.64 + index * 0.53, t);
	float crest = bell(age - 0.67 * h, 0.19) + bell(arrival - 0.53 * h, 0.21);
	float shock = bell(t - 20.86 - abs(position) * 0.23 - h * 0.36, 0.27);
	float scroll = smoothstep(0.0, 0.73, age) * (1.0 - smoothstep(21.69, 23.71, t));
	float family = 1.0 - smoothstep(0.195, 0.25, abs(lane));
	float near = 1.0 - smoothstep(0.38, 1.08, under);
	float guard = bell(p.y - tree.z - 0.018, 0.094) * (1.0 - smoothstep(0.15, 0.39, abs(p.x)));
	float fade = scroll * family * near * smoothstep(0.0, 0.37, h) * (1.0 - 0.98 * guard);
	if (fade <= 0.0001) {
		return base;
	}
	float delta = abs(lane) - 0.125 * branch;
	float twin = 1.0 - smoothstep(0.035, 0.097, abs(lane));
	float gather = 1.0 - twin * branch;
	float phase = 0.23 * t - 6.83 * delta + 6.26 * flutter;
	float fibre = 0.5 + 0.50 * cos(426.0 * delta + phase + 3.0 * water * ripples);
	float channel = peak(delta, 0.067 + 0.073 * water + 0.073 * crest);
	float lace = peak(delta, 0.0081) + 0.68 * peak(delta - 0.028, 0.004);
	float surface_glow = peak(surface, 0.013) + 0.77 * peak(surface, px);
	float flecks = spindrift(vec2(delta * 37.83, h * 9.6 - t * 2.26), vec2(0.102, 0.128), 2.2);
	float glint = mix(0.31 + 0.36 * fibre + 0.48 * flutter, max(0.0, 0.72 + 1.36 * ripples), water);
	float caustic = channel * glint * (0.79 + 0.35 * fibre + 0.49 * surface_glow);
	vec3 tint = mix(heralds[int(index)].rgb, elements[int(gate)].rgb, branch * gather);
	vec3 shine = mix(tint, mix(ivory(), frost(), 0.32), 0.71);
	float molten = 0.39 + 0.57 * crest + 0.93 * shock;
	float power = fade * (0.56 + night * 0.22) * (1.0 - 0.64 * twin * branch);
	base = wash(base, mix(tint, shine, 0.14 * water), power * (molten * (0.53 + 0.36 * water) * caustic + 0.24 * channel));
	base = wash(base, shine, power * (0.36 * lace * glint + 1.1 * caustic * flecks + 0.63 * sq(caustic) * (crest + shock)));
	return base;
}


// The eight tips catch light in sequence. Perspective rays and falling
// embers meet at the exact seal centers before they leave the tree.
vec4 eight_gates(vec4 base, vec2 p, float px) {
	float pitch = tree.x * 0.25;
	float slot = clamp(floor(p.x / pitch) + 4.0, 0.0, 7.0);
	vec2 offset = p - vec2(pitch * (slot - 3.5), jade.y - tree.y);
	float start = 0.65 * slot / 7.0;
	float local = smoothstep(start, start + 0.35, growth.w);
	float born = smoothstep(0.35, 0.9, local);
	float life = born * (1.0 - smoothstep(22.14 + slot * 0.13, 23.49 + slot * 0.115, t));
	float stretch = smoothstep(0.02, 0.77, local);
	float radius = length(offset);
	float edge = abs(offset.x) / pitch;
	if (life <= 0.0001 || edge >= 0.5 || offset.y > 0.245) {
		return base;
	}
	float nx = offset.x / pitch;
	float h = -offset.y;
	float tail = 1.0 - smoothstep(0.02, 0.23, -h);
	float show = life * (1.0 - smoothstep(0.37, 0.5, edge)) * tail;
	float along = t * 1.85 + 19.0 * h;
	vec2 thread = vec2(nx * 8.0, 4.0 * h - t * 0.61);
	float jet = cloud_noise(thread + 23.0 * slot);
	float fine = cloud_noise(thread * vec2(5.7, 4.2) + jet * 3.1);
	float warp = nx + (jet - 0.52) * (0.23 + 0.22 * h) + 0.031 * sin(along * 1.8 + slot);
	float sharp = abs(warp) + 0.053 * fine;
	float sliver = peak(warp, 0.012) + peak(abs(warp) - 0.127, 0.016);
	float curtains = peak(sharp, 0.19) * (0.31 + jet * 0.63 + fine * 0.57);
	float flare = peak(radius - 0.040, 0.022) * (0.53 + 0.51 * fine);
	float dust = spindrift(vec2(nx * 10.5 + 0.46 * jet, h * 28.5 - t * (5.6 + 0.47 * slot)), vec2(0.111, 0.166), 35.0 + slot);
	float beam = sin(PI * local) + 0.53 * bell(t - 20.78 - 0.063 * slot, 0.27);
	float outer = smoothstep(0.026, 0.047, radius);
	float shine = (0.63 * sliver + curtains + 0.4 * jet + 1.3 * dust) * outer;
	vec3 tint = mix(elements[int(slot)].rgb, mix(sea(), dawn(), mod(slot + 1.0, 2.0)), 0.25);
	vec3 peak_tint = mix(tint, mix(frost(), ivory(), 0.63), 0.81);
	float names = bell(h - 0.054, 0.025) * bell(nx, 0.215);
	float alpha = show * (1.0 - 0.97 * names);
	base = wash(base, tint, alpha * (0.85 * flare + stretch * 0.76 * curtains + beam * shine));
	base = wash(base, peak_tint, alpha * (outer * (0.31 * sliver + dust) + beam * (0.98 * flare + 0.43 * shine)));
	return wash(base, void_ink(), names * life * 0.75);
}

// A pair of ecliptics tilt into the picture plane as their nodes align.
// Perspective is inverted before sampling, keeping star speeds continuous
// around the back of each ring. The jade disc occludes their far sides.
vec4 ecliptic(vec4 base, vec2 point, float px, float signum, float energy) {
	float closure = smoothstep(23.77, 26.53, t);
	float opening = smoothstep(21.78, 25.11, t);
	float tilt = mix(0.22 + 0.074 * signum, 1.0, closure);
	float angle = 0.062 * signum + (1.0 - closure) * signum * (opening * 1.00 - 0.37);
	vec2 projected = spin(angle) * point;
	float pitch = sqrt(max(0.0, 1.0 - tilt * tilt));
	float distance_factor = 1.0 / max(0.19, 1.0 + projected.y * pitch * 0.43 / tilt);
	vec2 v = projected * distance_factor;
	v.y /= tilt;
	float r = length(v);
	float radius = mix(0.82 - 0.16 * opening + signum * 0.04, 0.429 + signum * 0.022, closure);
	float d = r - radius;
	if (abs(d) > 0.38) {
		return base;
	}
	float depth = v.y * pitch / radius;
	float density = energy * (1.0 - smoothstep(0.21, 0.37, abs(d)));
	float k = t - 22.0;
	float speed = signum * (k * 0.71 + opening * 0.76 + closure * 0.42);
	vec2 coord = spin(speed - d * 1.77) * v;
	float swell = cloud_noise(coord * 9.2 + t * 0.17);
	float cloud = fbm(coord * 5.11 + 2.16 * swell, 6.1);
	float f = cloud_noise(coord * 19.8 + 3.1 * cloud);
	float more = cloud_noise(coord * 114.7 + 2.3 * f + 6.5 * swell);
	float warp = d + (swell - 0.5) * 0.052 + (cloud - 0.48) * 0.11 + (f - 0.5) * 0.034;
	float vein = 0.5 + 0.50 * cos(warp * 340.0 - 3.95 * cloud + more * 3.33);
	float fog = peak(warp, 0.078) * (0.25 + 0.75 * f + 0.37 * more) * (0.67 + 0.33 * vein);
	float shine = peak(warp, 0.019) * (0.32 + f * 0.55 + 0.62 * more);
	float hair = peak(d + 0.032, px * 1.41) + 0.65 * peak(d - 0.043, px * 0.91);
	float filament = peak(warp - 0.016, 0.0034) + 0.53 * peak(warp + 0.05, 0.0021);
	float grain = spindrift(coord * 110.0, vec2(0.121, 0.132), 44.0);
	float speck = spindrift(coord * 39.0, vec2(0.064, 0.095), 14.0);
	float grit = 1.55 * grain * fog + 2.9 * speck * peak(d, 0.13);
	float active = sq(0.5 + 0.5 * dot(coord / (r + EPSILON), vec2(0.8, -0.6)));
	vec3 tint = signum > 0.0 ? dawn() : sea();
	vec3 glint = signum > 0.0 ? ivory() : frost();
	float incident = density * (0.69 + 0.31 * depth + 0.37 * active);
	float dim = 0.78 + 0.22 * night;
	base = wash(base, tint, dim * incident * (fog * 0.72 + sq(fog) * 0.25 + 0.85 * shine));
	base = wash(base, glint, incident * (grit + 0.33 * hair + 0.56 * filament + 0.52 * sq(shine)));
	return base;
}


// Clouds turn in two arms in the dark behind the armillary sphere. Use
// Cartesian noise on a rotated field so the whirl has no visible cut.
vec4 firmament(vec4 base, vec2 q, float px) {
	float show = interval(t, 21.41, 24.12, 29.03, scroll_end);
	float release = smoothstep(-0.11, 0.63, impact.y);
	float r = length(q);
	float darkening = interval(t, 21.41, 24.68, 27.68, 31.46);
	vec2 axis = q / (r + EPSILON);
	float moving = t * 0.31 + shaping.z * 1.7 + shaping.w * 0.58 + release * 0.78;
	vec2 uv = spin(-moving + 6.4 * r + 1.12 * log(0.3 + r)) * q;
	float billow = fbm(uv * vec2(5.44, 8.15), 0.88);
	float wisp = cloud_noise(uv * vec2(12.65, 27.2) + 4.27 * billow + t * 0.076);
	float grain = cloud_noise(uv * vec2(72.4, 133.0) + 7.86 * billow + 2.27 * wisp);
	float distance_to_arm = uv.y + (billow - 0.52) * 0.37 + (wisp - 0.5) * 0.11;
	float arm = peak(distance_to_arm, 0.19 + 0.10 * r);
	float nebula = arm * (0.29 + 0.58 * grain + 0.45 * wisp) * (0.25 + 0.75 * billow);
	float veins = sq(0.5 + 0.5 * sin(158.0 * distance_to_arm + 3.13 * grain + 17.0 * wisp));
	float stars = spindrift(uv * 77.0, vec2(0.113, 0.127), 16.0) * (0.39 + arm * grain * 0.94);
	float pearl = spindrift(uv * 38.0, vec2(0.057, 0.059), -4.0);
	float heat = smoothstep(-0.28, 0.34, uv.x + 0.29 * billow - 0.14);
	vec3 tint = mix(mix(sea(), vec3(0.55, 0.28, 0.97), 0.51), mix(dawn(), vec3(0.92, 0.235, 0.162), 0.27), heat);
	vec3 core = mix(frost(), ivory(), heat);
	float guard = 1.0 - 0.77 * bell(r - 0.353, 0.119) * shaping.z;
	float edge = smoothstep(0.18, 0.57, r);
	float veil = show * (0.79 + 0.25 * edge) * guard;
	base = wash(base, void_ink(), darkening * (0.81 - 0.44 * edge + 0.21 * wisp));
	base = wash(base, tint, veil * (0.12 + nebula * (0.51 + 0.31 * veins)));
	base = wash(base, core, veil * (0.27 * sq(nebula) * veins + stars + 1.17 * pearl));
	float rings = interval(t, 21.74, 23.76, 25.79, 26.74);
	if (rings > 0.001) {
		base = ecliptic(base, q, px, 1.0, rings);
		base = ecliptic(base, q, px, -1.0, rings);
	}
	float rim = r - jade.z;
	float flicker = cloud_noise(axis * 43.0 + 0.21 * t);
	float energy = show * (0.56 + 0.33 * shaping.z + 0.21 * shaping.w);
	float filament = peak(rim - 0.014, px + 0.00044);
	float rays = peak(rim, 0.016 + sq(flicker) * 0.079) * (0.52 + 0.38 * grain + 0.29 * wisp);
	base = wash(base, mix(dawn(), sea(), heat), energy * rays);
	return wash(base, ivory(), energy * (0.31 * filament + sq(rays) * 0.61));
}

// One petal per compass position. Folding the polar angle lets the carving
// stay sharp at the bearings while the surrounding vapour moves independently.
vec4 coronation(vec4 base, vec2 q, float px) {
	float age = impact.y;
	float r = length(q);
	if (r < 0.145) {
		return base;
	}
	float sector = PI / 4.0;
	float bearing = mod(atan(q.y, q.x + EPSILON) + PI * 0.5 + sector * 0.5, TAU);
	int slot = int(clamp(floor(bearing / sector), 0.0, 7.0));
	float angle = mod(bearing, sector) - sector * 0.5;
	vec2 axis = q / (r + EPSILON);
	vec2 v = vec2(cos(angle), sin(angle)) * r;
	float across = abs(v.y);
	float facet = abs(angle) / (sector * 0.5);
	float edge = 1.0 - smoothstep(0.51, 0.99, facet);
	float open = smoothstep(-1.9, -0.05, age);
	float shut = 1.0 - smoothstep(1.99, 4.24, age);
	float after = max(0.0, age);
	float spread = 1.0 - exp(-3.71 * after);
	float burst = interval(age, -0.12, 0.071, 0.17, 0.96);
	float charge = interval(age, -1.54, -0.17, -0.05, 0.35);
	float tail = interval(age, -0.09, 0.36, 1.17, 3.53);
	float reveal = open * shut;
	float heat = 0.5 + 0.5 * sin(float(slot) * 1.62 + 0.82);
	vec3 tint = mix(bearings[slot].rgb, mix(sea(), dawn(), heat), 0.32);
	vec3 pearl = mix(tint, mix(frost(), ivory(), heat), 0.84);
	// The etching has two counter-curving flames, two octagons and a
	// diamond clasp in each lobe. It survives briefly after the impact.
	float start = 0.181;
	float blade = (r - start) / 0.287;
	float foot = smoothstep(0.163, 0.218, r);
	float along = clamp(blade, 0.0, 1.0);
	float tessel = sin(along * PI) * (0.102 - 0.028 * along);
	float groove = abs(across - tessel);
	float bevel = peak(groove, 1.17 * px) + 0.32 * peak(groove - 0.0071, px);
	float bow = abs(r - (0.22 + 0.08 * facet * facet));
	float arch = peak(bow, 1.11 * px) + peak(bow + 0.013, px);
	float clasp = abs(v.x - 0.255) + 1.35 * across;
	float gem = peak(clasp - 0.023, px * 1.32) + peak(clasp, 0.0073);
	float edge_line = peak(v.x - 0.443, px * 0.91) + 0.5 * peak(v.x - 0.436, px * 0.83);
	float pulse = peak(blade - (1.0 - open), 0.25) * charge;
	float carving = ((0.59 * bevel + gem * 1.18) * edge + 0.41 * arch + 0.51 * edge_line);
	float lacquer = peak(groove, 0.014) * foot * edge * (0.43 + 0.69 * pulse);
	float mold = reveal * foot * (1.0 - smoothstep(0.457, 0.483, r));
	base = wash(base, tint, mold * (lacquer + 0.14 * sq(1.0 - facet)));
	base = wash(base, mix(ivory(), pearl, edge), mold * carving * (0.74 + pulse * 1.34));
	// Fire travels outwards inside each engraving, becoming a broad
	// plume of star dust beyond the outer ring.
	float height = max(0.0, v.x - 0.392);
	float thrust = 0.63 * after + 0.54 * spread + 0.093 * t;
	float flow = v.x - thrust;
	vec2 wind = vec2(flow * 4.31, v.y * 11.54 + 0.66 * sin(flow * 6.31 + float(slot)));
	float swirl = fbm(wind, float(slot));
	float filigree = cloud_noise(wind * 3.56 + 3.26 * swirl);
	float hair = cloud_noise(wind * vec2(5.11, 22.47) + filigree * 3.12 + swirl * 6.41);
	float beam = cloud_noise(axis * 101.0 + 0.29 * t);
	float spike = cloud_noise(axis * 24.3 + 1.17 * flow);
	float shaft = cloud_noise(axis * 264.0 - 0.18 * t);
	float over = 0.13 + sq(shaft) * 0.33 + sq(beam) * 0.57 + sq(spike) * 0.52;
	float deviate = v.y + (swirl - 0.48) * (0.027 + 0.36 * height) + (filigree - 0.49) * 0.053;
	float taper = peak(deviate, 0.030 + height * 0.37 + 0.013 * spike);
	float vein = 0.5 + 0.50 * sin(deviate * 205.0 - 2.63 * hair - 3.19 * swirl);
	float cloud = taper * (0.14 + 0.36 * filigree + 0.39 * hair + 0.59 * swirl);
	float stem = peak(v.y, 0.018 + 0.04 * height);
	float stream = peak(v.y, 0.0027 + px) + 0.52 * peak(deviate, 0.0055);
	float spark = spindrift(wind * vec2(6.33, 7.42), vec2(0.17, 0.077), 47.0 + float(slot));
	float edge_glow = peak(r - 0.446, 0.044);
	float outside = smoothstep(0.395, 0.475, r);
	float advancing = smoothstep(-0.11, 0.02, spread * 0.87 - height);
	float jets = edge * foot * (0.26 * pulse + 0.63 * charge * edge_glow + (0.83 * burst + 0.72 * tail) * advancing);
	float power = jets * (0.19 + 0.81 * outside) * (0.75 + 0.25 * night);
	float ambient = (over + 0.37 * vein) * cloud + 0.76 * stem + 0.36 * edge_glow;
	float fire = spark + 0.65 * stream + 0.44 * sq(cloud) * (0.63 + 0.51 * vein) + 0.26 * sq(over) * stem;
	base = wash(base, tint, power * ambient);
	base = wash(base, pearl, power * fire);
	// A tightening front touches the rim just before the outward impulse.
	float inner = 0.444 + 0.47 * (1.0 - open);
	float leading = r - (0.183 + 1.64 * after) - spread * 0.021 * (beam - 0.47);
	float front = peak(leading, 0.011) + 0.63 * peak(leading + 0.034, 0.0046);
	float wave = bell(leading, 0.23) * (0.22 + 0.31 * sq(over));
	float collapsing = (0.57 * peak(r - inner, 0.006) + 0.24 * peak(r - inner, 0.046) * over) * charge;
	float ring = edge_glow * (0.47 * pulse + 0.77 * burst + 0.34 * tail);
	float flare = burst * (0.31 * peak(r - 0.23, 0.112) + 0.67 * wave + front);
	base = wash(base, mix(dawn(), tint, 0.82 * edge), ring + 0.93 * flare + collapsing);
	base = wash(base, mix(ivory(), pearl, edge), flare * 0.73 + 0.31 * ring + 0.52 * collapsing);
	float filament = 0.42 * peak(r - 0.415, 1.25 * px) + 0.77 * peak(r - 0.463, px);
	base = wash(base, mix(ivory(), dawn(), 0.33), shut * shaping.w * (filament + 0.31 * mold * carving));
	base = wash(base, void_ink(), 0.21 * bell(r - 0.438, 0.020) * (burst + charge));
	// Keep the eight inscriptions legible through the shock front and
	// leave their centers fixed while the 64 outer graduations turn.
	float letters = bell(length(vec2(v.x - 0.352, v.y * 1.15)), 0.082);
	base = wash(base, void_ink(), letters * reveal * 0.96);
	return wash(base, mix(ivory(), pearl, 0.51), mold * peak(groove, 0.93 * px) * 0.46);
}
