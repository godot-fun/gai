// Full-frame processes 94–99. Each function uses the original screen as its
// exposure plate. On light stock the same relief deposits pigment instead of light.
vec3 develop(float density, vec3 dye) {
	float tone = clamp(density, 0.0, 1.0);
	if (luminance(paper.rgb) > 0.5) {
		return mix(paper_color.rgb, mix(ink_color.rgb, dye, 0.36), tone);
	}
	return mix(ink_color.rgb, dye, tone);
}

// The footprint follows the slope of a bent thread or cut. Keep line weight
// stable through steep folds and blend subpixel periods into their mean.
float engraved_line(float coordinate, float pitch, float width) {
	float span = max(length(vec2(dFdx(coordinate), dFdy(coordinate))) * pattern_scale, 0.8);
	float d = abs(fract(coordinate / pitch + 0.5) - 0.5) * pitch / span;
	float feather = 0.5 / pattern_scale;
	float line = 1.0 - smoothstep(width - feather, width + feather, d);
	return mix(line, min(1.0, 2.0 * width * span / pitch), smoothstep(0.32, 0.67, span / (pitch * pattern_scale)));
}

vec3 photographic_plate(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	float broad = plate_at(uv, 4.6);
	float fine = plate_at(uv, 1.8);
	float density = 0.17 + 0.48 * broad + 0.45 * abs(fine - broad);
	if (treatment == 0) {
		// An uneven pour leaves a silver tide line at the edge of the plate.
		vec2 border = min(uv, 1.0 - uv) * size;
		float pool = fractal_noise(p * 0.014);
		float silver = value_noise(p * vec2(0.024, 0.22));
		float dist = min(border.x, border.y) + (pool - 0.5) * 59.0 + silver * 3.0;
		float stain = 1.0 - smoothstep(-7.0, 55.0, dist);
		float rim = exp(-abs(dist - 14.0) * 0.29) + 0.54 * exp(-abs(dist - 21.0) * 0.39);
		float halation = max(0.0, plate_at(uv, 5.8) - fine);
		float latent = density + 0.52 * halation + 0.23 * (pool - 0.5) + 0.1 * silver;
		vec3 dye = mix(tint_color.rgb, vec3(1.0, 0.71, 0.36), stain * 0.83);
		return develop(latent * (1.0 - 0.54 * stain) + 0.54 * rim + 0.28 * stain, dye);
	}
	// Dyed grains intercept different channels before light reaches the plate.
	vec2 grain = p / 5.4;
	grain.x += mod(floor(grain.y), 2.0) * 0.5;
	vec2 cell = floor(grain);
	vec2 local = fract(grain) - 0.5;
	local += 0.28 * (vec2(random_noise(cell + 4.0), random_noise(cell + 8.0)) - 0.5);
	float seed = random_noise(cell);
	vec3 dye = seed < 0.32 ? vec3(0.9, 0.29, 0.13) : (seed < 0.74 ? vec3(0.32, 0.88, 0.51) : vec3(0.36, 0.43, 1.0));
	vec2 at = (cell + 0.5 - vec2(mod(cell.y, 2.0) * 0.5, 0.0)) * 5.4 / size;
	vec3 sample_color = textureLod(ui, at, 1.5 + log2(pattern_scale)).rgb;
	float transmission = dot(dye, abs(sample_color - paper.rgb));
	float aperture = 1.0 - smoothstep(0.3, 0.53, length(local));
	float develop_grain = aperture * (0.18 + 0.65 * transmission + 0.16 * random_noise(cell + 18.0));
	vec3 emulsion = mix(vec3(0.29, 0.51, 0.66), tint_color.rgb, smoothstep(0.025, 0.34, broad + 0.51 * fine));
	vec3 image = develop(0.073 + density * 0.77 + 0.34 * fine, emulsion);
	return mix(image, develop(0.12 + develop_grain, dye), 0.57);
}

vec3 security_engraving(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	float fine = plate_at(uv, 1.75);
	float broad = plate_at(uv, 4.5);
	float key = smoothstep(0.04, 0.36, abs(fine - broad));
	float pitch = effect_scale;
	vec2 axis = turn(p, treatment == 0 ? 0.17 : -0.36);
	float warp = 15.0 * broad + 4.5 * fine;
	float a;
	float b;
	float trim;
	if (treatment == 0) {
		// Two opposed sinusoidal plates with a slowly changing phase offset.
		float bend = 24.0 * sin(axis.x * 0.034 + 0.84 * sin(axis.y * 0.015));
		a = axis.y + bend + warp;
		b = axis.y - bend * 0.97 + warp * 0.67 + 16.0 * cos(axis.x * 0.016);
		trim = engraved_line(a + b, pitch * 9.0, 0.59);
	} else {
		// Interlocking scallops cut through a second, darker diagonal plate.
		vec2 scroll = sin(axis * vec2(0.024, 0.032));
		a = axis.y + 23.0 * scroll.x * scroll.y + warp;
		b = axis.x - 23.0 * scroll.y + 18.0 * scroll.x - warp;
		trim = engraved_line(a - 2.0, pitch, 0.62);
	}
	float first = engraved_line(a, pitch, 0.75 + 0.7 * fine);
	float second = engraved_line(b, pitch * 1.06, 0.53 + 0.45 * broad);
	float weave = 0.37 * first + 0.23 * second + 0.24 * trim;
	vec3 dye = mix(tint_color.rgb, vec3(0.96, 0.84, 0.64), 0.52 * second);
	return develop(0.05 + 0.25 * broad + 0.16 * key + weave, dye);
}

