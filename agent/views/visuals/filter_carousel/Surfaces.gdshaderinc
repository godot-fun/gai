// Optical filters

// A wave supplies its slope and the three independent coefficients of
// its Hessian. Analytic derivatives keep thin highlights continuous under zoom.
void add_wave(inout vec2 slope, inout vec3 h, vec2 q, vec2 wave, float amplitude, float phase) {
	float arg = dot(q, wave) + phase;
	slope += wave * (amplitude * sin(arg));
	h += wave.xyx * wave.xyy * (amplitude * cos(arg));
}

// Evaluate the determinant of I + eta * H for three wavelengths. A small
// projected area means more refracted light per pixel. Integrate the finite
// beam width rather than taking a singular reciprocal at a fold.
vec3 refractive_sheet(vec2 uv, vec2 size) {
	float broad = plate_at(uv, 4.9);
	float t = signal_time;
	float phase = 0.49 * t + 0.21 * sin(0.61 * t);
	float swell = 0.074 * sin(0.83 * t);
	vec2 q = uv * size / 22.0;
	vec2 slope = vec2(0.0);
	vec3 h = vec3(0.0);
	// Interference changes the curvature as the longer swell overtakes
	// the counter-propagating ripples. A deeper layer spreads the same rays.
	add_wave(slope, h, q, vec2(0.68, 0.84), 0.87 + swell, phase);
	add_wave(slope, h, q, vec2(-0.89, 0.51), 0.98 - swell, 1.71 - 0.41 * t);
	add_wave(slope, h, q, vec2(1.18, 0.12), 0.38, 0.41 + 0.55 * t);
	add_wave(slope, h, q, vec2(-0.3, 1.46), 0.24, 0.87 - 0.72 * t);
	add_wave(slope, h, q, vec2(1.37, -1.15), 0.095, 1.77 + 0.86 * t);
	add_wave(slope, h, q, vec2(0.34, -0.26), 0.91, 3.1 - 0.32 * t);
	add_wave(slope, h, q, vec2(-1.84, -0.72), 0.036, 0.99 * t);
	float swell_depth = sin(dot(q, vec2(0.21, 0.16)) - 0.63 * t + 0.4 * slope.x);
	vec3 eta = vec3(1.45, 1.55, 1.64) + 0.26 * broad + 0.18 * swell_depth;

	vec3 area = 1.0 + eta * (h.x + h.y) + eta * eta * (h.x * h.y - h.z * h.z);
	vec3 beam = 0.088 + 0.42 * min(fwidth(area) * pattern_scale, vec3(1.0));
	vec3 caustic = beam * inversesqrt(beam * beam + area * area);
	float scatter_area = 1.0 + 1.17 * (h.x + h.y) + 1.3689 * (h.x * h.y - h.z * h.z);
	float scatter = 0.22 * inversesqrt(0.0484 + scatter_area * scatter_area);
	vec2 ray = slope * (18.5 + 3.4 * swell_depth) / size;
	float refraction = plate_at(uv + ray, 2.21);
	float sheen = pow(clamp(slope.x * 0.29 + slope.y * 0.23 + 0.37, 0.0, 1.0), 4.0);
	float depth = 0.5 + 0.5 * sin(0.42 * q.y - 0.62 * q.x + 0.95 * slope.x - 0.67 * t);
	float pool = 0.036 + 0.15 * depth + 0.084 * scatter + 0.16 * broad + 0.33 * refraction + 0.37 * caustic.g + 0.14 * sheen;
	vec3 deep = stock(vec3(0.004, 0.047, 0.19), vec3(0.93, 1.0, 0.96));
	vec3 shallow = stock(vec3(0.089, 0.99, 0.86), vec3(0.005, 0.43, 0.63));
	vec3 color = mix(deep, shallow, min(1.0, pool));
	vec3 focus = (0.13 + 0.32 * caustic) * caustic * (0.97 + 0.31 * swell_depth);
	return color + stock(focus, -focus.bgr);
}

const float FLUTE_PITCH = 38.0;

