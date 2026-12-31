// Photographic processes

// A finite light source projects a wider penumbra towards the far edge.
vec3 noir(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	float diffused = plate_at(uv, 4.8);
	float emulsion = plate_at(uv, 1.65);
	float pitch = clamp(0.12 * min(size.x, size.y), 36.0, 108.0);
	float plane = (p.y + 0.46 * p.x) / (pitch * (1.0 + 0.19 * uv.x));
	float edge = abs(fract(plane + 0.18) - 0.5);
	float focus = 0.021 + 0.17 * uv.y * uv.y + 0.047 * diffused;
	float slit = 1.0 - smoothstep(0.194 - focus, 0.194 + focus, edge);
	float penumbra = 1.0 - smoothstep(0.11, 0.46, edge);
	float rail = abs(fract((p.x - p.y * 0.18) / (pitch * 4.8) + 0.27) - 0.5);
	float shade = smoothstep(0.014, 0.062 + focus * 0.34, rail);
	float light = 0.23 + 0.77 * exp(-3.7 * dot(uv - vec2(0.74, 0.33), uv - vec2(0.74, 0.33)));
	float haze = 0.08 * fractal_noise(p * vec2(0.003, 0.009)) + 0.08 * penumbra;
	float beam = (0.65 * slit + haze) * light * (0.3 + 0.7 * shade);
	float key = 0.25 * diffused + 0.36 * emulsion;
	vec3 shadow = vec3(0.022, 0.03, 0.047);
	vec3 lamp = vec3(1.0, 0.954, 0.84);
	return stock(mix(shadow, lamp, 0.02 + beam + key), mix(vec3(0.98, 0.96, 0.9), shadow, 0.38 + key - 0.53 * beam));
}

// The edges of a hand-poured plate collect two silver tide lines.
// Follow the short side on small viewports so a clear centre survives.
vec3 photographic_plate(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	float broad = plate_at(uv, 4.6);
	float fine = plate_at(uv, 1.8);
	vec2 border = min(uv, 1.0 - uv) * size;
	float pool = fractal_noise(p * 0.014);
	float salt = value_noise(p * vec2(0.023, 0.31));
	float scale = clamp(min(size.x, size.y) / 460.0, 0.32, 1.35);
	float dist = min(border.x, border.y) / scale + (pool - 0.5) * 74.0 + salt * 3.8;
	float stain = 1.0 - smoothstep(-4.0, 63.0, dist);
	float rim = exp(-abs(dist - 15.0) * 0.26) + 0.68 * exp(-abs(dist - 24.0 + salt * 3.0) * 0.46);
	float clumps = fractal_noise(p * vec2(0.0037, 0.012) + 0.9 * pool);
	float latent = 0.2 + 0.45 * broad + 0.5 * abs(fine - broad) + 0.46 * max(0.0, plate_at(uv, 5.9) - fine);
	float silver = latent + 0.45 * (clumps - 0.5) + 0.27 * (pool - 0.5) + 0.115 * salt;
	vec3 emulsion = stock(mix(vec3(0.05, 0.065, 0.09), vec3(0.74, 0.84, 0.9), silver),
		mix(vec3(1.0, 0.95, 0.86), vec3(0.17, 0.23, 0.31), silver));
	vec3 edge = mix(vec3(0.11, 0.064, 0.051), vec3(0.87, 0.52, 0.2), 0.18 + 0.39 * pool);
	vec3 image = mix(emulsion, edge, stain * (0.55 + 0.45 * salt));
	return mix(image, vec3(1.0, 0.88, 0.61), clamp(rim * (0.7 + 0.57 * salt), 0.0, 1.0));
}

// Successive emulsion layers saturate at different distances from the leak.
// Return red light to the unexposed side of high-contrast edges (halation).
vec3 light_leak(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	float fine = plate_at(uv, 1.4);
	float broad = plate_at(uv, 4.2);
	float glow = max(0.0, plate_at(uv, 5.65) - fine);
	float cloud = fractal_noise(p * vec2(0.013, 0.006));
	float streak = value_noise(p * vec2(0.52, 0.0017));
	float gate = uv.x + 0.16 * uv.y + 0.09 * sin(4.5 * uv.y + 0.12 * signal_time);
	float edge = gate + (cloud - 0.5) * 0.22 + 0.005 * streak + 0.081 * broad;
	float leak = 1.0 - smoothstep(0.009, 0.33, abs(edge - 0.89));
	float flash = 1.0 - smoothstep(0.0, 0.115, abs(edge - 0.89));
	float flare = 0.49 * exp(-abs(uv.x + 0.26 * uv.y - 0.17) * 12.0);
	vec3 dye = stock(vec3(0.018, 0.066, 0.104), vec3(0.98, 0.93, 0.81));
	float silver = 0.36 * fine + 0.41 * broad;
	dye += stock(vec3(0.5, 0.78, 0.72), vec3(-0.91, -0.48, -0.39)) * silver;
	float red = leak * (0.91 + 0.16 * cloud) + flare + 0.58 * glow;
	float amber = smoothstep(0.72, 0.97, edge) * (0.78 + 0.22 * cloud);
	vec3 burn = vec3(1.0, 0.116 + 0.45 * amber, 0.047) * (0.94 + 0.06 * streak);
	dye = mix(dye, burn, min(0.96, red + 0.23 * amber));
	return mix(dye, vec3(1.0, 0.97, 0.69), flash * (0.76 + 0.13 * streak));
}