vec3 trace_monitor(vec2 uv, vec2 size) {
	// Read neighboring rows so a bright trace can rise across its own cell.
	bool columns = treatment == 1;
	vec2 p = (columns ? uv.yx * size.yx : uv * size);
	float pitch = effect_scale;
	float row = floor(p.y / pitch);
	float core = 0.0;
	float halo = 0.0;
	float sweep = signal_time * 1.52;
	for (int i = -1; i <= 3; i++) {
		float beam = row + float(i);
		float centre = (beam + 0.5) * pitch;
		vec2 scan = vec2(p.x, centre);
		float value = plate_at((columns ? scan.yx : scan) / size, columns ? 3.35 : 2.66);
		float carrier = sin(0.029 * p.x + beam * 0.38 + sweep) + 0.52 * sin(0.045 * p.x - beam * 0.31);
		float ac = carrier * (0.26 + 0.21 * activity);
		float deflection = value * 1.55 + ac;
		if (columns) deflection = floor(7.0 * deflection) / 7.0;
		float d = abs(p.y - centre + deflection * pitch);
		core = max(core, (1.0 - smoothstep(0.25, 1.6, d)) * (0.46 + 0.74 * value));
		halo += exp(-d * 0.36) * (0.15 + 0.38 * value);
	}
	vec3 dye = tint_color.rgb;
	if (columns) {
		core *= 0.25 + 0.75 * ruling(p.x, 7.0, 2.2);
		dye = mix(dye, vec3(0.27, 0.88, 1.0), 0.5 + 0.5 * sin(p.x * 0.019 + 2.0 * halo));
	}
	return develop(0.027 + 0.12 * mesh(p, pitch * 5.0, 0.56) + core + halo, dye);
}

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
	vec2 q = uv * size / effect_scale;
	vec2 slope = vec2(0.0);
	vec3 h = vec3(0.0);
	if (treatment == 0) {
		add_wave(slope, h, q, vec2(0.68, 0.84), 0.87, phase);
		add_wave(slope, h, q, vec2(-0.89, 0.51), 0.98, 1.71 - phase * 0.73);
		add_wave(slope, h, q, vec2(1.18, 0.12), 0.38, 0.41 + phase * 0.36);
		add_wave(slope, h, q, vec2(-0.3, 1.46), 0.24, 0.87 - phase);
		add_wave(slope, h, q, vec2(1.37, -1.15), 0.095, 1.77 + phase * 0.57);
	} else {
		add_wave(slope, h, q, vec2(1.73, 0.17), 0.53, phase * 0.51);
		add_wave(slope, h, q, vec2(-1.16, 0.42), 0.65, phase + 0.8);
		add_wave(slope, h, q, vec2(0.66, -0.87), 0.85, 0.37 - phase * 0.23);
		add_wave(slope, h, q, vec2(3.35, 0.44), 0.069, 1.51 - phase);
	}
	vec3 eta = vec3(1.48, 1.56, 1.63) + 0.26 * broad;
	vec3 area = 1.0 + eta * (h.x + h.y) + eta * eta * (h.x * h.y - h.z * h.z);
	vec3 beam = 0.116 + 0.44 * min(fwidth(area), vec3(1.0));
	vec3 caustic = beam * inversesqrt(beam * beam + area * area);
	vec2 ray = slope * effect_scale * 0.79 / size;
	float refraction = plate_at(uv + ray, 2.21);
	float sheen = pow(clamp(slope.x * 0.29 + slope.y * 0.23 + 0.37, 0.0, 1.0), 4.0);
	float side = luminance(paper.rgb) > 0.5 ? -1.0 : 1.0;
	vec3 color = develop(0.041 + 0.22 * broad + 0.37 * refraction + 0.43 * caustic.g + 0.17 * sheen, tint_color.rgb);
	return color + side * (0.12 * caustic + 0.19 * caustic * caustic);
}

