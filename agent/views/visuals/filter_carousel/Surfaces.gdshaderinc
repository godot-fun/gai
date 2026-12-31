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
	float phase = signal_time * 0.39 + 0.22 * activity;
	vec2 q = uv * size / 22.0;
	vec2 slope = vec2(0.0);
	vec3 h = vec3(0.0);
	add_wave(slope, h, q, vec2(0.68, 0.84), 0.87, phase);
	add_wave(slope, h, q, vec2(-0.89, 0.51), 0.98, 1.71 - phase * 0.73);
	add_wave(slope, h, q, vec2(1.18, 0.12), 0.38, 0.41 + phase * 0.36);
	add_wave(slope, h, q, vec2(-0.3, 1.46), 0.24, 0.87 - phase);
	add_wave(slope, h, q, vec2(1.37, -1.15), 0.095, 1.77 + phase * 0.57);
	vec3 eta = vec3(1.48, 1.56, 1.63) + 0.26 * broad;
	vec3 area = 1.0 + eta * (h.x + h.y) + eta * eta * (h.x * h.y - h.z * h.z);
	vec3 beam = 0.088 + 0.42 * min(fwidth(area) * pattern_scale, vec3(1.0));
	vec3 caustic = beam * inversesqrt(beam * beam + area * area);
	vec2 ray = slope * 18.5 / size;
	float refraction = plate_at(uv + ray, 2.21);
	float sheen = pow(clamp(slope.x * 0.29 + slope.y * 0.23 + 0.37, 0.0, 1.0), 4.0);
	float depth = 0.5 + 0.5 * sin(0.42 * q.y - 0.62 * q.x + 0.95 * slope.x);
	float pool = 0.06 + 0.13 * depth + 0.16 * broad + 0.33 * refraction + 0.39 * caustic.g + 0.14 * sheen;
	vec3 deep = stock(vec3(0.004, 0.047, 0.19), vec3(0.93, 1.0, 0.96));
	vec3 shallow = stock(vec3(0.089, 0.99, 0.86), vec3(0.005, 0.43, 0.63));
	vec3 color = mix(deep, shallow, min(1.0, pool));
	vec3 focus = (0.13 + 0.28 * caustic) * caustic;
	return color + stock(focus, -focus.bgr);
}

// A phase plate converts amplitude gradients into false colour. Sample the
// height difference along both axes, then use its direction as an analyser.
vec3 phase_plate(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	float broad = plate_at(uv, 4.8);
	vec2 tilt = plate_gradient(uv, 17.0 / size, 2.7);
	vec2 field = p * 0.0087;
	float tension = fractal_noise(field + 0.62 * broad);
	float warp = 0.78 * sin(field.y * 1.56) + 0.57 * sin(field.x + 0.61 * field.y) + tension * 1.3;
	vec2 strain = vec2(cos(2.3 * field.x + warp), sin(1.9 * field.y - warp));
	// The crossed analyser suppresses light along the stress axes. Use
	// the double-angle identity so an unstressed point has no singularity.
	vec2 stress = 0.24 * strain + 0.49 * tilt / (1.0 + 2.5 * length(tilt));
	float delay = 53.0 * (length(stress) + 0.11 * broad) + 3.5 * tension;
	vec2 axes = vec2(stress.x * stress.x - stress.y * stress.y, 2.0 * stress.x * stress.y);
	float analyser = turn(axes, 0.28 * signal_time).y / (dot(stress, stress) + 0.003);
	float transmission = 0.092 + 0.69 * analyser * analyser;
	vec3 bands = 0.5 - 0.5 * cos(delay * vec3(0.81, 0.96, 1.174)) / (1.0 + 0.28 * fwidth(delay) * pattern_scale);
	vec3 dye = bands.r * vec3(0.89, 0.25, 0.24) + bands.g * vec3(0.07, 0.75, 0.57) + bands.b * vec3(0.35, 0.35, 0.94);
	vec3 negative = vec3(0.055, 0.036, 0.12) + dye * transmission;
	vec3 positive = vec3(1.0, 0.92, 0.98) - (1.0 - 0.93 * dye) * (0.19 + 0.8 * transmission);
	return stock(negative, positive);
}