vec2 flute_light(vec2 uv) {
	float t = signal_time;
	float depth = sin(1.17 * t - 5.6 * uv.y + 3.6 * uv.x);
	float incidence = 0.77 * sin(0.93 * t - 4.7 * uv.x) + 0.23 * cos(1.42 * t + 3.3 * uv.y);
	return vec2(incidence, depth);
}

// Keep the seams fixed and bow the normal inside each rib. The view
// through the glass, the front reflection and the internal reflection
// traverse different optical paths when the incidence angle changes.
vec3 fluted_glass(vec2 uv, vec2 size) {
	float t = signal_time;
	float x = fract(uv.x * size.x / FLUTE_PITCH) - 0.5;
	vec2 light = flute_light(uv);
	float incidence = light.x;
	float depth = light.y;
	float normal_x = x * 1.96 + 0.21 * depth * (1.0 - 4.0 * x * x);
	float normal_z = sqrt(max(0.0, 1.0 - normal_x * normal_x));
	float bend = normal_x * (1.0 - 0.44 * normal_z) + 0.34 * incidence * normal_z;
	vec2 ray = vec2(FLUTE_PITCH * bend * (0.97 + 0.33 * depth), 12.5 * (normal_z - 0.5 + incidence)) / size;
	vec3 refraction = vec3(plate_at(uv - ray * 1.12, 2.34), plate_at(uv - ray, 2.25), plate_at(uv - ray * 0.87, 2.1));
	float wide = plate_at(uv, 5.3);
	float tilt = uv.y - 0.52 * uv.x + 0.19 * sin(t + 1.9 * uv.x) - 0.083 * incidence;
	float rim = pow(1.0 - normal_z, 2.0);
	float ridge = exp(-abs(normal_x + 0.53 - 0.41 * incidence) * 18.0);
	float internal = exp(-abs(normal_x - 0.52 + 0.25 * depth) * 12.0);
	float beam = exp(-abs(tilt - 0.28 - 0.1 * bend) * 6.1);
	vec3 spectrum = 0.5 + 0.5 * cos(17.0 * normal_x + tilt * 8.0 + 2.0 * incidence + vec3(0.0, 2.1, 4.19));
	vec3 tint = mix(vec3(0.014, 0.18, 0.28), vec3(0.21, 0.75, 0.76), 0.12 + 0.24 * normal_z + 0.34 * bend);
	vec3 lens = tint + refraction * 0.44 + 0.18 * wide;
	lens += beam * mix(vec3(0.94, 0.52, 0.14), spectrum, 0.57) * (0.63 + 0.45 * bend);
	vec3 shine = vec3(1.0, 0.95, 0.78) * (rim + 0.54 * ridge + 0.18 * beam) + vec3(0.09, 0.22, 0.3) * internal;
	vec3 daylight = mix(vec3(0.21, 0.55, 0.68), vec3(0.98, 0.82, 0.52), 0.46 + 0.51 * bend + 0.27 * sin(uv.y * 4.51 + uv.x * 3.8 + 1.73 * depth));
	daylight -= 0.39 * refraction + 0.23 * wide;
	daylight += 0.64 * shine + beam * (spectrum - 0.35) * 0.42;
	return stock(lens + shine, daylight);
}

const vec2 LENS_CENTRE = vec2(0.68, 0.56);

float lens_focus(float radius, float theta, out float travel) {
	travel = 0.97 * signal_time - 6.4 * radius;
	return 0.63 * sin(travel) + 0.37 * sin(1.32 * signal_time + 2.0 * theta + 2.8 * radius);
}

