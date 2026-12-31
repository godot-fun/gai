// A 4x4 Bayer matrix gives stable ordered dithering for print and e-ink modes. Unlike random noise,
// it stays fixed while UI elements move and therefore keeps text more legible.
float bayer4(vec2 pixel) {
	vec2 p = mod(floor(pixel), 4.0);
	float x = p.x;
	float y = p.y;
	float value = 0.0;
	if (y < 1.0) value = x < 1.0 ? 0.0 : (x < 2.0 ? 8.0 : (x < 3.0 ? 2.0 : 10.0));
	else if (y < 2.0) value = x < 1.0 ? 12.0 : (x < 2.0 ? 4.0 : (x < 3.0 ? 14.0 : 6.0));
	else if (y < 3.0) value = x < 1.0 ? 3.0 : (x < 2.0 ? 11.0 : (x < 3.0 ? 1.0 : 9.0));
	else value = x < 1.0 ? 15.0 : (x < 2.0 ? 7.0 : (x < 3.0 ? 13.0 : 5.0));
	return (value + 0.5) / 16.0;
}

vec3 adjusted(vec3 color) {
	return clamp((color - 0.5) * contrast + 0.5, 0.0, 1.0);
}

vec3 thermal(float value) {
	vec3 cold = vec3(0.02, 0.02, 0.25);
	vec3 blue = vec3(0.0, 0.35, 1.0);
	vec3 red = vec3(1.0, 0.06, 0.0);
	vec3 yellow = vec3(1.0, 0.95, 0.1);
	return value < 0.33 ? mix(cold, blue, value / 0.33) : (value < 0.66 ? mix(blue, red, (value - 0.33) / 0.33) : mix(red, yellow, (value - 0.66) / 0.34));
}

vec3 rotate_hue(vec3 color, float angle) {
	vec3 axis = normalize(vec3(1.0));
	return color * cos(angle) + cross(axis, color) * sin(angle) + axis * dot(axis, color) * (1.0 - cos(angle));
}


// Normalize structure against the active paper instead of crushing the first
// few levels of dark UI surfaces or clipping the last few levels of light ones.
float exposure(vec3 c) {
	float distance_to_paper = visual_peak(abs(c - paper.rgb));
	return 1.0 - exp(-distance_to_paper * (3.8 * contrast));
}

float plate_at(vec2 uv, float lod) {
	return exposure(textureLod(ui, uv, lod + log2(pattern_scale)).rgb);
}

vec2 turn(vec2 p, float radians) {
	vec2 axis = vec2(cos(radians), sin(radians));
	return vec2(dot(p, axis), dot(p, vec2(-axis.y, axis.x)));
}

// The centre of an odd-sized viewport lies on a sample. atan(0, 0) is undefined.
float azimuth(vec2 p) {
	return abs(p.x) < 0.000001 ? 1.5707963 * sign(p.y) : atan(p.y, p.x);
}

// Distance to the nearest line, in pixels. A half-pixel feather keeps
// the weave stable when the viewport dimensions aren't a multiple of the pitch.
float ruling(float coordinate, float pitch, float width) {
	float d = abs(fract(coordinate / pitch + 0.5) - 0.5) * pitch;
	return 1.0 - smoothstep(width - 0.45, width + 0.45, d);
}

float mesh(vec2 p, float pitch, float width) {
	return max(ruling(p.x, pitch, width), ruling(p.y, pitch, width));
}

float spot_screen(vec2 p, float pitch, float density, int shape) {
	vec2 cell = fract(p / pitch) - 0.5;
	float d = length(cell);
	if (shape == 1) d = max(abs(cell.x), abs(cell.y));
	if (shape == 2) d = (abs(cell.x) + abs(cell.y)) * 0.72;
	if (shape == 3) d = abs(cell.x) + 0.13 * cos(cell.y * 6.283185);
	if (shape == 4) d = abs(length(cell) - 0.31) * 1.8;
	float radius = 0.54 * sqrt(clamp(density, 0.0, 1.0));
	return 1.0 - smoothstep(radius - 0.48 / pitch, radius + 0.48 / pitch, d);
}

vec3 ink_mix(float value) {
	return mix(paper_color.rgb, ink_color.rgb, clamp(value, 0.0, 1.0));
}

// A phosphor mask has separate horizontal aperture and vertical row shapes.
// Alternate rows use a half-pitch offset on staggered displays.
vec3 phosphors(vec2 p, int layout, float intensity) {
	float pitch = layout == 0 ? 5.0 : (layout == 1 ? 13.0 : (layout == 2 ? 11.0 : 6.0));
	vec2 grid = p / vec2(pitch, pitch * (layout == 3 ? 1.8 : 1.0));
	if (layout == 1 || layout == 2) grid.x += mod(floor(grid.y), 2.0) * 0.5;
	vec2 local = fract(grid) - 0.5;
	vec3 lanes = abs(local.x + vec3(0.31, 0.0, -0.31));
	vec3 mask = 1.0 - smoothstep(vec3(0.085), vec3(0.22), lanes);
	float row = 1.0 - smoothstep(0.26, 0.5, abs(local.y));
	if (layout == 0) row = 0.67 + 0.33 * cos(6.283185 * local.y);
	if (layout == 1) {
		row = (1.0 - smoothstep(0.16, 0.41, abs(local.y))) * (1.0 - smoothstep(0.28, 0.49, abs(local.x)));
	} else if (layout == 2) {
		vec2 cell = local * vec2(1.0, 1.15);
		row = 1.0 - smoothstep(0.28, 0.46, length(cell));
	} else if (layout == 3) {
		row *= 1.0 - smoothstep(0.36, 0.49, abs(local.x));
	}
	return (0.55 + 0.45 * mask) * row * intensity;
}

// Micro-glyphs with 5 by 7 cells. Each row is one
// integer, most significant bit on the left. Select by cell-averaged light.
float glyph_mask(vec2 local, float tone) {
	ivec2 p = ivec2(floor(local * vec2(6.0, 9.0)));
	if (p.x >= 5 || p.y >= 7) return 0.0;
	int row = 0;
	if (tone < 0.1) row = p.y == 5 ? 4 : 0;
	else if (tone < 0.21) row = (p.y == 2 || p.y == 5) ? 4 : 0;
	else if (tone < 0.32) row = p.y == 3 ? 14 : 0;
	else if (tone < 0.46) row = p.y == 3 ? 31 : 4;
	else if (tone < 0.59) row = (p.y == 2 || p.y == 4) ? 31 : 0;
	else if (tone < 0.72) row = (p.y == 0 || p.y == 6) ? 14 : 17;
	else if (tone < 0.84) row = (p.y == 2 || p.y == 4) ? 31 : 10;
	else row = (p.y == 0 || p.y == 6) ? 14 : (p.y == 3 || p.y == 4 ? 23 : 17);
	return float((row >> (4 - p.x)) & 1);
}

// Stagger the beginning of each stroke. Vary the pressure and let the
// pencil lift off the tooth of the paper towards either end of its path.
float pencil_stroke(vec2 axis, vec2 stroke, float pressure, float tooth) {
	vec2 grid = axis / stroke;
	grid.x += random_noise(vec2(floor(grid.y), 7.0));
	vec2 id = floor(grid);
	vec2 local = fract(grid) - 0.5;
	float weight = random_noise(id);
	float tilt = (random_noise(id + 19.0) - 0.5) * 0.48;
	float bend = (weight - 0.5) * (0.28 - 1.2 * local.x * local.x);
	float d = abs(local.y + local.x * tilt + bend + 0.13 * (tooth - 0.5));
	float taper = 1.0 - smoothstep(0.11 + 0.17 * weight, 0.5, abs(local.x));
	float radius = (0.14 + 0.24 * pressure) * taper;
	float wax = 1.0 - smoothstep(radius * 0.45, radius + 0.04, d);
	return wax * taper * (0.55 + 0.45 * weight) * (0.43 + 0.77 * tooth);
}