// Refract the source through parallel cylindrical flutes. The three
// wavelengths leave at slightly different angles on either side of a rib.
vec3 fluted_glass(vec2 uv, vec2 size) {
	float pitch = 38.0;
	float x = fract(uv.x * size.x / pitch) - 0.5;
	float normal_x = x * 1.96;
	float normal_z = sqrt(max(0.0, 1.0 - normal_x * normal_x));
	float bend = normal_x * (1.0 - 0.44 * normal_z);
	vec2 ray = vec2(pitch * bend * 0.92, 7.5 * (normal_z - 0.5)) / size;
	vec3 refraction = vec3(plate_at(uv - ray * 1.12, 2.34), plate_at(uv - ray, 2.25), plate_at(uv - ray * 0.87, 2.1));
	float wide = plate_at(uv, 5.3);
	float tilt = uv.y - 0.52 * uv.x + 0.076 * sin(signal_time * 0.42);
	float rim = pow(1.0 - normal_z, 2.0);
	float ridge = exp(-abs(x + 0.298 - 0.081 * sin(tilt * 6.3)) * 43.0);
	float beam = exp(-abs(tilt - 0.28 - 0.1 * bend) * 6.1);
	vec3 spectrum = 0.5 + 0.5 * cos(34.0 * x + tilt * 8.0 + vec3(0.0, 2.1, 4.19));
	vec3 tint = mix(vec3(0.014, 0.18, 0.28), vec3(0.21, 0.75, 0.76), 0.12 + 0.24 * normal_z + 0.34 * bend);
	vec3 lens = tint + refraction * 0.44 + 0.18 * wide;
	lens += beam * mix(vec3(0.94, 0.52, 0.14), spectrum, 0.57) * (0.63 + 0.45 * bend);
	vec3 shine = vec3(1.0, 0.95, 0.78) * (rim + 0.52 * ridge + 0.18 * beam);
	vec3 daylight = mix(vec3(0.64, 0.82, 0.91), vec3(0.96, 0.87, 0.68), 0.48 + 0.45 * bend);
	daylight -= 0.39 * refraction + 0.23 * wide;
	daylight += 0.54 * shine + beam * (spectrum - 0.61) * 0.26;
	return stock(lens + shine, daylight);
}

// An off-axis Fresnel cut forms narrow reflective and broad transmissive
// faces on every groove. Bounded normal and azimuth at the optical centre.
vec3 fresnel_lens(vec2 uv, vec2 size) {
	vec2 p = (uv - vec2(0.68, 0.56)) * size;
	float r = length(p);
	float theta = azimuth(p);
	vec2 axis = p / max(0.1, r);
	float scale = min(size.x, size.y);
	float groove = (r + 0.00052 * r * r) / 27.0;
	float ramp = fract(groove);
	vec2 at = uv - axis * (0.081 * r + 22.0 * (ramp - 0.5)) / size;
	float view = plate_at(at, 2.5);
	float angle = theta - 0.22 * signal_time + 0.51 * ramp + 0.32 * r / scale + 0.19 * view;
	float glint = pow(abs(cos(angle + 0.66)), 14.0);
	float secondary = pow(abs(cos(angle - 0.91)), 23.0);
	float edge = exp(-min(ramp, 1.0 - ramp) * 25.0);
	float groove_light = (1.0 - ramp) * 0.16 + 0.29 * edge;
	vec3 bands = 0.49 + 0.51 * cos(11.0 * angle + vec3(0.0, 2.1, 4.19) + 0.028 * r);
	vec3 prism = glint * (0.14 + 0.64 * bands) + secondary * vec3(0.73, 0.37, 0.15);
	vec3 base = vec3(0.066, 0.051, 0.17) + groove_light * vec3(0.64, 0.73, 0.91) + 0.34 * view;
	vec3 lens = (base + prism) * smoothstep(0.0, 8.0, r);
	return stock(lens, vec3(0.983, 0.964, 1.0) - 0.85 * base - 0.37 * (glint + secondary) + 0.51 * prism);
}