// An off-axis Fresnel cut forms narrow reflective and broad transmissive
// faces on every groove. Bounded normal and azimuth at the optical centre.
vec3 fresnel_lens(vec2 uv, vec2 size) {
	vec2 p = (uv - LENS_CENTRE) * size;
	float r = length(p);
	float theta = azimuth(p);
	vec2 axis = p / max(0.1, r);
	float scale = min(size.x, size.y);
	// Focus changes the prismatic angle within each concentric facet.
	// Both ends stay attached to the groove even at maximum deflection.
	float t = signal_time;
	float travel;
	float focus = lens_focus(r / scale, theta, travel);
	float groove = (r + 0.00052 * r * r) / 27.0;
	float ramp = fract(groove);
	float prism_face = ramp + 0.79 * focus * ramp * (1.0 - ramp);
	vec2 ray = axis * (r * (0.081 + 0.046 * focus) + 29.0 * (prism_face - 0.5)) / size;
	vec3 image = vec3(plate_at(uv - 1.12 * ray, 2.5), plate_at(uv - ray, 2.5), plate_at(uv - 0.88 * ray, 2.5));
	float tilt = 0.24 * t + 0.23 * sin(0.74 * t);
	float angle = theta - tilt + 0.57 * prism_face + 0.32 * r / scale + 0.19 * image.g + 0.22 * focus;
	float glint = pow(abs(cos(angle + 0.66)), 13.0 - 4.2 * focus);
	float secondary = pow(abs(cos(angle - 0.91 + 0.24 * cos(travel))), 20.0);
	float edge = exp(-min(ramp, 1.0 - ramp) * 25.0);
	float groove_light = (1.0 - prism_face) * 0.16 + (0.28 + 0.14 * focus) * edge;
	vec3 bands = 0.49 + 0.51 * cos(11.0 * angle + vec3(0.0, 2.1, 4.19) + 0.028 * r + 2.3 * focus);
	vec3 prism = glint * (0.14 + 0.64 * bands) + secondary * vec3(0.73, 0.37, 0.15);
	vec3 base = vec3(0.066, 0.051, 0.17) + groove_light * vec3(0.64, 0.73, 0.91) + 0.34 * image;
	float iris = smoothstep(0.0, 8.0, r);
	vec3 daylight = vec3(0.983, 0.964, 1.0) - 0.85 * base - 0.44 * (glint + secondary) + 0.56 * prism;
	return stock((base + prism) * iris, mix(vec3(0.96, 0.91, 1.0), daylight, iris));
}

// Reflective and woven materials

vec2 pane_light(vec2 key, float seed) {
	float sun = sin(0.38 * key.x + 0.45 * key.y - 1.24 * signal_time + 1.19 * seed);
	float bank = cos(-0.51 * key.x + 0.27 * key.y - 0.97 * signal_time + 3.38 * seed);
	return vec2(bank, sun);
}

// Measure the distance to the bisector of the two closest pane centres.
// The lead came has a dark solder channel, a rounded lip and a bevel in glass.
vec3 leaded_glass(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	vec2 q = p / 34.0;
	q += 0.28 * vec2(sin(q.y * 0.81), sin(q.x * 0.61));
	vec2 grid = floor(q);
	float nearest = 9.0;
	float next = 10.0;
	vec2 axis = vec2(0.0);
	vec2 other = vec2(0.0);
	vec2 key = vec2(0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 id = grid + vec2(float(x), float(y));
			vec2 ray = id + 0.5 + 0.84 * (vec2(random_noise(id), random_noise(id + 39.0)) - 0.5) - q;
			float d = dot(ray, ray);
			if (d < nearest) {
				next = nearest;
				other = axis;
				nearest = d;
				axis = ray;
				key = id;
			} else if (d < next) {
				next = d;
				other = ray;
			}
		}
	}
	float dist = 17.0 * (next - nearest) / max(0.08, length(other - axis));
	float seed = random_noise(key + 8.0);
	// Keep the lead and pigment locked to each pane. The back-light
	// refracts through a rippled interior and a separately polished bevel.
	float t = signal_time;
	float az = 0.84 * sin(0.82 * t) + 0.56 * cos(1.21 * t + 3.1 * uv.y);
	vec2 lamp = vec2(sin(az - 0.62), -cos(az - 0.62));
	vec2 light_path = pane_light(key, seed);
	float bank = light_path.x;
	float sun = light_path.y;
	float light = plate_at(uv + 21.0 * axis / size, 3.26);
	float broad = plate_at(uv, 5.0);
	vec2 flow = turn(p, seed * 3.14159);
	float glass = fractal_noise(flow * vec2(0.041, 0.134) + seed * 14.0);
	vec2 path = 9.6 * lamp + 11.3 * sun * axis + 5.9 * light_path;
	float stria = value_noise((flow + path) * vec2(0.034, 0.16) + 2.2 * glass);
	float through = plate_at(uv + (17.0 * axis + path) / size, 2.65);
	float curve = dot(axis, lamp) + 0.36 * (glass - 0.5);
	float flare = exp(-abs(curve - 0.43 * bank) * 7.4) * (0.51 + 0.36 * sun);
	float hue = value_noise(key * 0.18) + 0.21 * (seed - 0.5) + 0.149 * light;

	vec3 jewel = mix(vec3(0.08, 0.11, 0.79), vec3(0.014, 0.76, 0.88), smoothstep(0.16, 0.47, hue));
	jewel = mix(jewel, vec3(0.019, 0.61, 0.38), smoothstep(0.45, 0.56, hue));
	jewel = mix(jewel, vec3(1.0, 0.53, 0.053), smoothstep(0.55, 0.7, hue));
	jewel = mix(jewel, vec3(0.89, 0.054, 0.16), smoothstep(0.66, 0.8, hue));
	float direction = dot(normalize(other - axis), lamp);
	float bevel = exp(-abs(dist - 1.97) * 0.84);
	float transmit = 0.19 + 0.42 * seed + 0.43 * glass + 0.25 * light + 0.27 * through + 0.15 * broad;
	transmit += 0.49 * curve + 0.24 * sun + 0.16 * bank + 0.29 * stria;
	vec3 pane = jewel * transmit + 0.38 * bevel * direction + 0.34 * pow(glass, 4.0);
	pane += flare * (0.12 + 0.72 * stria * stria) * mix(vec3(1.0), jewel, 0.38);
	pane = stock(pane * 0.87, mix(vec3(1.0, 0.93, 0.79), pane, 0.74));
	vec3 solder = vec3(0.043, 0.032, 0.074) + 0.42 * max(0.0, direction) * exp(-abs(dist - 0.61) * 3.1);
	return mix(solder, pane, smoothstep(0.77, 1.69, dist));
}