// Draw solid, offset and hidden edges from the same plan. Dashed projections
// also expose the contours when the original text is masked at its true position.
vec3 cyanotype(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	float broad = plate_at(uv, 4.8);
	float fine = plate_at(uv, 1.9);
	float contour = length(plate_gradient(uv, 2.0 / size, 1.3));
	vec2 offset = vec2(26.0, -15.0) / size;
	vec2 slopes = abs(plate_gradient(uv - offset, 4.8 / size, 3.1));
	float ghost = max(slopes.x, slopes.y) - 0.84 * min(slopes.x, slopes.y);
	float projection = abs(plate_at(uv - offset, 3.0) - fine);
	float minor = mesh(p, 16.0, 0.39);
	float grid = mesh(p, 96.0, 0.65);
	float ticks = max(ruling(p.x, 8.0, 0.48) * ruling(p.y, 96.0, 4.1),
		ruling(p.y, 8.0, 0.48) * ruling(p.x, 96.0, 4.1));
	vec2 axis = turn(p, -0.526);
	float hatch = ruling(axis.y, 6.5, 0.76);
	float guide = ruling(axis.y, 83.2, 0.56);
	float hidden = ruling(p.x + p.y, 12.0, 3.83);
	float dimension = ruling(p.y, 96.0, 0.54) * ruling(p.x + 0.5 * p.y, 384.0, 82.0);
	float key = 0.077 * minor + 0.23 * grid + 0.48 * ticks + 0.13 * guide;
	key += 0.24 * broad + 1.18 * contour + 0.34 * hidden * ghost + 0.52 * hatch * projection;
	float fibre = fractal_noise(p * 0.008);
	vec3 base = stock(vec3(0.022, 0.14, 0.34), vec3(0.86, 0.93, 0.98)) + 0.12 * (fibre - 0.5);
	vec3 line = stock(vec3(0.74, 0.98, 1.0), vec3(0.018, 0.13, 0.39));
	vec3 image = mix(base, line, clamp(key, 0.0, 1.0));
	return mix(image, stock(vec3(1.0, 0.75, 0.33), vec3(0.85, 0.22, 0.045)), max(0.27 * smoothstep(0.07, 0.23, ghost) * hidden, dimension * 0.85));
}

// Treat local contrast as an emitter and diffuse it over several radii.
// The cold end has its own long wavelength field even on unprinted paper.
vec3 thermogram(vec2 uv, vec2 size) {
	vec2 p = uv * size;
	float core = plate_at(uv, 2.5);
	float spread = plate_at(uv, 5.3);
	float ambient = plate_at(uv, 7.1);
	float plume = fractal_noise(p * vec2(0.004, 0.008) + 0.47 * spread);
	float current = fractal_noise(p * 0.0057 + vec2(1.9, 3.8) * plume);
	float energy = 0.24 * core + 0.53 * spread + 0.48 * ambient + 0.56 * abs(spread - core);
	float heat = clamp(0.016 + 0.29 * plume + 0.74 * (current - 0.41) + energy, 0.0, 1.0);
	vec3 cold = mix(vec3(0.016, 0.013, 0.102), vec3(0.19, 0.075, 0.65), smoothstep(0.02, 0.31, heat));
	vec3 mid = mix(cold, vec3(0.82, 0.045, 0.28), smoothstep(0.27, 0.56, heat));
	vec3 hot = mix(mid, vec3(1.0, 0.55, 0.038), smoothstep(0.48, 0.78, heat));
	vec3 image = mix(hot, vec3(1.0, 1.0, 0.83), smoothstep(0.71, 0.97, heat));
	float pixels = 0.074 * mesh(p, 5.0, 0.31);
	return stock(image * (1.0 - pixels), mix(vec3(1.0, 0.96, 0.86), image, 0.45 + 0.53 * heat) + pixels);
}

// Electronic signals