// Pass a sharp core, a coloured tube and a diffuse halo through the same
// folded coordinates. Their folds bend where contrast changes on the source.
vec3 neon(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	float diffuse = plate_at(uv, 5.7);
	float line = plate_at(uv, 3.4);
	float rim = length(plate_gradient(uv, 2.4 / size, 1.8));
	vec2 axis = turn(p, -0.118);
	float y = axis.y + 22.0 * diffuse;
	float x = axis.x + 0.52 * y;
	float fold = min(137.0, max(0.0, abs(fract(x / 550.0) - 0.5) * 550.0 - 64.0));
	float track = y + fold * 0.69;
	float lane = track / 154.0;
	float id = floor(lane - 0.5) + smoothstep(0.19, 0.81, fract(lane - 0.5));
	float d = abs(fract(track / 154.0) - 0.5) * 154.0;
	float rail = min(d, abs(d - 11.0 - 4.0 * diffuse));
	float contour = smoothstep(0.047, 0.22, rim);
	float bloom = 0.31 * exp(-rail * 0.04) + 0.53 * exp(-rail * 0.27);
	float core = 1.0 - smoothstep(0.45, 1.67, rail);
	float gas = 0.5 + 0.5 * sin(0.0076 * x + id * 3.17 + 0.32 * signal_time);
	vec3 tube = mix(vec3(0.05, 0.93, 1.0), vec3(1.0, 0.043, 0.39), smoothstep(0.28, 0.76, gas));
	float glow = bloom + 0.29 * line + 0.81 * contour;
	vec3 night = vec3(0.056, 0.016, 0.126) + tube * glow + vec3(0.79, 0.77, 0.82) * core;
	vec3 day = vec3(0.996, 0.917, 0.967) - (1.0 - tube * 0.64) * (0.64 * glow + 0.52 * core);
	return stock(night, day);
}

// Reflective and woven materials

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
	float light = plate_at(uv + 21.0 * axis / size, 3.26);
	float broad = plate_at(uv, 5.0);
	float glass = fractal_noise(p * vec2(0.037, 0.088) + seed * 14.0);
	float hue = value_noise(key * 0.18) + 0.21 * (seed - 0.5) + 0.149 * light;
	vec3 jewel = mix(vec3(0.08, 0.11, 0.79), vec3(0.014, 0.76, 0.88), smoothstep(0.16, 0.47, hue));
	jewel = mix(jewel, vec3(0.019, 0.61, 0.38), smoothstep(0.45, 0.56, hue));
	jewel = mix(jewel, vec3(1.0, 0.53, 0.053), smoothstep(0.55, 0.7, hue));
	jewel = mix(jewel, vec3(0.89, 0.054, 0.16), smoothstep(0.66, 0.8, hue));
	float direction = dot(normalize(other - axis), vec2(-0.6, -0.8));
	float bevel = exp(-abs(dist - 1.97) * 0.84);
	float transmit = 0.31 + 0.49 * seed + 0.33 * glass + 0.48 * light + 0.15 * broad + 0.39 * axis.y;
	vec3 pane = jewel * transmit + 0.34 * bevel * direction + 0.26 * pow(glass, 4.0);
	pane = stock(pane * 0.87, mix(vec3(1.0, 0.93, 0.79), pane, 0.74));
	vec3 solder = vec3(0.043, 0.032, 0.074) + 0.34 * max(0.0, direction) * exp(-abs(dist - 0.72) * 3.1);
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
	float width = 0.0034 + 0.016 * pow(crystal, 2.0);
	float gold = 1.0 - smoothstep(width, width + 0.009, fault_line);
	float halo = exp(-fault_line * 23.0) * (0.16 + 0.23 * drift);
	float vein = exp(-abs(strata - 0.71) * 103.0) + 0.53 * exp(-abs(drift - 0.39) * 147.0);
	float curve = smoothstep(0.23, 0.83, strata) + 0.39 * (crystal - 0.5);
	vec3 jade = stock(mix(vec3(0.008, 0.042, 0.063), vec3(0.035, 0.39, 0.31), curve),
		mix(vec3(0.4, 0.67, 0.61), vec3(0.97, 0.97, 0.79), curve));
	jade += 0.22 * vein + stock(vec3(halo), vec3(-halo));
	float shine = 0.5 + 0.5 * sin(axis.x * 0.018 + 13.0 * bed + 0.43 * signal_time);
	vec3 gilding = mix(vec3(0.63, 0.29, 0.037), vec3(1.0, 0.922, 0.52), 0.76 * shine + 0.39 * crystal);
	return mix(jade, gilding, gold);
}