// Fractures cross a slower translucent mineral field. Sample the fine
// quartz seam separately from the surrounding metallic inclusion.
vec3 stone(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	vec2 axis = turn(p, -0.53);
	float density = plate_at(uv, 4.3);
	float soft = plate_at(uv, 6.2);
	vec2 q = axis * vec2(0.004, 0.0068);
	float crystal = fractal_noise(q * 5.7);
	float bed = fractal_noise(q + 0.16 * crystal);
	float drift = fractal_noise(q * 0.82 + vec2(bed, crystal * 0.23) + 17.0);
	float strata = 0.78 * bed + 0.38 * drift + 0.18 * soft + 0.095 * density;
	float inclusion = 0.54 * strata + 0.46 * fractal_noise(q + vec2(0.29 * crystal, 1.09 * drift));
	float fault_line = abs(inclusion - 0.56);
	float width = 0.0023 + 0.013 * pow(crystal, 2.0);
	float gold = 1.0 - smoothstep(width, width + 0.009, fault_line);
	float halo = exp(-fault_line * 23.0) * (0.16 + 0.23 * drift);
	float vein = exp(-abs(strata - 0.71) * 103.0) + 0.53 * exp(-abs(drift - 0.39) * 147.0);
	// The surface fracture holds still. Offset the deeper inclusions by
	// different amounts and attenuate the transmitted light through the stone.
	float t = signal_time;
	vec2 tilt = vec2(sin(0.77 * t), cos(0.96 * t + 0.43 * sin(0.63 * t)));
	vec2 offset = 0.31 * tilt * (1.04 - 0.54 * bed);
	float deep = fractal_noise(q * 1.89 + 1.66 * offset + vec2(drift, 0.29 * crystal));
	float quartz = fractal_noise(q * 3.1 - 0.84 * offset + vec2(0.42 * crystal, bed));
	float gleam = sin(1.24 * t + 2.62 * q.x - 1.83 * q.y + 3.3 * bed);
	float inner = smoothstep(0.27, 0.82, deep + 0.15 * gleam + 0.14 * (quartz - 0.5));
	float curve = smoothstep(0.23, 0.83, strata) + 0.39 * (crystal - 0.5) + 0.49 * (inner - 0.5);
	vec3 jade = stock(mix(vec3(0.008, 0.042, 0.063), vec3(0.035, 0.39, 0.31), curve),
		mix(vec3(0.27, 0.55, 0.51), vec3(0.96, 0.97, 0.82), curve));
	float fibre = exp(-abs(quartz - 0.54) * 32.0) * inner;
	vec3 depths = vec3(0.21, 0.32, 0.25) * ((inner - 0.44) * (0.48 + 0.62 * drift) + 0.53 * fibre);
	float shine = 0.5 + 0.5 * sin(axis.x * 0.018 + 10.0 * bed + 1.61 * t + 1.52 * tilt.y * q.y);
	jade += 0.21 * vein + stock(depths, 0.67 * depths) + stock(vec3(halo), vec3(-halo)) * (0.58 + 0.81 * shine);
	vec3 gilding = mix(vec3(0.56, 0.21, 0.024), vec3(1.0, 0.922, 0.52), 0.79 * shine + 0.34 * crystal);

	float rim = exp(-abs(fault_line - width) * 275.0);
	float polish = value_noise(p * vec2(0.12, 0.4)) - 0.5;
	gilding += 0.38 * rim * shine + 0.24 * polish - 0.17 * smoothstep(width, width + 0.009, fault_line);
	return mix(jade, gilding, gold);
}

