// Modes 88–93. All spatial coordinates are measured in scaled pixels. Each
// treatment has its own optical transfer or printing geometry independent of RGB.
vec3 print_filter(vec2 uv, vec2 size, vec3 source) {
	vec2 p = uv * size;
	vec2 texel = 1.0 / size;
	float k = float(treatment);
	bool day = luminance(paper.rgb) > 0.5;
	float sign_of_ink = day ? -1.0 : 1.0;
	vec3 stock = day ? paper_color.rgb : ink_color.rgb;
	vec3 dye = tint_color.rgb;
	float g = exposure(source);
	float soft = plate_at(uv, 2.3);
	float wide = plate_at(uv, 4.6);
	float detail = g - soft;
	float fringe = soft - wide;
	vec3 chroma = source - luminance(source);
	vec3 color = mix(stock, dye, 0.07 + g * 0.51);

	if (mode == 88) {
		float density = smoothstep(0.0, 0.88, g);
		float fog = wide;
		float emulsion = 0.0;
		if (treatment == 0) {
			// A fine-grained negative with cool shadows and warm halation.
			color += max(0.0, -fringe) * vec3(0.59, 0.31, 0.11) * sign_of_ink;
			emulsion = 0.12 * (value_noise(p * 0.44) - 0.5);
		} else if (treatment == 1) {
			// Cross-process the separated plates; dye spreads across the grain.
			float red = plate_at(uv + texel * vec2(5.0, -1.0), 2.5);
			float blue = plate_at(uv - texel * vec2(1.0, 6.0), 2.0);
			color += vec3(red, soft, blue) * 0.29 * sign_of_ink;
			emulsion = 0.19 * (fractal_noise(p * 0.053) - 0.5);
		} else if (treatment == 2) {
			// Diffusion through a broad highlight screen.
			fog = sqrt(plate_at(uv, 5.8));
			color = mix(stock, dye, 0.095 + fog * 0.43);
			emulsion = 0.16 * soft - detail * 0.31;
		} else {
			// Push process: dense blacks and a crisp silver edge.
			density = floor(4.0 * g + 0.5) * 0.25;
			fog = 0.5 * abs(fringe);
			emulsion = 0.17 * (value_noise(p * vec2(0.33, 0.18)) - 0.5) + 0.47 * abs(detail);
		}
		color += sign_of_ink * (0.21 * density + 0.27 * fog + emulsion) + 0.61 * chroma;
	} else if (mode == 89) {
		vec2 axis = turn(p, 0.29 + k * 0.65);
		vec2 step_uv = turn(vec2(1.45 + 1.28 * k, 0.0), -0.29 - k * 0.65) * texel;
		float slope = plate_at(uv - step_uv, 1.2) - plate_at(uv + step_uv, 1.2);
		float bevel = slope * 0.53;
		float texture_height = 0.0;
		if (treatment == 0) {
			texture_height = 0.26 * (value_noise(axis * vec2(0.013, 0.63)) - 0.5);
		} else if (treatment == 1) {
			texture_height = 0.24 * (spot_screen(axis, 9.0, 0.28 + soft * 0.39, 2) - 0.4);
		} else if (treatment == 2) {
			texture_height = 0.15 * sin(axis.x * 0.48 + wide * 5.0);
			bevel += 0.19 * abs(detail);
		} else {
			vec2 grid = axis + vec2(5.0 * soft, 0.0);
			texture_height = 0.26 * (mesh(grid, 16.0, 1.4) - mesh(grid + 1.6, 16.0, 1.2));
		}
		color += sign_of_ink * (0.092 + 0.23 * soft + texture_height) + bevel * mix(vec3(1.0), dye, 0.24);
	} else if (mode == 90) {
		vec3 mask = phosphors(p, treatment, 0.29 + 0.61 * soft + 0.57 * wide);
		if (treatment == 3) {
			// Alternate banks of long slots behind a curved shadow mask.
			vec2 beam = p + (uv - 0.5) * dot(uv - 0.5, uv - 0.5) * 42.0;
			beam.y += 9.0 * mod(floor(beam.x / 12.0), 2.0);
			mask = phosphors(beam * 0.5, 3, 0.43 + 0.57 * soft + 0.38 * wide);
		}
		vec3 phosphor = day ? 1.0 - dye * 0.78 : dye;
		color = stock + sign_of_ink * (phosphor * (mask * 1.14 + 0.21 * wide) + vec3(0.053 + 0.16 * abs(detail)));
		color += chroma * 0.45;
	} else if (mode == 91) {
		vec2 axis = turn(p, k * 0.52);
		vec2 ray = vec2(1.0, 0.0);
		float transmission = 0.0;
		if (treatment == 0) {
			ray = 2.0 * (uv - 0.5) * (2.2 + 21.0 * dot(uv - 0.5, uv - 0.5));
			transmission = 0.42 * pow(length(uv - 0.5), 1.65);
		} else if (treatment == 1) {
			float flute = fract(axis.x / 22.0) - 0.5;
			ray = vec2(1.0, -0.48) * asin(flute * 1.96) * 7.0;
			transmission = 0.079 + 0.16 * flute + 0.15 * ruling(axis.x, 22.0, 0.74);
		} else if (treatment == 2) {
			vec2 lenslet = fract(axis / 21.0) - 0.5;
			float radius = length(lenslet);
			ray = lenslet * (13.0 + 27.0 * radius);
			float glint = exp(-66.0 * dot(lenslet + 0.17, lenslet + 0.17));
			transmission = 0.056 + 0.22 * glint + 0.12 * smoothstep(0.32, 0.49, radius) - 0.18 * mesh(axis, 21.0, 0.97);
		} else {
			float facet = fract((axis.x + abs(mod(axis.y, 38.0) - 19.0)) / 29.0);
			ray = vec2(1.0, 0.55) * (facet - 0.5) * 28.0;
			transmission = 0.18 * facet;
		}
		vec2 offset = ray * texel * (1.0 + 0.22 * activity);
		vec3 split = vec3(plate_at(uv + offset, 1.2), plate_at(uv - 0.21 * offset, 1.0), plate_at(uv - offset, 1.4));
		color += sign_of_ink * (split * 0.36 + transmission + 0.19 * wide) + chroma * 0.58;
	} else if (mode == 92) {
		// Independently screened and offset plates form rosettes in the midtones.
		float pitch = 10.0 + k * 1.81;
		vec2 a = turn(p, 0.2618 + 0.23 * k);
		vec2 b = turn(p + vec2(2.1, 1.7), 1.30899 - k * 0.17);
		float ink_a = spot_screen(a, pitch, 0.21 + 0.49 * soft, treatment);
		float ink_b = spot_screen(b, pitch * 1.05, 0.14 + 0.48 * wide, treatment == 3 ? 3 : 0);
		vec3 plate_a = day ? (1.0 - dye * 0.8) : dye;
		vec3 plate_b = mix(plate_a.brg, vec3(1.0), 0.15);
		color = stock + sign_of_ink * (0.32 * ink_a * plate_a + 0.22 * ink_b * plate_b + 0.19 * soft + 0.044);
		color += 0.24 * chroma;
	} else {
		// A diffraction grating, basket weave, moiré mesh or engraved foil.
		vec2 axis = turn(p, 0.64 + k * 0.52);
		float tilt = TIME * 0.22 + 2.8 * wide;
		float phase = dot(uv, vec2(4.8, 5.7)) + tilt;
		float specular = 0.0;
		if (treatment == 0) {
			phase += 0.61 * sin(axis.y * 0.098 + 2.0 * soft);
			specular = 0.095 * ruling(axis.y, 4.0, 0.66);
		} else if (treatment == 1) {
			float warp = mod(dot(floor(axis / 18.0), vec2(1.0)), 2.0);
			phase = 2.8 * warp + tilt + uv.y * 4.0;
			specular = 0.107 * cos(mix(axis.x, axis.y, warp) * 0.69);
		} else if (treatment == 2) {
			float weave = sin(axis.x * 0.65) + sin((axis.x + 0.12 * axis.y) * 0.69);
			phase += 1.7 * weave;
			specular = 0.086 * weave;
		} else {
			float cut = axis.y + 11.0 * sin(0.058 * axis.x + tilt) + wide * 14.0;
			phase += sin(cut * 0.37);
			specular = 0.22 * ruling(cut, 9.0, 1.2);
		}
		vec3 spectrum = 0.5 + 0.5 * cos(phase + vec3(0.0, 2.094, 4.189));
		color = mix(color, spectrum, 0.26 + 0.17 * soft) + sign_of_ink * (0.22 * detail + specular);
	}
	return color;
}