// Five-harness satin. The ornament reverses the floats of warp and weft.
// Measure across each thread to shade the curved silk and the gold filament.
vec3 brocade(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	vec2 grid = p / 4.5;
	vec2 cell = floor(grid);
	vec2 local = fract(grid) - 0.5;
	float tone = plate_at((cell + 0.5) * 4.5 / size, 2.4);
	float wash = plate_at(uv, 4.8);
	vec2 axis = cell * vec2(0.112, 0.088);
	float vine = sin(axis.x + 0.95 * sin(axis.y)) * sin(axis.y - 0.97 * sin(axis.x));
	float leaf = cos(2.0 * axis.y + sin(2.0 * axis.x)) * sin(2.0 * axis.x + 1.68 * sin(axis.y));
	float pattern = vine + 0.44 * leaf + 0.73 * tone - 0.11;
	float motif = smoothstep(0.015, 0.21, pattern);
	float edging = 1.0 - smoothstep(0.042, 0.155, abs(pattern + 0.127));
	float warp = step(1.0, mod(cell.x + 2.0 * cell.y, 5.0));
	if (motif > 0.5) warp = 1.0 - warp;
	float across = mix(local.y, local.x, warp);
	float along = mix(local.x, local.y, warp);
	float roundness = sqrt(max(0.0, 1.0 - 4.0 * across * across));
	float overlap = 1.0 - 0.37 * smoothstep(0.23, 0.54, abs(along));
	float fibre = 0.85 + 0.15 * cos(15.7 * across + along * 0.94);
	float light = sin(signal_time * 0.52 + p.x * 0.012 + p.y * 0.003 + 1.7 * wash);
	float glint = exp(-abs(across - 0.21 * light) * 11.0);
	float twist = roundness * overlap * fibre;
	vec3 silk = stock(vec3(0.48, 0.046, 0.143), vec3(0.89, 0.44, 0.37));
	vec3 gold = mix(vec3(0.8, 0.29, 0.05), vec3(1.0, 0.85, 0.37), 0.57 + 0.4 * light);
	float metal = max(edging, 0.85 * motif) * (0.68 + 0.32 * (1.0 - warp));
	vec3 thread = mix(silk, gold, metal) * (0.65 + 0.36 * wash + 0.39 * tone - 0.23 * light * warp);
	thread = thread * twist + glint * (0.081 + 0.18 * motif + 0.26 * edging) * vec3(1.0, 0.78, 0.56);
	return stock(vec3(0.137, 0.018, 0.062) + thread, vec3(1.0, 0.85, 0.69) * (1.0 - 0.74 * twist) + thread * 0.68);
}