// The damask is woven on a staggered diamond repeat. A lobed medallion,
// two ogee borders and the connecting ribs select the metallic weft.
vec2 jacquard(vec2 point, float tone) {
	vec2 p = point / vec2(171.0, 217.0);
	vec2 a = fract(p) - 0.5;
	vec2 b = fract(p + 0.5) - 0.5;
	vec2 cell = abs(a.x) + abs(a.y) < 0.5 ? a : b;
	vec2 q = 2.0 * abs(cell);
	float u = q.x + q.y + 0.074 * sin(6.283185 * (q.x + q.y)) + 0.086 * sin(3.14159 * (q.x + q.y)) * cos(6.283185 * q.x);
	float frame = 1.0 - smoothstep(0.01, 0.042, min(abs(u - 0.92), abs(u - 0.762)));
	float angle = azimuth(q);
	float radius = length(q);
	float flower = radius + 0.072 * cos(angle * 8.0) - 0.067 * tone;
	float rim = 1.0 - smoothstep(0.016, 0.069, abs(flower - 0.432));
	float petals = smoothstep(0.38, 0.64, cos(angle * 8.0)) * (1.0 - smoothstep(0.29, 0.36, radius));
	float link = (1.0 - smoothstep(0.029, 0.069, min(q.x, q.y))) * smoothstep(0.48, 0.67, radius);
	return vec2(max(max(frame, rim), max(petals, link)), smoothstep(0.47, 0.61, u) - smoothstep(0.78, 0.92, u));
}

// Five-harness satin. Gold reverses the floats. A crest lights the
// length of one thread and falls into shadow across the crossing thread.
vec3 satin_sample(vec2 p, float tone, float wash, vec2 tilt) {
	vec2 grid = p / 3.0;
	vec2 cell = floor(grid);
	vec2 local = fract(grid) - 0.5;
	vec2 motif = mix(jacquard((cell + 0.5) * 3.0, tone), jacquard(p, tone), 0.62);
	float warp = step(1.0, mod(cell.x + 2.0 * cell.y, 5.0));
	warp = mix(warp, 1.0 - warp, smoothstep(0.33, 0.67, motif.x));
	float across = mix(local.y, local.x, warp);
	float along = mix(local.x, local.y, warp);
	float roundness = sqrt(max(0.0, 1.0 - 4.0 * across * across));
	float overlap = 1.0 - 0.29 * smoothstep(0.23, 0.54, abs(along));
	float light = mix(tilt.y, tilt.x, warp);
	float glint = exp(-abs(across - 0.23 * light) * 7.6);
	float twist = roundness * overlap;
	float satin = exp(-abs(0.38 - light + 0.16 * along) * 5.4);
	vec3 silk = stock(vec3(0.43, 0.019, 0.084), vec3(1.0, 0.82, 0.56));
	vec3 gold = stock(mix(vec3(0.88, 0.38, 0.061), vec3(1.0, 0.9, 0.52), 0.5 + 0.45 * light),
		mix(vec3(0.71, 0.31, 0.027), vec3(0.54, 0.061, 0.022), 0.5 + 0.46 * light));
	float metal = motif.x * (0.88 - 0.31 * warp);
	float weave = 0.36 + 0.49 * twist + 0.29 * motif.y + 0.15 * glint + 0.29 * wash + 0.31 * tone;
	vec3 field = silk * (0.55 + 0.43 * weave - 0.15 * light * warp);
	vec3 thread = mix(field, gold, metal) * (0.47 + 0.56 * twist);
	thread += glint * (0.09 + 0.41 * metal) * vec3(1.0, 0.74, 0.36);
	thread += satin * (0.23 + 0.25 * metal) * vec3(1.0, 0.64, 0.34) * twist;
	return thread;
}