vec3 catalog_filter(vec2 uv, vec2 screen_size, vec3 source) {
	vec2 texel = 1.0 / screen_size;
	vec2 p = uv * screen_size;
	vec2 q = uv - 0.5;
	// The diagonal fixes the range at the corners without stretching circular
	// optics into ellipses on portrait or ultrawide displays.
	vec2 radial = q * screen_size * (1.41421356 / length(screen_size));
	float k = float(treatment);
	float s = effect_scale;
	float g = exposure(source);
	float soft = plate_at(uv, 2.2);
	float wide = plate_at(uv, 4.5);
	float relief = soft - g;
	float edge = clamp(abs(relief) * 1.7 + abs(wide - soft) * 0.75, 0.0, 1.0);
	float noise = random_noise(p);
	vec3 base = adjusted(source);
	vec3 filtered = base;

	if (mode == 1) {
		// Four stocks: soft grain, hard noir, bleach retention and silver diffusion.
		float tone = g * 0.66 + 0.28 * soft + 0.1;
		if (treatment == 0) tone += 0.24 * (value_noise(p * 0.33) - 0.5);
		if (treatment == 1) {
			// Hard key light through angled slats, softened by distance from the film.
			float gate = p.y + p.x * 0.42 + 11.0 * wide;
			float light = smoothstep(0.02, 0.5, cos(gate * 0.057) + 0.29 * q.x);
			tone = 0.05 + 0.69 * smoothstep(0.23, 0.31, tone + edge * 0.65);
			tone = tone * (0.28 + 0.72 * light) + 0.22 * light;
		}
		if (treatment == 2) tone = 0.22 + g * 0.64 + (g - wide) * 1.65 + 0.09 * ruling(p.y, 7.0, 0.62);
		if (treatment == 3) tone = 0.19 + sqrt(wide) * 0.54 + 0.32 * edge + 0.22 * (value_noise(p * vec2(0.019, 0.28)) - 0.5);
		filtered = vec3(tone) + (source - luminance(source)) * (treatment == 2 ? 0.56 : 0.0);
	} else if (mode == 2) {
		float fibers = fractal_noise(p * vec2(0.023, 0.13));
		float bleed = plate_at(uv + texel * (fibers - 0.5) * 13.0, 2.0);
		float wash = floor((0.25 * g + 0.55 * bleed + 0.2 * wide + 0.22 * fibers) * levels) / levels;
		filtered = ink_mix(0.15 + wash + 0.24 * fibers);
	} else if (mode == 3) {
		vec2 grid = turn(p, 0.26 + k * 0.37);
		float pitch = s * 2.8 + k;
		float dot_mask = spot_screen(grid, pitch, 0.12 + 0.61 * soft, treatment);
		filtered = ink_mix(0.24 + 0.61 * dot_mask + 0.13 * edge);
	} else if (mode == 4) {
		float pulp = fractal_noise(p * vec2(0.021, 0.094));
		float scratch = pow(value_noise(p * vec2(0.63, 0.002)), 16.0);
		filtered = vec3(1.0, 0.76, 0.44) * (0.11 + 0.38 * pulp + 0.44 * g + scratch * 0.42);
	} else if (mode == 5) {
		filtered = 1.0 - base;
		if (protect_text) {
			// Invert density against the UI stock, including when the stock is white.
			float density = 0.77 - 0.57 * sqrt(soft) - 0.21 * wide + 0.28 * (g - soft);
			float emulsion = fractal_noise(p * vec2(0.018, 0.13)) - 0.5;
			float border = max(0.0, wide - soft);
			vec3 mask = mix(vec3(0.73, 0.87, 1.0), vec3(1.0, 0.52, 0.27), smoothstep(0.09, 0.44, wide));
			filtered = mask * (density + 0.21 * emulsion) - (source - luminance(source)) * 1.55 - border * 0.38;
		}
	} else if (mode == 6) {
		float steps = max(2.0, levels);
		float plate = floor((g * 0.45 + soft * 0.32 + wide * 0.23 + 0.11) * steps) / steps;
		if (treatment == 1) plate += 0.24 * step(bayer4(p / 3.0), 0.18 + g * 0.47);
		if (treatment == 2) plate += 0.29 * ruling(p.x + p.y, 15.0, 1.15 + wide * 2.0);
		if (treatment == 3) {
			// The second ink forms a displaced, hard-edged silhouette.
			float shadow = plate_at(uv + texel * vec2(13.0, 9.0), 2.4);
			plate += 0.39 * step(0.12, abs(shadow - g)) + 0.18 * step(0.29, shadow);
		}
		if (treatment == 0) {
			vec3 poster = mix(vec3(0.052, 0.125, 0.27), vec3(0.93, 0.28, 0.14), smoothstep(0.09, 0.17, plate));
			filtered = mix(poster, vec3(1.0, 0.84, 0.51), smoothstep(0.32, 0.43, plate + 0.44 * edge));
		} else {
			filtered = tint_color.rgb * (0.075 + plate) + (source - luminance(source)) * 1.5;
		}
	} else if (mode == 7 || mode == 17) {
		float pitch = max(3.0, s * 1.65);
		vec2 at = (floor(p / pitch) + 0.5) * pitch * texel;
		vec3 sample_color = textureLod(ui, at, max(log2(pitch * pattern_scale) - 1.0, 0.0)).rgb;
		float cell = floor(exposure(sample_color) * levels + 0.5) / levels;
		float grid = mesh(p, pitch, min(1.15, pitch * 0.12));
		if (mode == 7) {
			filtered = vec3(0.16 + cell * 0.73) + (sample_color - luminance(sample_color)) * 1.4;
			filtered *= 1.0 - 0.7 * grid;
			if (treatment == 0) filtered += 0.092 * mod(dot(floor(p / pitch), vec2(1.0)), 2.0);
			if (treatment == 2) {
				float screen = bayer4(p / pitch);
				float fill = 0.17 + 0.52 * cell + 0.24 * sin(0.041 * p.y + 6.0 * wide);
				filtered += vec3(0.2, 0.35, 0.44) * step(screen, fill);
			}
			if (treatment == 3) filtered += 0.11 * (fract(p.y / pitch) - 0.5);
		} else {
			float shadow = mesh(p - 1.0, pitch, 0.52);
			float parity = mod(dot(floor(p / pitch), vec2(1.0)), 2.0);
			filtered = ink_mix(0.19 + cell * 0.64 + 0.29 * grid + 0.12 * shadow + k * 0.23 * parity);
		}
	} else if (mode == 8 || mode == 9) {
		vec2 bent = uv + q * dot(q, q) * (mode == 8 ? 0.055 : 0.01);
		float charge = 0.18 + plate_at(bent, 1.0) * 0.55 + wide * 0.67;
		vec3 mask = phosphors(bent * screen_size, mode == 8 ? 3 - treatment * 3 : treatment, charge);
		if (mode == 9 && treatment == 0) mask += 0.29 * ruling(p.y, 11.0, 1.0);
		if (mode == 9 && treatment == 3) mask += 0.18 * ruling(p.x, 9.0, 1.3);
		if (mode == 8) {
			// Electron guns diverge towards the rim of the glass.
			vec2 error = texel * radial * (5.0 + 19.0 * dot(radial, radial));
			vec3 image = vec3(plate_at(bent - error, 1.7), soft, plate_at(bent + error, 1.7));
			filtered = mask * 1.32 + (source - luminance(source)) + image * 0.47;
			if (treatment == 1) {
				float roll = cos(32.0 * bent.y + 0.4 * signal_time);
				filtered += vec3(0.09, 0.2, 0.28) * (0.55 + 0.45 * roll) + 0.17 * edge;
			}
		} else {
			filtered = paper_color.rgb + ink_color.rgb * (mask * 1.54 + 0.16 * edge);
		}
	} else if (mode == 10) {
		float scintillation = random_noise(floor(p / 2.0) + floor(signal_time * 11.0)) - 0.5;
		float amplifier = pow(max(0.0, 1.0 - dot(q, q) * 1.68), 2.0);
		filtered = ink_mix((0.23 + sqrt(g) * 0.46 + wide * 0.38) * amplifier + 0.21 * scintillation + 0.17 * edge);
	} else if (mode == 11) {
		float heat = pow(soft * 0.36 + wide * 0.64, 0.58);
		if (treatment == 0) {
			filtered = thermal(0.03 + heat * 0.97);
		} else {
			float zone = max(edge, plate_at(uv, 5.8));
			float bands = ruling(zone * 118.0, 13.0, 1.35);
			filtered = thermal(clamp(0.14 + zone * 1.47, 0.0, 1.0)) * (1.0 - bands * 0.62);
			filtered += vec3(1.0, 0.52, 0.12) * smoothstep(0.45, 0.68, heat) * 0.59;
		}
	} else if (mode == 12 || mode == 13) {
		float line = floor(p.y / (treatment == 0 ? 6.0 : 21.0));
		float seed = random_noise(vec2(line, floor(signal_time * 5.0)));
		vec2 jump = mode == 13 ? vec2((seed - 0.5) * step(0.53, seed) * s * 8.0, 0.0) : vec2(0.0);
		vec2 shift = mode == 12 ? vec2(1.0, k * 0.54) * s * 1.8 : vec2(seed * s * 2.0, k * 2.0);
		vec2 at = uv + jump * texel;
		vec3 rgb = vec3(plate_at(at + shift * texel, 1.35), plate_at(at, 0.9), plate_at(at - shift * texel, 1.35));
		filtered = 0.054 + 0.83 * rgb + wide * 0.16;
		if (mode == 12 && treatment == 0) {
			vec3 registration = 3.0 * abs(rgb - rgb.gbr);
			vec3 bars = cos(vec3(0.0, 2.094, 4.189) + p.x * 0.61 - 3.0 * wide);
			filtered += 0.102 * (1.0 + bars) + 0.41 * registration;
		}
		if (mode == 12 && treatment == 1) filtered += vec3(0.29, 0.1, 0.18) * ruling(p.x - p.y, 15.0, 1.6);
		if (mode == 13) filtered += step(0.75, seed) * vec3(0.14, 0.03, 0.22) * (0.4 + random_noise(floor(p / 8.0)));
	} else if (mode == 14) {
		vec2 grid = p;
		if (treatment == 1) grid = vec2(p.x + p.y * 0.57735, p.x - p.y * 0.57735);
		if (treatment == 2) grid = turn(p, 0.7854);
		float plan = 0.31 * mesh(grid, 56.0, 0.83) + 0.14 * mesh(grid, 14.0, 0.5);
		if (treatment == 1) plan += 0.16 * ruling(p.y, 24.25, 0.66);
		if (treatment == 2) {
			// A rotated drafting lattice with subdivisions and registration ticks.
			vec2 local = abs(mod(grid + 39.0, 78.0) - 39.0);
			float ticks = mesh(grid, 78.0, 1.5) * (1.0 - smoothstep(7.0, 9.0, max(local.x, local.y)));
			plan = 0.54 * spot_screen(grid, 13.0, 0.07, 0) + 0.27 * mesh(grid, 78.0, 0.83) + 0.59 * ticks;
			plan += 0.2 * ruling(grid.x + grid.y + 9.0 * wide, 14.0, 0.7) * smoothstep(0.03, 0.19, soft);
		}
		filtered = ink_mix(g * 0.23 + edge * 1.21 + plan);
	} else if (mode == 15) {
		float tooth = value_noise(p * (treatment == 0 ? vec2(0.07, 0.63) : vec2(0.25, 0.18)));
		float line = ruling(p.y + p.x * 0.67 + tooth * 2.0, 6.0 + k * 7.0, 0.62 + g * 1.45);
		filtered = ink_mix(0.15 + edge * 1.34 + 0.29 * line + (0.15 + k * 0.42) * tooth);
	} else if (mode == 16) {
		float neon = treatment == 0 ? abs(soft - g) : abs(wide - soft);
		float glow = treatment == 0 ? wide : plate_at(uv, 5.7);
		float tube = smoothstep(0.023, 0.118, neon);
		if (treatment == 1) tube *= 0.32 + 0.68 * ruling(wide * 84.0, 12.0, 2.1);
		filtered = paper_color.rgb + ink_color.rgb * (tube * 0.78 + glow * 0.73) + 0.38 * tube * tube;
	} else if (mode == 18) {
		if (treatment == 0) {
			float veil = sqrt(plate_at(uv, 5.9));
			float bloom = 0.54 * veil + 0.36 * sqrt(wide);
			filtered = tint_color.rgb * (0.08 + 0.83 * bloom) + vec3(0.86, 0.61, 0.38) * soft + 0.18 * source;
		} else {
			// A horizontal streak filter spreads only the bright parts of each row.
			float streak = 0.0;
			for (int i = -4; i <= 4; i++) {
				float falloff = 1.0 - 0.16 * abs(float(i));
				float light = plate_at(uv + texel * vec2(float(i) * 10.0, 0.0), 2.85);
				streak = max(streak, smoothstep(0.13, 0.57, light) * falloff);
			}
			filtered = vec3(0.039, 0.072, 0.136) + tint_color.rgb * (0.71 * streak + 0.52 * wide) + 0.24 * soft;
		}
	} else if (mode == 19) {
		float phase = (g + wide) * (1.3 + k * 1.7);
		filtered = tint_color.rgb * (0.1 + 0.73 * abs(sin(phase * 3.14159))) + (source - luminance(source));
	} else if (mode == 20) {
		vec2 axis = texel * vec2(1.0, 1.0 - k * 2.0) * s;
		float slope = plate_at(uv + axis, 1.1) - plate_at(uv - axis, 1.1);
		float brushed = value_noise(p * vec2(0.018, 0.75)) - 0.5;
		float grazing = plate_at(uv + axis * 4.0, 3.1) - plate_at(uv - axis * 4.0, 3.1);
		float specular = 0.0;
		if (treatment == 0) {
			vec2 facet = abs(fract(turn(p, 0.57) / vec2(63.0, 34.0)) - 0.5);
			float groove = max(facet.x, facet.y);
			specular = 0.14 * (smoothstep(0.36, 0.43, groove) - 2.0 * smoothstep(0.43, 0.49, groove));
			specular += 0.18 * sin(0.017 * p.x - 0.008 * p.y + 2.0 * wide);
		}
		filtered = (0.34 + slope * 0.79 + grazing * 0.47 + brushed * (0.1 + k * 0.29) + specular) * tint_color.rgb;
	} else if (mode == 21) {
		float split = treatment == 0 ? wide : (treatment == 1 ? edge : soft);
		float pattern = treatment == 0 ? sin(0.37 * p.y + 9.0 * split) : (treatment == 1 ? cos(0.19 * p.x) : sin(0.58 * (p.x + p.y)));
		if (treatment == 2) pattern = sin(0.21 * (p.x + p.y) + 2.5 * sin(p.y * 0.048) + 17.0 * wide) * 1.52;
		filtered = 0.87 * ink_mix(0.86 - 0.56 * split - 0.12 * pattern);
	} else if (mode == 22) {
		float phase = TIME * 0.28 + 4.0 * wide + 2.0 * g;
		float light = 0.33;
		if (treatment == 0) {
			float radius = length(radial);
			float sweep = 2.0 * azimuth(radial) + 7.0 * radius + 1.5 * sin(p.y * 0.013);
			phase += sweep;
			light += 0.09 + 0.18 * sin(3.0 * sweep + 4.0 * soft);
		} else {
			phase += floor(uv.x * 18.0 + uv.y * 5.0) * 0.68;
		}
		vec3 hue = 0.5 + 0.5 * cos(phase + vec3(0.0, 2.09, 4.19));
		filtered = hue * (light + g * 0.41 + (0.26 + k * 0.54) * edge) + 0.19 * rotate_hue(source, phase);
	} else if (mode == 23) {
		float dots = spot_screen(turn(p, 0.52), 7.0 + 6.0 * k, 0.22 + 0.41 * soft, treatment * 2);
		vec3 comic = mix(vec3(0.13, 0.21, 0.44), vec3(1.0, 0.34, 0.22), floor(wide * levels) / levels);
		filtered = (comic + tint_color.rgb * dots * 0.32) * (1.0 - 0.92 * smoothstep(0.19, 0.49, edge));
	} else if (mode == 24) {
		// Refract the live framebuffer. The surface normal also bends the highlights.
		vec2 field = uv * vec2(17.0, 28.0);
		float phase = field.y + sin(field.x + TIME) * 1.75 - TIME * 1.35;
		vec2 slope = vec2(sin(phase), cos(phase + field.x * 0.63));
		if (treatment == 1) slope = vec2(value_noise(vec2(field.x * 2.0, field.y - TIME * 2.0)) - 0.5, cos(phase * 2.3) * 0.21);
		float refracted = plate_at(uv + slope * texel * s * 2.2, 1.2);
		float sheen = pow(max(0.0, slope.x + k * 0.5), 3.0) * (0.39 + wide);
		filtered = (0.09 + 0.64 * refracted + 0.22 * sheen) * tint_color.rgb + 0.18 * source;
	} else if (mode == 25 || mode == 60) {
		float r2 = dot(radial, radial);
		float bend = (mode == 25 ? 0.23 : -0.093) * s;
		float curvature = 1.0 + bend * (0.26 - r2);
		if (mode == 25 && treatment == 1) curvature = 0.56 + 1.85 * r2;
		vec2 at = 0.5 + q * curvature;
		vec2 offset = radial * texel * (mode == 25 ? 2.0 : s * 2.1);
		vec3 refract_rgb = vec3(plate_at(at + offset, 1.0), plate_at(at, 1.0), plate_at(at - offset, 1.0));
		filtered = 0.075 + refract_rgb * 0.88 + 0.18 * source;
		if (mode == 25) {
			float reflection = smoothstep(0.1, 0.6, r2 + k * 0.15 * q.y);
			filtered += vec3(0.42, 0.56, 0.67) * reflection * (0.34 + 0.52 * k);
		} else {
			// Concentric grooves split the reflected light into spectral lobes.
			float groove = length(radial) * (8.0 + k * 9.0) + 0.18 * wide;
			float caustic = pow(abs(cos(groove * 3.14159)), 11.0);
			vec3 spectrum = 0.54 + 0.46 * cos(4.0 * q.x + groove * 1.62 + vec3(0.0, 2.09, 4.18));
			filtered += spectrum * (0.08 + 0.22 * caustic) + 0.13 * abs(q.x - q.y);
		}
	} else if (mode == 26 || mode == 27 || mode == 28 || mode == 40) {
		vec2 at = vec2(abs(q.x) * 2.0, uv.y);
		if (mode == 27) at = abs(q) * 2.0;
		if (mode == 28) {
			vec2 metric = q * screen_size / min(screen_size.x, screen_size.y);
			float wedge = 6.283185 / s;
			float angle = abs(mod(azimuth(metric) + 0.5 * wedge, wedge) - 0.5 * wedge);
			at = vec2(cos(angle), sin(angle)) * length(metric) + vec2(0.07, 0.15);
		}
		if (mode == 40) {
			vec2 metric = q * screen_size / min(screen_size.x, screen_size.y);
			at = 0.5 + turn(metric, s * exp(-dot(metric, metric) * 4.2) * 0.48) * min(screen_size.x, screen_size.y) * texel;
		}
		at = 1.0 - abs(mod(at, 2.0) - 1.0);
		float image = plate_at(at, 1.3);
		float diffuse = plate_at(at, 3.9);
		filtered = 0.06 + (0.58 * image + 0.36 * diffuse) * vec3(0.78, 0.91, 1.0);
		filtered += abs(image - diffuse) * vec3(0.19, 0.055, 0.0);
	} else if (mode == 29) {
		float pitch = s * 2.1;
		vec2 cell = floor(p / pitch);
		vec2 local = fract(p / pitch) - 0.5;
		float bevel = max(abs(local.x), abs(local.y));
		float cut = smoothstep(0.31, 0.46, bevel);
		float face = smoothstep(0.43, 0.49, bevel);
		vec2 at = (cell + 0.5 + local * (0.28 + 0.5 * cut)) * pitch * texel;
		float tile = 0.19 + 0.52 * plate_at(at, 1.9) + 0.12 * random_noise(cell);
		filtered = vec3(0.78, 0.94, 1.0) * (tile - 0.23 * (local.x + local.y) * cut) * (1.0 - 0.75 * face);
	} else if (mode == 30 || mode == 38) {
		float line = floor(p.y / s);
		float jitter = random_noise(vec2(line, floor(signal_time * 10.0)));
		float tear = step(0.79 - k * 0.17, jitter);
		vec2 at = uv + texel * vec2((jitter - 0.5) * s * 3.1 * tear, 0.0);
		float scan = 0.76 + 0.24 * cos(p.y * (1.2 + k * 0.51));
		if (mode == 30) {
			float v = plate_at(at, 1.25);
			filtered = vec3(plate_at(at + texel * s, 1.6), v, plate_at(at - texel * s, 1.3));
			// The head switch produces a wide band of time-base error at the foot
			// of the recording. Chroma loses lock before the luminance signal.
			float roll = smoothstep(0.81, 0.97, uv.y);
			float loss = smoothstep(0.52, 0.94, jitter + 0.38 * roll);
			vec3 tint = vec3(0.11, 0.31, 0.39) + 0.18 * sin(line * 0.09 + vec3(0.0, 2.1, 4.2));
			vec3 chroma = treatment == 0 ? tint * (0.3 + 0.66 * loss) : tint.bgr * tear;
			filtered = (0.097 + filtered * 0.76 + chroma + roll * loss * noise * 0.43) * scan;
		} else {
			float sensor = plate_at(at, 1.2 + 1.8 * k);
			if (treatment == 1) {
				// The IR illuminator overexposes the central range of the sensor.
				float beam = max(0.0, 1.0 - 2.6 * dot(q, q));
				float thermal_cell = plate_at((floor(p / 13.0) + 0.5) * 13.0 * texel, 3.2);
				sensor = floor((thermal_cell + 0.21 * beam) * 5.0) * 0.23;
				sensor += 0.29 * beam + 0.14 * mesh(p, 13.0, 0.68);
			} else {
				sensor += 0.09 * jitter + 0.14 * value_noise(vec2(p.x * 0.06, line));
			}
			filtered = ink_mix(0.12 + 0.61 * sensor + edge * (0.29 + k * 0.71)) * scan;
		}
	} else if (mode == 31 || mode == 32 || mode == 33) {
		vec2 axis = turn(p, 0.65 - 1.2 * k);
		vec2 canvas = axis * vec2(0.018, 0.24) * (5.0 / s);
		float tooth = value_noise(canvas + 0.67 * sin(canvas.yx * 0.51));
		float fiber = fractal_noise(p * (0.011 + 0.015 * k));
		vec2 distortion = vec2(tooth, fiber) - 0.5;
		vec2 at = uv + distortion * s * 2.3 * texel;
		if (mode == 31) {
			float bristle = value_noise(canvas * vec2(1.0, 4.5));
			vec2 brush = turn(vec2(s, 0.0), -0.65 + k * 1.2) * texel;
			float paint = (plate_at(at - brush, 1.9) + 2.0 * plate_at(at, 1.9) + plate_at(at + brush, 1.9)) * 0.25;
			paint = floor(paint * levels + 0.5) / levels;
			float impasto = 0.21 * (tooth - 0.5) + 0.13 * (bristle - 0.5);
			filtered = vec3(0.17, 0.22, 0.34) + vec3(0.92, 0.64, 0.37) * paint + impasto;
		} else if (mode == 32) {
			float pool = plate_at(at, 2.0 + k * 1.5);
			float wash = pool * 0.54 + wide * 0.3 + fiber * 0.56;
			float line = ruling(wash * 40.0, 7.0, 0.54);
			filtered = (0.27 + wash * 0.73 - line * 0.14 - edge * 0.31) * tint_color.rgb;
		} else {
			vec2 ice = floor(p / (s * 0.75));
			vec2 offset = vec2(random_noise(ice), random_noise(ice + 33.0)) - 0.5;
			float frosted = plate_at(at + offset * s * texel * 1.8, 2.8 - 1.7 * k);
			filtered = vec3(0.67, 0.87, 1.0) * (0.16 + 0.7 * frosted + 0.165 * offset.x + 0.11 * noise);
		}
	} else if (mode == 34 || mode == 35 || mode == 58) {
		vec2 motion = mode == 34 ? q * 0.048 * s : vec2(1.0, 0.37 - 0.65 * k) * texel * s * 6.0;
		if (mode == 58) {
			vec2 at = 0.5 + turn(q, 0.065 + 0.21 * k) * (0.94 - 0.13 * k) + texel * vec2(1.7, -2.0) * s;
			if (treatment == 0) {
				float second = plate_at(at, 1.45);
				float exposed = 1.0 - (1.0 - soft) * (1.0 - second);
				filtered = 0.08 + tint_color.rgb * (0.57 * exposed + 0.23 * abs(soft - second));
			} else {
				at.x = 1.0 - at.x;
				float ghost = abs(plate_at(at, 1.2) - plate_at(at, 4.35));
				filtered = vec3(0.05, 0.083, 0.16) + tint_color.rgb * (0.52 * wide + 1.15 * sqrt(ghost));
			}
		} else {
			float sum = 0.0;
			float peak = 0.0;
			for (int i = 0; i < 8; i++) {
				float f = float(i) / 7.0;
				float v = plate_at(uv - motion * f, 1.3 + 1.25 * f);
				sum += v;
				peak = max(peak, v);
			}
			float streak = mix(sum * 0.125, peak, 0.17 + 0.49 * k);
			filtered = 0.05 + tint_color.rgb * streak * 0.79 + vec3(0.12, 0.23, 0.41) * (peak - soft);
		}
	} else if (mode == 36 || mode == 46) {
		float threshold = bayer4(p / (s + 1.5));
		float dots = step(threshold, 0.21 + soft * 0.64);
		if (mode == 36) {
			filtered = 0.07 + vec3(dots, step(bayer4(p.yx / (s + 1.5)), 0.39 * wide), step(1.0 - threshold, 0.13 + soft)) * 0.45;
			filtered += floor(source * levels) / levels * 0.44;
		} else {
			float pigment = floor(g * levels + threshold) / levels;
			filtered = vec3(1.0, 0.97, 0.88) * (0.74 - pigment * 0.46 - dots * 0.24 - 0.17 * k * noise);
		}
	} else if (mode == 37) {
		float density = abs(soft - plate_at(uv, 5.4));
		float bone = treatment == 0 ? sqrt(density) + 0.31 * g : 0.54 * edge + 0.43 * wide + 0.19 * ruling(p.y, 9.0, 0.66);
		filtered = ink_mix(0.08 + bone);
	} else if (mode == 39) {
		vec2 cell = floor(uv * s);
		vec2 at = fract(uv * s);
		float border = smoothstep(0.0, 0.014, min(min(at.x, at.y), min(1.0 - at.x, 1.0 - at.y)));
		filtered = vec3(0.13 + 0.7 * plate_at(at, 1.9) + 0.08 * random_noise(cell)) * border;
	} else if (mode == 41 || mode == 42 || mode == 63) {
		vec2 grid = mode == 41 ? vec2(s, 83.0 + k * 107.0) : vec2(s * 2.6, s);
		vec2 cell = floor(p / grid);
		float seed = random_noise(cell + floor(signal_time * (mode == 41 ? 0.45 : 2.7)));
		float gate = step(0.31, seed);
		vec2 offset = (vec2(seed, random_noise(cell + 71.0)) - 0.5) * grid;
		vec2 at = uv + gate * offset * texel * 2.8;
		if (mode == 41) at = mix(uv, (cell + vec2(0.5, seed)) * grid * texel, gate);
		if (mode == 63) at += (plate_at(at, 2.6) - 0.24) * vec2(0.17, -0.053) * (1.0 + k);
		float plate = plate_at(at, 1.55);
		float damage = gate * (0.12 + 0.26 * seed);
		vec3 error_color = mode == 41 ? vec3(0.38, 0.64, 0.99) : vec3(1.0, 0.31, 0.62);
		if (mode == 63) error_color = 0.5 + 0.5 * cos(seed * 12.0 + vec3(0.0, 2.1, 4.2));
		filtered = 0.046 + vec3(plate * 0.63) + error_color * damage * tint_color.rgb;
	} else if (mode == 43) {
		vec2 pitch = vec2(6.0, 9.0) * round((2.0 + k) * pattern_scale) / pattern_scale;
		vec2 cell = floor(p / pitch);
		float tone = plate_at((cell + 0.5) * pitch * texel, log2(pitch.x) - 0.51);
		float ink = glyph_mask(fract(p / pitch), sqrt(tone) * 0.97 + 0.24 * random_noise(cell));
		filtered = ink_mix(0.04 + 0.12 * tone + ink * (0.44 + 0.47 * tone));
	} else if (mode == 44 || mode == 45) {
		float pitch = max(s * 1.9, 10.0);
		vec2 grid = p / pitch;
		if (mode == 44 && treatment == 1) grid.x += 0.5 * mod(floor(grid.y), 2.0);
		vec2 cell = floor(grid);
		vec2 local = fract(grid) - 0.5;
		vec2 at = (cell + 0.5) * pitch * texel;
		if (mode == 44 && treatment == 1) at.x -= 0.5 * mod(cell.y, 2.0) * pitch * texel.x;
		float intensity = plate_at(at, log2(pitch) - 0.8);
		if (mode == 44) {
			float d = length(local);
			float bulb = (1.0 - smoothstep(0.26, 0.4, d)) * (1.0 - d);
			filtered = vec3(0.62, 0.87, 1.0) * (0.04 + bulb * (0.36 + intensity * 1.1) + wide * 0.23);
		} else {
			float defect = 1.0 - k * step(0.87, random_noise(vec2(cell.x, 0.0)));
			vec3 lcd = 1.0 - smoothstep(vec3(0.08), vec3(0.18), abs(local.x + vec3(0.32, 0.0, -0.32)));
			filtered = 0.04 + defect * (0.51 + 0.78 * intensity) * (lcd + 0.26) * (1.0 - smoothstep(0.27, 0.48, abs(local.y)));
		}
	} else if (mode == 47 || mode == 48) {
		if (mode == 47) {
			float pitch = s * 2.37;
			float warp = k * (sin(p.x * 0.033) * 6.0 + wide * 11.0);
			float a = ruling(p.x * (1.0 - 0.74 * k) + p.y + warp, pitch, 1.1 + soft);
			float b = ruling(p.x - p.y, pitch * 1.13, 0.84 + soft);
			float cross_ink = treatment == 0 ? 0.4 + wide : smoothstep(0.05, 0.31, soft);
			filtered = ink_mix(0.1 + 0.61 * a + 0.58 * b * cross_ink + 0.67 * edge);
		} else {
			vec2 grid = p / (s * 1.64);
			vec2 cell = floor(grid);
			vec2 local = fract(grid) - 0.5;
			local += (vec2(random_noise(cell), random_noise(cell + 9.2)) - 0.5) * 0.34;
			float r = 0.045 + 0.32 * soft + 0.18 * random_noise(cell + 70.0);
			float dots = 1.0 - smoothstep(r, r + 0.085, length(local));
			filtered = ink_mix(0.16 + 0.81 * dots + 0.29 * edge);
		}
	} else if (mode == 49) {
		vec2 shift = vec2(s * (1.7 + 1.54 * wide), 0.0) * texel;
		float left = plate_at(uv - shift, 1.0);
		float right = plate_at(uv + shift, 1.0);
		filtered = vec3(left, right, right) * 0.93 + 0.13 + 0.2 * soft;
		filtered += 0.54 * abs(left - right);
		if (treatment == 1) filtered *= 0.27 + 0.73 * step(0.5, fract(p.y / 12.0));
	} else if (mode == 50) {
		float radius = max(length(radial), 0.018);
		float angle = azimuth(radial) / 6.283185 + 0.5;
		vec2 at = vec2(angle, fract(s * 0.08 / radius - TIME * 0.1));
		filtered = vec3(0.6, 0.81, 1.0) * (0.1 + 0.82 * plate_at(at, 1.35));
	} else if (mode == 51 || mode == 52) {
		float charge = 0.0;
		for (int i = 1; i <= 5; i++) {
			float f = float(i);
			vec2 lag = mode == 51 ? vec2(f * f, k * f * 3.5) : vec2(0.0, f * f);
			float sample_light = plate_at(uv - lag * s * 0.31 * texel, 1.0 + f * 0.24);
			if (mode == 51 && treatment == 1) sample_light = sqrt(max(0.0, sample_light - 0.5 * soft));
			charge += sample_light * (0.33 - f * 0.045);
		}
		float scan = 1.0;
		if (mode == 51) {
			if (treatment == 0) {
				float phosphor = exp(-fract((p.x + charge * 27.0) / 29.0) * 2.61);
				charge += 0.09 + phosphor * (0.28 + 0.76 * wide);
				scan = 0.42 + 0.83 * ruling(p.y, 5.0, 1.35);
			} else {
				charge += 0.31 * pow(max(0.0, sin(0.09 * p.y + 0.011 * p.x + wide * 4.1)), 3.0);
				scan = 0.48 + 0.67 * ruling(p.y, 8.0, 2.2);
			}
		}
		if (mode == 52) {
			float stripe = p.y + TIME * 1.3 + k * (0.63 * p.x + 6.0 * soft);
			scan = 0.38 + 0.62 * ruling(stripe, 7.0 + 8.0 * k, 1.3 + k);
			float interference = 0.5 + 0.5 * cos(stripe * 0.157 + 1.9 * sin(p.x * 0.022) + 13.0 * wide);
			charge += (0.11 + 0.37 * interference) * scan + 0.24 * k * mesh(p, 32.0, 1.0);
		}
		filtered = ink_mix(0.09 + (0.7 * charge + 0.39 * edge + 0.22 * g) * scan);
	} else if (mode == 53 || mode == 54 || mode == 55 || mode == 56) {
		vec2 axis = turn(p, 0.19 + 0.57 * k);
		float fiber = value_noise(axis * vec2(0.018, 0.41));
		float pulp = fractal_noise(p * vec2(0.037, 0.023));
		if (mode == 53) {
			float grain = axis.y + 17.0 * value_noise(axis * 0.007) + 12.0 * soft + fiber;
			float gouge = ruling(grain, s * 1.26, s * (0.14 + 0.17 * wide));
			filtered = ink_mix(0.08 + 0.74 * gouge + 0.66 * edge + 0.16 * noise);
		} else if (mode == 54) {
			float chalk = smoothstep(0.054, 0.62, edge + soft * 0.49) * (0.18 + 0.72 * noise);
			filtered = ink_mix(0.035 + 0.18 * fiber + chalk + k * 0.29 * ruling(axis.y + fiber * 5.0, 11.0, 1.1)) + k * (source - luminance(source)) * 1.5;
		} else if (mode == 55) {
			vec2 bleed = texel * (vec2(fiber, pulp) - 0.5) * s * 2.5;
			float pigment = plate_at(uv + bleed, 1.32 + k);
			float wet = 0.44 * wide + 0.39 * pigment + 0.51 * pulp;
			if (treatment == 1) {
				float wick = fractal_noise(p * vec2(0.079, 0.009) + 0.6 * fiber);
				wet = 0.48 * wick + 0.41 * plate_at(uv - texel * vec2(0.0, 16.0 * wick), 3.4) + 0.25 * fiber;
			}
			float rim = exp(-abs(wet - 0.43) * 24.0);
			filtered = ink_mix(0.19 + 0.54 * smoothstep(0.21, 0.68, wet) + 0.19 * rim);
		} else {
			// Thin wax follows the paper tooth. Heavy strokes leave broken,
			// overlapping arcs whose pressure follows the image underneath.
			vec3 wax = vec3(0.66, 0.59, 0.47);
			float tooth = 0.39 * fiber + 0.61 * noise;
			vec2 grain = vec2(value_noise(axis * 0.009), value_noise(0.014 * axis + 45.0)) - 0.5;
			if (treatment == 0) {
				vec2 tracks = axis + 12.0 * grain + 6.0 * wide;
				float nib = pencil_stroke(tracks, vec2(75.0, 5.0), 0.54 + soft, tooth);
				float cross_line = pencil_stroke(turn(tracks, 0.47), vec2(46.0, 6.5), 0.24 + wide, tooth);
				wax -= vec3(0.15, 0.31, 0.56) * nib + vec3(0.53, 0.34, 0.13) * cross_line;
				wax += 0.19 * (pulp - 0.5) + vec3(0.12, 0.04, -0.14) * grain.x;
			} else {
				vec2 tracks = axis + 43.0 * grain + 9.0 * sin(axis.yx * 0.018 + 3.1 * wide);
				float pressure = 0.56 + 0.59 * pulp + 0.29 * soft;
				float red = pencil_stroke(tracks, vec2(99.0, 9.0), pressure, tooth);
				float blue = pencil_stroke(turn(axis - 32.0 * grain.yx, -1.14), vec2(71.0, 13.0), pressure, tooth);
				float gold = pencil_stroke(turn(tracks, 0.14), vec2(59.0, 6.0), pressure, tooth);
				wax -= red * vec3(0.13, 0.58, 0.43) * (0.93 + grain.x) + blue * vec3(0.62, 0.36, 0.06) * (0.95 - grain.x);
				wax += gold * vec3(0.27, 0.12, -0.18) + 0.16 * (pulp - 0.5);
			}
			filtered = wax - 0.41 * edge + (source - luminance(source)) * 2.0;
		}
	} else if (mode == 57) {
		float emulsion = fractal_noise(uv * vec2(14.0, 5.0)) - 0.5;
		float falloff = uv.x + 0.17 * q.y + 0.24 * emulsion;
		if (treatment == 1) falloff = dot(q, q) * 2.6 + 0.36 * emulsion + 0.29 * wide;
		float leak = smoothstep(0.36, 1.04, falloff + 0.031 * sin(TIME * 0.76));
		float burn = smoothstep(0.61, 0.97, leak);
		vec3 flare = mix(vec3(1.0, 0.13, 0.04), vec3(1.0, 0.81, 0.46), burn);
		filtered = flare * (0.073 + 0.91 * leak) + 0.56 * source + 0.24 * edge + 0.17 * wide;
	} else if (mode == 59) {
		// Fluted glass bends an entire strip of the UI along the groove normal.
		vec2 axis = turn(p, 0.16 + k * 0.52);
		float pitch = 4.9 * s;
		float flute = fract(axis.x / pitch) - 0.5;
		if (treatment == 1) flute = abs(flute) * 2.0 - 0.5;
		vec2 ray = turn(vec2(asin(flute * 1.96), 0.0), -0.16 - k * 0.52) * pitch * 0.32 * texel;
		vec3 split = vec3(plate_at(uv + ray * 1.4, 1.1), plate_at(uv + ray, 1.4), plate_at(uv + ray * 0.43, 1.1));
		vec3 spectrum = 0.5 + 0.5 * cos(flute * 5.0 + 0.017 * axis.y + vec3(0.0, 2.09, 4.18));
		float rim = pow(abs(2.0 * flute), 9.0);
		filtered = 0.075 + split * 0.77 + 0.31 * rim + (0.11 + 0.21 * flute) * spectrum;
	} else if (mode == 61) {
		float normal = soft - plate_at(uv + texel * s, 2.0);
		float horizon = uv.y * (3.1 + k * 2.3) + normal + wide * 0.67;
		float metal = 0.29 + 0.16 * sin(horizon * 6.28) + 0.56 * pow(abs(cos(horizon * 3.14)), 21.0);
		filtered = metal * vec3(0.83, 0.93, 1.0) * tint_color.rgb + 0.31 * edge;
	} else if (mode == 62) {
		vec2 cell = floor(p / s);
		float dc = plate_at((cell + 0.5) * s * texel, log2(s) - 0.62);
		float quantized = floor(dc * levels + 0.5) / levels;
		float ringing = cos(6.28 * (p.x + p.y) / s) * abs(soft - g);
		filtered = 0.1 + vec3(0.72, 0.86, 1.0) * (quantized + 0.16 * random_noise(cell)) + ringing * 0.35;
	} else if (mode == 64) {
		vec2 grid = treatment == 0 ? p : turn(p, 0.7854);
		float lines = mesh(grid, 8.0 * s, 0.85) + 0.45 * mesh(grid, 2.0 * s, 0.51);
		filtered = ink_mix(0.055 + 0.44 * g + edge + 0.41 * lines);
	} else if (mode == 65) {
		float depth = plate_at(uv, 2.9 + k * 2.7);
		float height = sqrt(depth);
		float contour = ruling(height * 126.0, 10.5 - 3.0 * k, 1.24);
		if (treatment == 0) {
			filtered = vec3(0.045, 0.088, 0.19) + vec3(0.31, 0.92, 0.98) * (height + 0.28 * edge - 0.18 * contour);
		} else {
			float terrace = floor(height * 7.0) / 7.0;
			filtered = thermal(0.13 + terrace * 0.85) * (1.0 - 0.51 * contour) + 0.17 * abs(soft - depth);
		}
	} else if (mode == 66) {
		vec2 dx = vec2(texel.x * s, 0.0);
		vec2 dy = vec2(0.0, texel.y * s);
		float x = plate_at(uv - dx, 1.25) - plate_at(uv + dx, 1.25);
		float y = plate_at(uv - dy, 1.25) - plate_at(uv + dy, 1.25);
		vec3 n = normalize(vec3(x, y, 0.28));
		if (treatment == 1) n = normalize(vec3(round(n.xy * 3.0), 1.0));
		vec3 lamp = treatment == 0 ? normalize(vec3(-1.0, 1.0, 0.22)) : normalize(vec3(1.0, 0.41, 0.54));
		filtered = vec3(0.35, 0.39, 0.54) + n * 0.32 + dot(n, lamp) * 0.29;
		if (treatment == 1) filtered += pow(max(0.0, dot(lamp, n)), 8.0) * 0.62 - 0.18 * step(0.01, length(n.xy));
	} else if (mode == 67) {
		float cut;
		if (treatment == 0) {
			float slide = p.y + p.x * 0.18 + 13.0 * soft + 26.0 * wide;
			cut = 0.46 * ruling(slide, s + 2.0, 1.0) + 0.19 * ruling(slide + 2.0, 24.0, 0.57);
		} else {
			// Acid opens a lattice of grooves most deeply where the resist is thin.
			vec2 grooves = turn(p, 0.67) + 10.0 * sin(0.04 * p.yx + 2.0 * wide);
			float etch = fractal_noise(p * 0.021 + soft);
			float resist = 0.95 + 2.4 * etch + soft;
			cut = 0.29 * mesh(grooves + 22.0 * wide, s * 2.6, resist);
			cut += 0.57 * ruling(etch * 83.0 + 51.0 * wide, 19.0, 0.94);
		}
		filtered = ink_mix(0.06 + cut + edge * 0.63);
	} else if (mode == 68) {
		vec2 cell = (floor(p / s) + 0.5) * s * texel;
		float local = plate_at(cell, 1.0 + k * 1.71);
		if (treatment == 0) {
			float signal = 0.074 + g + (g - local) * 0.91 + 0.21 * bayer4(p);
			filtered = ink_mix(signal + 0.13 * mesh(p, s * 7.0, 0.85));
		} else {
			// Lower-resolution thermal cells, quantized after the heat spreads.
			float heat = 0.68 * local + 0.32 * plate_at(cell, 5.2);
			float isotherm = floor(sqrt(heat) * 8.0 + 0.5) / 8.0;
			vec3 color = mix(paper_color.rgb, vec3(0.97, 0.19, 0.035), smoothstep(0.0, 0.65, isotherm));
			filtered = mix(color, ink_color.rgb, smoothstep(0.39, 0.82, isotherm)) * (1.0 - 0.43 * mesh(p, s, 0.72));
		}
	} else if (mode == 69) {
		float r2 = dot(q, q);
		vec2 at = 0.5 + q * (1.0 + (0.044 - r2 * 0.18) * (1.0 + k));
		float sensor = plate_at(at, 1.4);
		float scan = 0.32 + 0.68 * ruling(p.y, 5.0 + k * 7.0, 1.35 + k * 1.5);
		float gain = 0.09 + 0.29 * max(0.0, 1.0 - r2 * 4.1);
		if (treatment == 0) {
			float row = floor(p.y / 13.0);
			float shear = 1.0 - smoothstep(0.0, 0.26, abs(uv.y - 0.49));
			sensor += 0.34 * plate_at(at + texel * vec2(20.0 * shear, 0.0), 2.0);
			sensor += 0.16 * value_noise(vec2(row * 0.21, floor(p.x / 26.0) * 0.16));
		} else {
			float heat = plate_at((floor(p / s) + 0.5) * s * texel, 2.85);
			sensor = floor(5.0 * pow(heat, 0.64)) * 0.24;
			sensor += 0.31 * step(0.41, abs(heat - plate_at(at, 4.2))) + 0.19 * mesh(p, 60.0, 1.0);
		}
		filtered = ink_mix((gain + 0.64 * sensor + 0.53 * abs(sensor - wide)) * scan);
	} else if (mode == 70) {
		if (treatment == 0) {
			float glow = max(0.0, plate_at(uv, 2.7) - g);
			filtered = ink_mix(0.064 + 0.32 * g + 0.68 * edge + glow * 1.23);
		} else {
			// Red light backscatters through the support over a much wider area.
			float field = plate_at(uv, 5.8);
			float halo = max(0.0, field - 0.62 * soft);
			filtered = ink_mix(0.053 + 0.27 * soft + 1.64 * sqrt(halo));
			filtered += vec3(1.0, 0.68, 0.31) * max(0.0, wide - soft) * 0.73;
		}
	} else if (mode == 71) {
		float mid = sqrt(smoothstep(0.02, 0.85, g));
		if (treatment == 0) {
			// Local contrast separates the exposed and unexposed sides of an edge.
			float shoulder = smoothstep(0.016, 0.24, wide);
			float screen = spot_screen(turn(p, 0.68), 13.0, 0.08 + 0.31 * shoulder, 2);
			filtered = ink_mix(0.042 + 0.64 * mid + 0.51 * edge + 0.21 * shoulder - 0.22 * screen);
		} else {
			float poster = floor((mid + 0.33 * wide) * 4.0) * 0.25;
			poster += 0.24 * ruling(soft * 90.0 + p.x * 0.27, 12.0, 1.15);
			filtered = ink_mix(0.06 + poster);
		}
	} else if (mode == 72) {
		float response = 0.0;
		for (int i = 1; i <= 4; i++) {
			float f = float(i);
			vec2 offset = turn(vec2(f * s, 0.0), 1.57 * k);
			if (treatment == 0) offset *= 1.7 + f;
			float echo = plate_at(uv - offset * texel, 1.32);
			response += abs(echo - wide) * (0.78 - 0.14 * f);
		}
		if (treatment == 0) response += 0.13 * ruling(p.x + 17.0 * response, 21.0, 0.69);
		filtered = ink_mix(0.068 + 0.29 * g + response);
	} else if (mode == 73 || mode == 74) {
		float band = floor(p.y / s);
		float seed = random_noise(vec2(band, floor(signal_time * 7.0)));
		float shift = mode == 73 ? s * step(0.63, seed) * (seed - 0.5) * 7.0 : s * 0.84;
		float bleed = plate_at(uv - texel * vec2(shift, k * 2.0), 1.42);
		float scan = 0.67 + 0.33 * cos(p.y * (1.83 - k * 0.93) + (mode == 73 ? signal_time * 3.0 : 0.0));
		if (mode == 73 && treatment == 1) {
			float fold = p.x + 19.0 * sin(p.y * 0.053 + 2.5 * seed) + shift;
			float pulse = ruling(fold + 21.0 * wide, 32.0, 2.2 + 3.1 * seed);
			bleed += 0.59 * pulse + 0.23 * step(0.83, seed);
			scan *= 1.0 - 0.73 * step(0.77, random_noise(vec2(band, floor(fold / 61.0))));
		}
		if (mode == 74 && treatment == 0) {
			scan *= 0.32 + 0.82 * ruling(p.y, 8.0, 1.66);
			bleed += 0.37 * value_noise(vec2(p.x * 0.009, band * 0.22));
			bleed += 0.53 * pow(value_noise(vec2(p.x * 0.002, band)), 6.0);
		}
		if (mode == 74 && treatment == 1) {
			scan = 0.39 + 0.61 * step(0.29, fract(p.y / 13.0));
			bleed += 0.3 * value_noise(vec2(p.x * 0.003, band));
		}
		filtered = ink_mix((0.15 + 0.48 * soft + 0.64 * bleed) * scan + (mode == 73 ? seed * 0.15 : 0.0));
	} else if (mode == 75) {
		float sensor = random_noise(floor(p / (1.0 + k * 2.5)) + floor(signal_time * 8.0));
		filtered = ink_mix(0.08 + sqrt(soft) * 0.66 + sensor * (0.18 + k * 0.19));
	} else if (mode == 76 || mode == 77) {
		float pitch = mode == 76 ? s * 1.73 : s * 3.4;
		vec2 grid = p / pitch;
		if (mode == 76) {
			grid.x += 0.35 * sin(grid.y * 0.94);
			grid.y += 0.31 * sin(grid.x * 1.7);
		} else {
			grid = turn(grid, k * 0.43 - 0.14);
			grid.x += floor(grid.y) * 0.36;
		}
		vec2 cell = floor(grid);
		vec2 local = fract(grid) - 0.5;
		float seed = random_noise(cell);
		float face = step(local.x * (seed < 0.5 ? 1.0 : -1.0), local.y);
		vec2 sample_pos = turn(local, seed * 2.5 - 1.25);
		if (mode == 76) {
			sample_pos = vec2(seed < 0.5 ? -1.0 : 1.0, 1.0) * (face - 0.5) / 3.0;
			cell.y -= 0.31 * sin((cell.x + 0.5 + sample_pos.x) * 1.7);
			cell.x -= 0.35 * sin((cell.y + 0.5 + sample_pos.y) * 0.94);
		} else {
			cell.x -= cell.y * 0.36;
		}
		vec2 sample_pixel = (cell + 0.5 + sample_pos) * pitch;
		vec2 at = (mode == 76 ? sample_pixel : turn(sample_pixel, 0.14 - k * 0.43)) * texel;
		float light = plate_at(at, mode == 76 ? log2(pitch) - 1.7 : 1.2);
		float shade = mode == 76 ? 0.19 * face + 0.085 * seed : 0.29 * seed + 0.16 * sample_pos.y;
		vec3 dye = mix(vec3(0.18, 0.39, 0.88), vec3(0.42, 0.99, 0.92), seed);
		if (mode == 77) dye = mix(vec3(1.0, 0.36, 0.12), vec3(0.51, 0.18, 0.97), step(0.54, seed));
		filtered = (0.075 + shade + light * 0.64) * dye * tint_color.rgb;
	} else if (mode == 78) {
		// Voronoi lead came. Find the closest two sites in neighboring panes;
		// their distance difference is continuous across the original grid.
		float pitch = s * 1.72;
		vec2 pane_size = pitch * vec2(1.0 - 0.26 * k, 1.0 + 0.54 * k);
		vec2 grid = p / pane_size;
		vec2 nearest = vec2(0.0);
		float first = 9.0;
		float second = 9.0;
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec2 cell = floor(grid) + vec2(float(x), float(y));
				vec2 site = cell + 0.12 + 0.76 * vec2(random_noise(cell), random_noise(cell + 12.4));
				float d = dot(site - grid, site - grid);
				if (d < first) {
					second = first;
					first = d;
					nearest = site;
				} else {
					second = min(second, d);
				}
			}
		}
		float seam = (sqrt(second) - sqrt(first)) * pitch;
		float glass = smoothstep(0.8, 2.8 + k, seam);
		float glint = exp(-abs(seam - 3.2 - k) * 0.74);
		float seed = random_noise(floor(nearest) + 71.1);
		float flux = value_noise(nearest * 0.21) + 0.21 * (seed - 0.5);
		vec3 dye = mix(vec3(0.12, 0.26, 0.94), vec3(0.09, 0.92, 0.83), smoothstep(0.14, 0.55, flux));
		if (treatment == 1) dye = mix(vec3(0.21, 0.07, 0.83), vec3(0.99, 0.12, 0.24), smoothstep(0.17, 0.73, flux));
		dye = mix(dye, vec3(1.0, 0.71, 0.16), smoothstep(0.62, 0.77, flux));
		float ripple = value_noise(p * vec2(0.17, 0.061)) - 0.5;
		float intensity = plate_at(nearest * pane_size * texel, log2(pitch) - 1.17);
		vec3 pane = dye * (0.21 + seed * 0.28 + intensity * 0.74 + 0.14 * (nearest.y - grid.y) + 0.12 * ripple);
		filtered = mix(vec3(0.027, 0.03, 0.04), pane * tint_color.rgb, glass) + glint * (0.15 + 0.18 * ripple);
	} else if (mode == 79 || mode == 80 || mode == 83) {
		vec2 stone = p * (0.003 + s * 0.00043);
		float field = fractal_noise(stone + wide * 0.7);
		float fold = fractal_noise(stone.yx * 1.8 + field * (1.0 + 2.4 * k));
		if (mode == 80) {
			float vein = abs(sin(stone.x + 1.7 * stone.y + 5.2 * field + 3.0 * fold));
			float minerals = 0.64 * exp(-vein * 12.0) + 0.39 * field + 0.32 * edge;
			filtered = ink_mix(minerals);
		} else {
			float phase = mode == 79 ? 8.0 * soft + field * (8.0 + 7.0 * k) : 7.0 * fold + 8.0 * field + wide;
			vec3 spectrum = 0.5 + 0.5 * cos(phase + TIME * 0.18 + vec3(0.0, 2.094, 4.188));
			float light = mode == 79 ? 0.28 + 0.24 * pow(abs(sin(phase)), 9.0) : 0.16 + 0.49 * fold;
			filtered = tint_color.rgb * spectrum * light + 0.18 * edge + 0.13 * source;
		}
	} else if (mode == 81) {
		float heat = treatment == 0 ? wide : plate_at(uv, 5.9);
		float trace = ruling(heat * 120.0, 14.0, 0.8);
		if (treatment == 0) {
			float ember = 0.65 * sqrt(heat) + 0.41 * soft;
			filtered = ink_mix(ember) + vec3(0.95, 0.76, 0.29) * smoothstep(0.24, 0.69, ember + edge * 0.33);
		} else {
			filtered = ink_mix(0.07 + 0.72 * sqrt(heat) + 0.34 * g + 0.31 * trace);
		}
	} else if (mode == 82) {
		float column = floor(p.x / s);
		float phase = value_noise(vec2(column, TIME * 0.35));
		float distortion = (phase - 0.5) * s * 13.0;
		float melt = plate_at(uv + texel * vec2(0.0, distortion), 1.83);
		filtered = (0.08 + 0.21 * phase + 0.63 * melt) * tint_color.rgb + 0.083 * ruling(p.x, s, 0.51);
	} else if (mode == 84) {
		float radius = length(radial);
		float angle = azimuth(radial) / 6.2831853 + 0.5;
		vec2 at = vec2(fract(angle + TIME * 0.015), pow(radius * 1.4142, 0.44 + s * 0.068));
		float falloff = 1.0;
		if (treatment == 1) {
			// Log-polar sampling converts adjacent rows into a continuous spiral.
			// Mirror each repeated plate so its two boundaries meet.
			float depth = -log2(max(radius, 0.002));
			at.x = fract(at.x + depth * 0.27);
			at.y = 1.0 - abs(mod(depth * 1.18 + 2.0 * angle, 2.0) - 1.0);
			falloff = (0.54 + 0.46 * smoothstep(0.0, 0.17, at.y)) * smoothstep(0.005, 0.082, radius);
		}
		filtered = (vec3(0.17, 0.083, 0.048) + plate_at(at, 1.5) * vec3(0.94, 0.75, 0.49)) * falloff;
	} else if (mode == 85) {
		float echoes = 0.0;
		for (int i = 0; i < 5; i++) {
			float f = float(i);
			vec2 at = turn(q * screen_size, k * f * 0.13) * texel * (1.0 + f * s * 0.048) + 0.5;
			echoes += plate_at(1.0 - abs(mod(at, 2.0) - 1.0), 1.32) * (0.3 - f * 0.046);
		}
		filtered = 0.08 + tint_color.rgb * echoes;
	} else if (mode == 86) {
		// Barycentric coordinates in an equilateral lattice. Reflect the second
		// half of each rhombus to light all three bevels of every prism.
		vec2 grid = turn(p, k * 0.31) / (s * 2.27);
		grid = vec2(grid.x - grid.y * 0.57735, grid.y * 1.1547);
		vec2 local = fract(grid);
		float side = step(1.0, local.x + local.y);
		local = mix(local, 1.0 - local, side);
		vec3 bary = vec3(local, 1.0 - local.x - local.y);
		float bevel = min(bary.x, min(bary.y, bary.z));
		float seed = random_noise(floor(grid) + side * 37.0);
		vec2 ray = (bary.xy - bary.z) * s * texel * (1.0 - 2.0 * side);
		vec3 split = vec3(plate_at(uv + ray, 1.3), soft, plate_at(uv - ray, 1.3));
		vec3 rainbow = 0.5 + 0.5 * cos(3.4 * bary.y + 3.1 * seed + vec3(0.0, 2.09, 4.18));
		float shine = exp(-bevel * 36.0) * (0.18 + 0.18 * seed);
		filtered = 0.047 + split * 0.61 + rainbow * (0.085 + 0.24 * bary.x + 0.13 * side) + shine;
	} else if (mode == 87) {
		float pitch = s * 1.14;
		vec2 cell = floor(p / pitch);
		float tone = plate_at((cell + 0.5) * pitch * texel, log2(pitch) - 0.7);
		float index = floor(tone * levels);
		float strength_of_ink = 0.32 + random_noise(cell) * 0.33;
		if (treatment == 1) {
			vec2 tile = floor(uv * 2.0);
			vec2 at = fract(uv * 2.0);
			float density = plate_at(at, 1.6);
			index = dot(tile, vec2(1.0, 2.3)) + floor(density * levels + 0.33);
			strength_of_ink = 0.39 + 0.19 * spot_screen(turn(at * screen_size, 0.4), 19.0, 0.15 + density, 0);
		}
		vec3 paint = 0.54 + 0.46 * cos(index * 2.13 + vec3(0.0, 2.094, 4.188));
		filtered = paint * strength_of_ink * tint_color.rgb;
	}
	return filtered;
}