// A smoothly warped liquid normal reflects broad studio lights, the dark
// horizon, and a displaced copy of the underlying screen. The Fresnel rim
// stays bright even where a grazing view turns the reflected image away.
vec3 liquid_chrome(vec2 uv, vec2 size) {
	vec2 q = uv * size / 124.0;
	float tone = plate_at(uv, 5.3);
	vec2 gradient = plate_gradient(uv, 12.0 / size, 4.54);
	float phase = signal_time * 0.118;
	vec2 warp = vec2(sin(1.7 * q.y + 0.87 * q.x + phase), cos(1.52 * q.x - 0.38 * q.y));
	q += 0.42 * warp + 0.45 * tone;
	vec2 slope = vec2(cos(2.1 * q.x + sin(1.98 * q.y)), sin(2.24 * q.y + 0.96 * cos(q.x * 1.33 + phase)));
	slope += 0.32 * vec2(sin(2.9 * q.x - 1.5 * q.y), cos(q.x + 3.4 * q.y));
	vec3 normal = normalize(vec3(0.65 * slope + 0.89 * gradient, 1.0));
	vec3 ray = reflect(vec3(0.0, 0.0, -1.0), normal);
	float view = plate_at(uv + 115.0 * ray.xy / size, 3.8);
	float horizon = ray.y + 0.29 * ray.x - 0.061 + 0.32 * view;
	vec3 sky = mix(vec3(0.028, 0.06, 0.13), vec3(0.65, 0.87, 1.0), smoothstep(-0.42, 0.31, horizon));
	vec3 floor_light = mix(vec3(0.83, 0.6, 0.45), vec3(0.024, 0.032, 0.09), smoothstep(0.26, 0.88, horizon));
	vec3 color = mix(sky, floor_light, smoothstep(0.33, 0.39, horizon));
	float softbox = exp(-abs(ray.x + 0.42 * ray.y - 0.71) * 13.0);
	float ribbon = exp(-abs(horizon + 0.44 - 0.08 * ray.z) * 26.0);
	float fresnel = pow(1.0 - normal.z, 2.0);
	color += (0.65 * softbox + 0.85 * ribbon + 0.66 * fresnel) * vec3(0.94, 0.96, 1.0);
	return stock(0.76 * color, mix(vec3(0.95, 0.97, 1.0), color, 0.74));
}

// A changing grating direction blazes a different spectral band. Only the
// area close to the diffraction order leaves the neutral silver substrate.
vec3 diffraction(vec2 uv, vec2 size) {
	vec2 p = turn(uv * size, 0.51);
	float exposure_value = plate_at(uv, 4.25);
	float bend = 0.5 + 0.5 * sin(p.x * 0.012 + 1.03 * sin(p.y * 0.016) + exposure_value);
	float ribbon = p.y + 57.0 * bend + 23.0 * sin(0.017 * p.x - 0.003 * p.y);
	float strip = floor(ribbon / 69.0);
	float flute = fract(ribbon / 69.0);
	float ruling_a = engraved_line(ribbon, 5.75, 0.69);
	float ruling_b = engraved_line(p.x - 19.0 * sin(p.y * 0.029) + 0.3 * ribbon, 6.9, 0.61);
	float cut = mod(strip, 2.0);
	float strokes = mix(ruling_a, ruling_b, cut);
	float order = 1.47 * uv.x - 0.82 * uv.y + 0.22 * bend + 0.17 * cut + 0.18 * exposure_value + 0.061 * signal_time;
	float offset = fract(order) - 0.5;
	float envelope = exp(-offset * offset * 19.0);
	vec3 spectrum = 0.5 + 0.5 * cos(13.4 * offset + vec3(0.0, 2.1, 4.19));
	float silver = 0.06 + 0.34 * flute + 0.21 * exposure_value + 0.27 * strokes;
	vec3 foil = vec3(0.84, 0.91, 1.0) * silver;
	foil += envelope * (spectrum - 0.21) * (0.36 + 0.54 * strokes);
	float flash = exp(-abs(offset + 0.16) * 63.0) * (0.19 + 0.49 * strokes);
	return stock(foil, 0.97 - foil.brg * 0.71) + flash;
}