float silk_fold(vec2 p, float t, out float tension) {
	tension = 0.0094 * p.y - 0.0058 * p.x + 0.86 * t;
	return 0.014 * p.x + 0.003 * p.y + 0.89 * sin(tension) + 1.27 * t;
}

// Fold the entire weave in material coordinates. All threads and the
// jacquard pattern follow the same strain, including at fractional DPI.
vec3 brocade(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	float t = signal_time * 0.78;
	float tone = plate_at(uv, 2.4);
	float wash = plate_at(uv, 4.8);
	float tension;
	float fold = silk_fold(p, t, tension) + 0.43 * wash;
	float fine = 2.36 * fold - 0.72 * t + 1.1 * sin(tension);
	vec2 tilt = vec2(0.76 * cos(fold) + 0.24 * cos(fine), 0.73 * cos(tension) + 0.27 * sin(fold));
	p += vec2(8.3 * sin(fold) + 1.85 * sin(fine), 5.6 * sin(tension) + 2.6 * cos(fold));
	// Integrate a deformed pixel footprint. The eight stratified samples
	// move with the folds, especially where several thread ends meet.
	vec2 dx = dFdx(p);
	vec2 dy = dFdy(p);
	vec3 thread = vec3(0.0);
	for (int i = 0; i < 4; i++) {
		vec2 pair = surface_sample(i);
		vec2 offset = pair.x * dx + pair.y * dy;
		thread += satin_sample(p + offset, tone, wash, tilt) + satin_sample(p - offset, tone, wash, tilt);
	}
	thread *= 0.125;

	thread *= 0.94 + 0.21 * tilt.x - 0.089 * tilt.y;
	return stock(thread + vec3(0.05, 0.011, 0.026), mix(vec3(1.0, 0.91, 0.8), thread, 0.82) - 0.16 * wash);
}

vec2 chrome_slope(vec2 q) {
	return vec2(cos(2.1 * q.x + sin(1.98 * q.y - 0.32 * signal_time)), sin(2.24 * q.y + 0.96 * cos(q.x * 1.33 + 0.38 * signal_time)));
}