// A phase plate converts amplitude gradients into false colour. Sample the
// height difference along both axes, then use its direction as an analyser.
vec3 phase_plate(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	vec2 step_uv = effect_scale / size;
	float broad = plate_at(uv, 4.8);
	vec2 tilt = vec2(
		plate_at(uv + vec2(step_uv.x, 0.0), 2.7) - plate_at(uv - vec2(step_uv.x, 0.0), 2.7),
		plate_at(uv + vec2(0.0, step_uv.y), 2.7) - plate_at(uv - vec2(0.0, step_uv.y), 2.7)
	);
	vec2 field = p * 0.0087;
	float tension = fractal_noise(field + 0.62 * broad);
	float warp = 0.78 * sin(field.y * 1.56) + 0.57 * sin(field.x + 0.61 * field.y) + tension * 1.3;
	vec2 strain = vec2(cos(2.3 * field.x + warp), sin(1.9 * field.y - warp));
	vec2 normal = 0.19 * strain + tilt / (1.0 + 2.5 * length(tilt));
	float side = luminance(paper.rgb) > 0.5 ? -1.0 : 1.0;
	if (treatment == 0) {
		// The knife edge rejects one sign of the gradient in each colour channel.
		float slope = dot(normal, vec2(0.74, -0.67)) + (tension - 0.5) * 0.35;
		vec3 dye = mix(vec3(1.0, 0.39, 0.14), tint_color.rgb, smoothstep(-0.08, 0.08, slope));
		float boundary = 1.0 - smoothstep(0.002, 0.021, abs(slope));
		return develop(0.055 + 1.47 * abs(slope) + 0.32 * broad, dye) + side * 0.22 * boundary;
	}
	// The crossed analyser suppresses light along the stress axes. Use
	// the double-angle identity so an unstressed point has no singularity.
	vec2 stress = 0.24 * strain + 0.49 * tilt / (1.0 + 2.5 * length(tilt));
	float delay = 41.0 * (length(stress) + 0.11 * broad) + 3.5 * tension;
	vec2 axes = vec2(stress.x * stress.x - stress.y * stress.y, 2.0 * stress.x * stress.y);
	float analyser = turn(axes, 0.28 * signal_time).y / (dot(stress, stress) + 0.003);
	float transmission = 0.13 + 0.49 * analyser * analyser;
	vec3 bands = 0.5 - 0.5 * cos(delay * vec3(0.82, 1.0, 1.23)) / (1.0 + 0.36 * fwidth(delay));
	vec3 dye = bands.r * vec3(0.89, 0.25, 0.24) + bands.g * vec3(0.07, 0.75, 0.57) + bands.b * vec3(0.35, 0.35, 0.94);
	dye = mix(dye, tint_color.rgb, 0.055);
	return develop(0.035 + transmission, dye) + 0.06 * (dye - 0.5);
}

vec3 woven_cloth(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	vec2 grid = p / effect_scale;
	vec2 cell = floor(grid);
	vec2 local = fract(grid) - 0.5;
	float tone = plate_at((cell + 0.5) * effect_scale / size, 2.15);
	float wash = plate_at(uv, 4.6);
	float warp_above;
	float motif;
	if (treatment == 0) {
		vec2 damask = cell * 0.19;
		float leaf = sin(damask.x + 1.32 * cos(damask.y)) * sin(damask.y - 1.32 * cos(damask.x));
		motif = smoothstep(-0.17, 0.16, leaf + 1.24 * tone - 0.14);
		// Five-harness satin. Reverse warp and weft where the motif changes.
		warp_above = step(1.0, mod(cell.x + 2.0 * cell.y, 5.0));
		if (motif > 0.5) warp_above = 1.0 - warp_above;
	} else {
		float course = abs(mod(cell.x, 16.0) - 8.0);
		warp_above = step(2.0, mod(course + cell.y, 4.0));
		motif = 0.5 + 0.5 * cos(0.54 * (course + cell.y) + 6.0 * wash);
	}
	float across = mix(local.y, local.x, warp_above);
	float along = mix(local.x, local.y, warp_above);
	float roundness = sqrt(max(0.0, 1.0 - 4.0 * across * across));
	float overlap = 1.0 - 0.41 * smoothstep(0.23, 0.54, abs(along));
	float fibre = 0.85 + 0.15 * cos(15.7 * across + along * 0.94);
	float light = 0.19 * sin(signal_time * 0.74 + p.x * 0.009 + 2.66 * wash);
	float glint = exp(-abs(across - light) * 13.0) * (0.33 + 0.26 * activity);
	float yarn = (0.22 + 0.37 * wash + 0.26 * tone + 0.19 * motif) * roundness * overlap * fibre;
	vec3 cross_dye = treatment == 0 ? vec3(0.84, 0.18, 0.27) : vec3(0.43, 0.46, 0.84);
	vec3 dye = mix(cross_dye, tint_color.rgb, 0.74 * warp_above + 0.23 * motif);
	return develop(0.043 + yarn + glint * (0.47 + 0.48 * warp_above), dye);
}