// A smoothly warped liquid normal reflects broad studio lights, the dark
// horizon, and a displaced copy of the underlying screen. The Fresnel rim
// stays bright even where a grazing view turns the reflected image away.
vec3 liquid_chrome(vec2 uv, vec2 size) {
	vec2 q = uv * size / 124.0;
	float tone = plate_at(uv, 5.3);
	vec2 gradient = plate_gradient(uv, 12.0 / size, 4.54);
	// Advect the surface normal with a slower cross-current. The shorter
	// waves tighten on the inside of a fold and stretch across the outside.
	float t = signal_time;
	vec2 current = vec2(sin(1.19 * q.y - 0.54 * q.x + 0.44 * t), cos(0.78 * q.x + 0.41 * q.y - 0.36 * t));
	vec2 warp = vec2(sin(1.7 * q.y + 0.87 * q.x + 0.32 * t), cos(1.52 * q.x - 0.38 * q.y - 0.26 * t));
	q += 0.35 * warp + 0.24 * current + 0.45 * tone;
	float pull = 0.52 * sin(0.62 * t + q.y - q.x);
	vec2 slope = chrome_slope(q);
	slope += 0.28 * vec2(sin(2.9 * q.x - 1.5 * q.y + pull), cos(q.x + 3.4 * q.y + 0.47 * t));
	vec3 normal = normalize(vec3((0.65 + 0.083 * pull) * slope + 0.89 * gradient, 1.0));
	vec3 ray = reflect(vec3(0.0, 0.0, -1.0), normal);
	float view = plate_at(uv + 115.0 * ray.xy / size, 3.8);
	float horizon = ray.y + 0.29 * ray.x - 0.061 + 0.32 * view;

	vec3 sky = mix(vec3(0.028, 0.06, 0.13), vec3(0.65, 0.87, 1.0), smoothstep(-0.42, 0.31, horizon));
	vec3 floor_light = mix(vec3(0.83, 0.6, 0.45), vec3(0.024, 0.032, 0.09), smoothstep(0.26, 0.88, horizon));
	vec3 color = mix(sky, floor_light, smoothstep(0.33, 0.39, horizon));
	float softbox = exp(-abs(ray.x + 0.42 * ray.y - 0.71) * 13.0);
	float edge = horizon + 0.44 - 0.08 * ray.z;
	float width = 0.038 + 0.28 * min(fwidth(edge), 0.32);
	float ribbon = exp(-abs(edge) / width) * 0.043 / width;
	float bounce = exp(-abs(ray.x - 0.31 * ray.y + 0.79) * 9.3);
	float fresnel = pow(1.0 - normal.z, 2.0);
	color += vec3(0.091, 0.19, 0.31) * bounce;
	color += (0.65 * softbox + 0.85 * ribbon + 0.66 * fresnel) * vec3(0.94, 0.96, 1.0);
	return stock(0.76 * color, mix(vec3(0.95, 0.97, 1.0), color, 0.74));
}

// A changing grating direction blazes a different spectral band. Only the
// area close to the diffraction order leaves the neutral silver substrate.
vec3 diffraction(vec2 uv, vec2 size) {
	vec2 p = turn(uv * size, 0.51);
	float exposure_value = plate_at(uv, 4.25);
	float t = signal_time;
	float roll = p.x * 0.012 + 1.03 * sin(p.y * 0.016) + exposure_value;
	float crease = 0.017 * p.x - 0.003 * p.y;
	float tilt = sin(1.07 * t - 0.006 * p.x + 0.004 * p.y);
	float flex = cos(0.82 * t + 0.012 * p.y + 0.62 * sin(roll));
	float bend = 0.5 + 0.5 * sin(roll + 0.106 * flex);
	float ribbon = p.y + 57.0 * bend + 23.0 * sin(crease + 0.087 * tilt);
	float band = ribbon / 69.0;
	float seam = fract(band + 0.5) - 0.5;
	float feather = 0.83 * fwidth(band) + 0.004;
	float edge = smoothstep(-feather, feather, seam);
	float flute = seam + 1.0 - edge;
	float ruling_a = engraved_line(ribbon, 5.75, 0.69);
	float ruling_b = engraved_line(p.x - 19.0 * sin(p.y * 0.029) + 0.3 * ribbon + 2.1 * flex, 6.9, 0.61);
	float cut = abs(mod(floor(band + 0.5), 2.0) + edge - 1.0);
	float strokes = mix(ruling_a, ruling_b, cut);
	// A tilt reveals opposite diffraction orders on alternating cuts.
	// Narrow peaks expose the bare silver again between spectral bands.
	float blaze = mix(0.205 * tilt + 0.086 * flex, 0.17 * flex - 0.182 * tilt, cut);
	float order = 1.47 * uv.x - 0.82 * uv.y + 0.22 * bend + 0.17 * cut + 0.18 * exposure_value + blaze;
	float offset = fract(order) - 0.5;
	float envelope = exp(-offset * offset * 22.0);
	vec3 spectrum = 0.5 + 0.5 * cos(12.56637 * offset + vec3(0.0, 2.1, 4.19));
	float silver = 0.065 + 0.32 * flute + 0.21 * exposure_value + 0.27 * strokes + 0.069 * flex;
	vec3 foil = vec3(0.84, 0.91, 1.0) * silver;
	foil += envelope * (spectrum - 0.21) * (0.36 + 0.54 * strokes);
	float flash = exp(-abs(offset + 0.16) * 51.0) * (0.19 + 0.49 * strokes);
	return stock(foil, 0.97 - foil.brg * 0.71) + flash;
}
