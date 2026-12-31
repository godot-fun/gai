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

float edge_at(vec2 uv, vec2 texel) {
	// Four taps approximate a compact Sobel-like edge response without a full 3x3 convolution.
	float left = luminance(texture(ui, uv - vec2(texel.x, 0.0)).rgb);
	float right = luminance(texture(ui, uv + vec2(texel.x, 0.0)).rgb);
	float up = luminance(texture(ui, uv - vec2(0.0, texel.y)).rgb);
	float down = luminance(texture(ui, uv + vec2(0.0, texel.y)).rgb);
	return clamp(abs(right - left) + abs(down - up), 0.0, 1.0);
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
	return exposure(textureLod(ui, uv, lod).rgb);
}

vec2 turn(vec2 p, float radians) {
	vec2 axis = vec2(cos(radians), sin(radians));
	return vec2(dot(p, axis), dot(p, vec2(-axis.y, axis.x)));
}

// Signed distance to the nearest line, in pixels. A half-pixel feather keeps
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
	float pitch = layout == 0 ? 5.0 : (layout == 1 ? 8.0 : (layout == 2 ? 11.0 : 6.0));
	vec2 grid = p / vec2(pitch, pitch * (layout == 3 ? 1.8 : 1.0));
	if (layout == 1 || layout == 2) grid.x += mod(floor(grid.y), 2.0) * 0.5;
	vec2 local = fract(grid) - 0.5;
	vec3 lanes = abs(local.x + vec3(0.31, 0.0, -0.31));
	vec3 mask = 1.0 - smoothstep(vec3(0.085), vec3(0.22), lanes);
	float row = 1.0 - smoothstep(0.26, 0.5, abs(local.y));
	if (layout == 0) row = 0.67 + 0.33 * cos(6.283185 * local.y);
	if (layout == 2) {
		vec2 cell = local * vec2(1.0, 1.15);
		row = 1.0 - smoothstep(0.28, 0.46, length(cell));
	} else if (layout == 3) {
		row *= 1.0 - smoothstep(0.36, 0.49, abs(local.x));
	}
	return (0.55 + 0.45 * mask) * row * intensity;
}

// Spaced and staggered micro-glyphs with 5 by 7 cells. Each row is one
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

vec3 catalog_filter(vec2 uv, vec2 screen_size, vec3 source) {
	vec2 texel = 1.0 / screen_size;
	vec2 p = uv * screen_size;
	vec2 pixel = p;
	vec2 q = uv - 0.5;
	float k = float(treatment);
	float s = effect_scale;
	float g = exposure(source);
	float soft = plate_at(uv, 2.2);
	float wide = plate_at(uv, 4.5);
	float relief = soft - g;
	float edge = clamp(abs(relief) * 1.7 + abs(wide - soft) * 0.75, 0.0, 1.0);
	float noise = random_noise(p);
	vec3 base = adjusted(source);
	float gray = luminance(base);
	vec3 filtered = base;

	if (mode == 1) {
		// Four stocks: soft grain, hard noir, bleach retention and silver diffusion.
		float tone = g * 0.66 + 0.28 * soft + 0.1;
		if (treatment == 0) tone += 0.24 * (value_noise(p * 0.33) - 0.5);
		if (treatment == 1) tone = smoothstep(0.23, 0.31, tone + edge * 0.65) * 0.82 + 0.05;
		if (treatment == 2) tone = 0.22 + g * 0.64 + (g - wide) * 1.65 + 0.09 * ruling(p.y, 7.0, 0.62);
		if (treatment == 3) tone = 0.19 + sqrt(wide) * 0.54 + 0.32 * edge;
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
		if (protect_text) filtered *= 0.58 + 0.32 * edge - 0.36 * soft;
	} else if (mode == 6) {
		float steps = max(2.0, levels);
		float plate = floor((g * 0.45 + soft * 0.32 + wide * 0.23 + 0.11) * steps) / steps;
		if (treatment == 1) plate += 0.24 * step(bayer4(p / 3.0), 0.18 + g * 0.47);
		if (treatment == 2) plate += 0.29 * ruling(p.x + p.y, 15.0, 1.15 + wide * 2.0);
		if (treatment == 3) plate += 0.32 * abs(plate_at(uv + texel * vec2(7.0, 4.0), 1.6) - g);
		filtered = tint_color.rgb * (0.075 + plate) + (source - luminance(source)) * 1.5;
	} else if (mode == 7 || mode == 17) {
		float pitch = max(3.0, s * 1.65);
		vec2 at = (floor(p / pitch) + 0.5) * pitch * texel;
		vec3 sample_color = textureLod(ui, at, max(log2(pitch) - 1.0, 0.0)).rgb;
		float cell = floor(exposure(sample_color) * levels + 0.5) / levels;
		float grid = mesh(p, pitch, min(1.15, pitch * 0.12));
		if (mode == 7) {
			filtered = vec3(0.16 + cell * 0.73) + (sample_color - luminance(sample_color)) * 1.4;
			filtered *= 1.0 - 0.52 * grid;
		} else {
			float shadow = mesh(p - 1.0, pitch, 0.52);
			float parity = mod(dot(floor(p / pitch), vec2(1.0)), 2.0);
			filtered = ink_mix(0.19 + cell * 0.64 + 0.29 * grid + 0.12 * shadow + k * 0.23 * parity);
		}
	} else if (mode == 8 || mode == 9) {
		vec2 bent = uv + q * dot(q, q) * (mode == 8 ? 0.055 : 0.01);
		float charge = 0.18 + plate_at(bent, 1.0) * 0.55 + wide * 0.67;
		vec3 mask = phosphors(bent * screen_size, mode == 8 ? 3 - treatment * 3 : treatment, charge);
		if (mode == 8) filtered = mask * 1.32 + (source - luminance(source)) + edge * 0.31;
		else filtered = paper_color.rgb + ink_color.rgb * (mask * 1.54 + 0.16 * edge);
	} else if (mode == 10) {
		float scintillation = random_noise(floor(p / 2.0) + floor(TIME * 11.0)) - 0.5;
		filtered = ink_mix(0.12 + sqrt(g) * 0.47 + wide * 0.45 + 0.16 * scintillation + 0.17 * edge);
	} else if (mode == 11) {
		float heat = treatment == 0 ? soft * 0.36 + wide * 0.64 : max(edge, plate_at(uv, 5.8));
		float bands = ruling(heat * 118.0, 13.0, 1.1);
		filtered = thermal(clamp(0.05 + heat * 0.88, 0.0, 1.0)) * (1.0 - bands * 0.42 * k);
	} else if (mode == 12 || mode == 13) {
		float line = floor(p.y / (treatment == 0 ? 6.0 : 21.0));
		float seed = random_noise(vec2(line, floor(TIME * 5.0)));
		vec2 jump = mode == 13 ? vec2((seed - 0.5) * step(0.53, seed) * s * 8.0, 0.0) : vec2(0.0);
		vec2 shift = mode == 12 ? vec2(1.0, k * 0.54) * s * 1.8 : vec2(seed * s * 2.0, k * 2.0);
		vec2 at = uv + jump * texel;
		vec3 rgb = vec3(plate_at(at + shift * texel, 1.35), plate_at(at, 0.9), plate_at(at - shift * texel, 1.35));
		filtered = 0.054 + 0.83 * rgb + wide * 0.16;
		if (mode == 13) filtered += step(0.75, seed) * vec3(0.14, 0.03, 0.22) * (0.4 + random_noise(floor(p / 8.0)));
	} else if (mode == 14) {
		vec2 grid = p;
		if (treatment == 1) grid = vec2(p.x + p.y * 0.57735, p.x - p.y * 0.57735);
		if (treatment == 2) grid = turn(p, 0.7854);
		float plan = 0.31 * mesh(grid, 56.0, 0.83) + 0.14 * mesh(grid, 14.0, 0.5);
		if (treatment == 1) plan += 0.16 * ruling(p.y, 24.25, 0.66);
		if (treatment == 2) plan = 0.38 * spot_screen(grid, 14.0, 0.068, 0) + 0.15 * mesh(grid, 70.0, 0.68);
		filtered = ink_mix(g * 0.23 + edge * 1.21 + plan);
	} else if (mode == 15) {
		float tooth = value_noise(p * (treatment == 0 ? vec2(0.07, 0.63) : vec2(0.25, 0.18)));
		float line = ruling(p.y + p.x * 0.67 + tooth * 2.0, 6.0 + k * 7.0, 0.62 + g * 1.45);
		filtered = ink_mix(0.15 + edge * 1.34 + 0.29 * line + (0.15 + k * 0.42) * tooth);
	} else if (mode == 16) {
		float neon = treatment == 0 ? abs(soft - g) : abs(wide - soft);
		float glow = treatment == 0 ? wide : plate_at(uv, 5.7);
		filtered = paper_color.rgb + ink_color.rgb * (neon * 1.35 + glow * 0.65) + 0.56 * smoothstep(0.31, 0.7, neon);
	} else if (mode == 18) {
		float bloom = treatment == 0 ? pow(wide, 0.67) : plate_at(uv + texel * vec2(11.0, -6.0), 3.1);
		filtered = mix(source, tint_color.rgb, 0.095 + 0.73 * bloom) + 0.18 * edge;
	} else if (mode == 19) {
		float phase = (g + wide) * (1.3 + k * 1.7);
		filtered = tint_color.rgb * (0.1 + 0.73 * abs(sin(phase * 3.14159))) + (source - luminance(source));
	} else if (mode == 20) {
		vec2 axis = texel * vec2(1.0, 1.0 - k * 2.0) * s;
		float slope = plate_at(uv + axis, 1.1) - plate_at(uv - axis, 1.1);
		float brushed = value_noise(p * vec2(0.018, 0.75)) - 0.5;
		filtered = (0.33 + slope * 0.65 + brushed * (0.1 + k * 0.29)) * tint_color.rgb;
	} else if (mode == 21) {
		float split = treatment == 0 ? wide : (treatment == 1 ? edge : soft);
		float pattern = treatment == 0 ? sin(0.37 * p.y + 9.0 * split) : (treatment == 1 ? cos(0.19 * p.x) : sin(0.58 * (p.x + p.y)));
		filtered = 0.87 * ink_mix(0.86 - 0.56 * split - 0.12 * pattern);
	} else if (mode == 22) {
		float phase = TIME * 0.28 + 4.0 * wide + 2.0 * g;
		vec3 hue = 0.5 + 0.5 * cos(phase + vec3(0.0, 2.09, 4.19));
		filtered = hue * (0.18 + g * 0.41 + (0.26 + k * 0.54) * edge) + 0.19 * rotate_hue(source, phase);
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
		float sheen = pow(max(0.0, slope.x + k * 0.5), 5.0);
		filtered = (0.09 + 0.64 * refracted + 0.22 * sheen) * tint_color.rgb + 0.18 * source;
	} else if (mode == 25 || mode == 60) {
		float r2 = dot(q, q);
		float bend = (mode == 25 ? 0.19 : -0.075) * s;
		vec2 at = 0.5 + q * (1.0 + bend * (0.26 - r2));
		vec2 offset = q * texel * (mode == 25 ? 2.0 : s * 1.7);
		vec3 refract_rgb = vec3(plate_at(at + offset, 1.0), plate_at(at, 1.0), plate_at(at - offset, 1.0));
		filtered = 0.095 + refract_rgb * 0.88 + 0.18 * source;
		if (mode == 60) filtered += 0.21 * vec3(0.57, 0.77, 1.0) * pow(abs(q.x - q.y), 1.6);
	} else if (mode == 26 || mode == 27 || mode == 28 || mode == 40) {
		vec2 at = vec2(abs(q.x) * 2.0, uv.y);
		if (mode == 27) at = abs(q) * 2.0;
		if (mode == 28) {
			vec2 metric = q * screen_size / min(screen_size.x, screen_size.y);
			float wedge = 6.283185 / s;
			float angle = abs(mod(atan(metric.y, metric.x) + 0.5 * wedge, wedge) - 0.5 * wedge);
			at = vec2(cos(angle), sin(angle)) * length(metric) + vec2(0.07, 0.15);
		}
		if (mode == 40) at = 0.5 + turn(q, s * exp(-dot(q, q) * 7.0) * 0.42);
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
		float face = smoothstep(0.5, 0.501, bevel + 0.042);
		vec2 at = (cell + 0.5 + local * (0.28 + 0.5 * cut)) * pitch * texel;
		float tile = 0.19 + 0.52 * plate_at(at, 1.9) + 0.12 * random_noise(cell);
		filtered = vec3(0.78, 0.94, 1.0) * (tile - 0.23 * (local.x + local.y) * cut) * (1.0 - 0.75 * face);
	} else if (mode == 30 || mode == 38) {
		float line = floor(p.y / s);
		float jitter = random_noise(vec2(line, floor(TIME * 10.0)));
		float tear = step(0.79 - k * 0.17, jitter);
		vec2 at = uv + texel * vec2((jitter - 0.5) * s * 3.1 * tear, 0.0);
		float scan = 0.76 + 0.24 * cos(p.y * (1.2 + k * 0.51));
		if (mode == 30) {
			float v = plate_at(at, 1.25);
			filtered = vec3(plate_at(at + texel * s, 1.6), v, plate_at(at - texel * s, 1.3));
			filtered = (0.15 + filtered * 0.76 + 0.21 * tear * noise) * scan;
		} else {
			float sensor = plate_at(at, 1.2 + 1.8 * k);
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
			float paint = floor(plate_at(at, 2.2) * levels + 0.5) / levels;
			float impasto = 0.31 * (tooth - 0.5) + 0.19 * (bristle - 0.5);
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
			vec2 at = 0.5 + q * (0.92 - 0.14 * k) + texel * vec2(1.7, -2.0) * s;
			if (treatment == 1) at.x = 1.0 - at.x;
			filtered = 0.09 + tint_color.rgb * (0.49 * plate_at(at, 1.7) + 0.46 * soft);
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
		float threshold = bayer4(p / s);
		float dots = step(threshold, 0.13 + soft * 0.64);
		if (mode == 36) {
			filtered = 0.07 + vec3(dots, step(bayer4(p.yx / s), 0.39 * wide), step(1.0 - threshold, 0.13 + soft)) * 0.45;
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
		float seed = random_noise(cell + floor(TIME * (mode == 41 ? 0.45 : 2.7)));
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
		vec2 pitch = vec2(6.0, 9.0) * (1.48 + 0.64 * k);
		vec2 cell = floor(p / pitch);
		float tone = plate_at((cell + 0.5) * pitch * texel, log2(pitch.x) - 0.51);
		float ink = glyph_mask(fract(p / pitch), tone * 0.87 + 0.17 * random_noise(cell));
		filtered = ink_mix(0.045 + 0.18 * tone + ink * (0.43 + 0.38 * tone));
	} else if (mode == 44 || mode == 45) {
		float pitch = max(s * 1.36, 5.0);
		vec2 grid = p / pitch;
		if (mode == 44 && treatment == 1) grid.x += 0.5 * mod(floor(grid.y), 2.0);
		vec2 cell = floor(grid);
		vec2 local = fract(grid) - 0.5;
		vec2 at = (cell + 0.5) * pitch * texel;
		float intensity = plate_at(at, log2(pitch) - 0.8);
		if (mode == 44) {
			float d = length(local);
			float bulb = (1.0 - smoothstep(0.26, 0.4, d)) * (1.0 - d);
			filtered = vec3(0.62, 0.87, 1.0) * (0.04 + bulb * (0.36 + intensity * 1.1) + wide * 0.23);
		} else {
			float defect = 1.0 - k * step(0.87, random_noise(vec2(cell.x, 0.0)));
			vec3 lcd = 1.0 - smoothstep(vec3(0.08), vec3(0.18), abs(local.x + vec3(0.32, 0.0, -0.32)));
			filtered = 0.04 + defect * (0.18 + 0.81 * intensity) * (lcd + 0.29) * (1.0 - smoothstep(0.29, 0.48, abs(local.y)));
		}
	} else if (mode == 47 || mode == 48) {
		if (mode == 47) {
			float pitch = s * 2.1;
			float warp = k * (sin(p.x * 0.033) * 4.0 + wide * 6.0);
			float a = ruling(p.x + p.y + warp, pitch, 0.61 + g);
			float b = ruling(p.x - p.y, pitch * 1.44, 0.61 + soft);
			filtered = ink_mix(0.12 + 0.5 * a + 0.46 * b * smoothstep(0.0, 0.26, wide) + 0.62 * edge);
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
		vec2 shift = vec2(s * 1.6, 0.0) * texel;
		float left = plate_at(uv - shift, 1.0);
		float right = plate_at(uv + shift, 1.0);
		filtered = vec3(left, right, right) * 0.74 + 0.13 + 0.2 * soft;
		if (treatment == 1) filtered *= 0.55 + 0.45 * step(0.5, fract(p.y / 6.0));
	} else if (mode == 50) {
		float radius = max(length(q), 0.018);
		float angle = atan(q.y, q.x) / 6.283185 + 0.5;
		vec2 at = vec2(angle, fract(s * 0.08 / radius - TIME * 0.1));
		filtered = vec3(0.6, 0.81, 1.0) * (0.1 + 0.82 * plate_at(at, 1.35));
	} else if (mode == 51 || mode == 52) {
		float charge = 0.0;
		for (int i = 1; i <= 5; i++) {
			float f = float(i);
			vec2 lag = mode == 51 ? vec2(f * f, k * f * 2.0) : vec2(0.0, f * f);
			charge += plate_at(uv - lag * s * 0.31 * texel, 1.0 + f * 0.24) * (0.33 - f * 0.045);
		}
		float scan = mode == 51 ? 1.0 : 0.57 + 0.43 * cos(1.36 * p.y + TIME * 2.7 + k * p.x * 0.34);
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
			filtered = ink_mix(0.035 + 0.18 * fiber + chalk) + k * (source - luminance(source)) * 1.5;
		} else if (mode == 55) {
			vec2 bleed = texel * (vec2(fiber, pulp) - 0.5) * s * 2.5;
			float pigment = plate_at(uv + bleed, 1.32 + k);
			float wet = 0.38 * wide + 0.42 * pigment + 0.56 * pulp;
			float rim = exp(-abs(wet - 0.43) * 24.0);
			filtered = ink_mix(0.76 * smoothstep(0.21, 0.62, wet) + 0.32 * rim);
		} else {
			float nib = ruling(axis.y + fiber * 3.0, 4.5 + k * 3.0, 0.56 + soft);
			filtered = vec3(0.37, 0.33, 0.28) + 0.25 * nib - 0.28 * edge + 0.36 * (pulp - 0.5);
			filtered += (source - luminance(source)) * 2.0;
		}
	} else if (mode == 57) {
		float falloff = pow(abs(q.x) * 2.0, 1.9 + 3.2 * k);
		float leak = 0.13 + 0.51 * falloff + 0.24 * wide + 0.06 * sin(TIME * 0.76);
		filtered = vec3(1.0, 0.3 + leak * 0.41, 0.08) * leak + source * 0.5 + edge * 0.27;
	} else if (mode == 59 || mode == 86) {
		vec2 grid = p / (s * (mode == 59 ? 4.0 : 1.5));
		vec2 local = fract(grid);
		float side = step(local.x, local.y);
		vec2 id = floor(grid) + side * 37.0;
		float seed = random_noise(id);
		vec2 shift = vec2(seed - 0.5, random_noise(id + 7.0) - 0.5) * s * texel * 2.1;
		vec3 rgb = vec3(plate_at(uv + shift, 1.3), plate_at(uv - shift.yx, 1.0), plate_at(uv - shift, 1.3));
		float glint = exp(-abs(local.x - local.y) * (mode == 59 ? 27.0 : 11.0));
		vec3 foil = 0.5 + 0.5 * cos(seed * 6.28 + vec3(0.0, 2.09, 4.18));
		filtered = 0.054 + 0.61 * rgb + foil * (0.11 + 0.18 * seed) + glint * (0.09 + 0.14 * k);
		if (mode == 86) filtered *= 0.56 + 0.44 * side;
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
		float contour = ruling(depth * 126.0, 10.5 - 3.0 * k, 0.91);
		filtered = thermal(0.085 + depth * 0.88) * (1.0 - 0.56 * contour) + edge * 0.31;
	} else if (mode == 66) {
		vec2 dx = vec2(texel.x * s, 0.0);
		vec2 dy = vec2(0.0, texel.y * s);
		float x = plate_at(uv - dx, 1.25) - plate_at(uv + dx, 1.25);
		float y = plate_at(uv - dy, 1.25) - plate_at(uv + dy, 1.25);
		vec3 n = normalize(vec3(x, y, 0.28));
		filtered = vec3(0.35, 0.39, 0.54) + n * 0.32 + dot(n, normalize(vec3(-1.0, 1.0, 0.22))) * 0.29;
	} else if (mode == 67) {
		float cut = ruling(p.y + p.x * (0.18 + k * 0.64) + 13.0 * soft + 26.0 * wide, s + 2.0, 1.0);
		filtered = ink_mix(0.06 + 0.46 * cut + edge * 0.63);
	} else if (mode == 68) {
		vec2 cell = (floor(p / s) + 0.5) * s * texel;
		float local = plate_at(cell, 1.0 + k * 1.71);
		float signal = 0.12 + g + (g - local) * 0.71 + 0.17 * bayer4(p / (1.0 + 2.0 * k));
		filtered = ink_mix(signal + k * local * 0.5);
	} else if (mode == 69) {
		float scan = 0.25 + 0.68 * step(0.5, fract(p.y / (4.0 + k * 7.0)));
		filtered = ink_mix((0.15 + 0.66 * g + edge) * scan);
	} else if (mode == 70) {
		float glow = max(0.0, plate_at(uv, 2.7 + k * 2.67) - g);
		filtered = ink_mix(0.064 + 0.32 * g + 0.59 * edge + glow * (0.84 + 0.88 * k));
	} else if (mode == 71) {
		float mid = sqrt(smoothstep(0.02, 0.85, g));
		float poster = floor((mid + 0.33 * wide) * 4.0) * 0.25;
		filtered = ink_mix(0.06 + (treatment == 0 ? mid + 0.21 * edge : poster));
	} else if (mode == 72) {
		float response = 0.0;
		for (int i = 1; i <= 4; i++) {
			float f = float(i);
			vec2 offset = turn(vec2(f * s, 0.0), 1.57 * k);
			response += plate_at(uv - offset * texel, 1.5) * (0.39 - 0.067 * f);
		}
		filtered = ink_mix(0.086 + 0.49 * g + response);
	} else if (mode == 73 || mode == 74) {
		float band = floor(p.y / s);
		float seed = random_noise(vec2(band, floor(TIME * 7.0)));
		float shift = mode == 73 ? s * step(0.63, seed) * (seed - 0.5) * 7.0 : s * 0.84;
		float bleed = plate_at(uv - texel * vec2(shift, k * 2.0), 1.42);
		float scan = 0.72 + 0.28 * cos(p.y * (1.83 - k * 0.93) + (mode == 73 ? TIME * 3.0 : 0.0));
		filtered = ink_mix((0.15 + 0.48 * soft + 0.64 * bleed) * scan + (mode == 73 ? seed * 0.15 : 0.0));
	} else if (mode == 75) {
		float sensor = random_noise(floor(p / (1.0 + k * 2.5)) + floor(TIME * 8.0));
		filtered = ink_mix(0.08 + sqrt(soft) * 0.66 + sensor * (0.18 + k * 0.19));
	} else if (mode == 76) {
		float poly_size = max(effect_scale, 6.0);
		vec2 poly_grid = pixel / poly_size;
		vec2 poly_cell = floor(poly_grid);
		vec2 poly_local = fract(poly_grid);
		float poly_triangle = step(poly_local.x + poly_local.y, 1.0);
		vec2 poly_center = poly_cell + (poly_triangle > 0.5 ? vec2(0.333, 0.333) : vec2(0.667, 0.667));
		vec2 poly_uv = poly_center * poly_size / screen_size;
		filtered = floor(adjusted(textureLod(ui, poly_uv, 0.0).rgb) * levels + 0.5) / levels;
	} else if (mode == 77) {
		float cubist_size = max(effect_scale * 3.0, 18.0);
		vec2 cubist_cell = floor(pixel / cubist_size);
		vec2 cubist_local = fract(pixel / cubist_size) - 0.5;
		float cubist_seed = random_noise(cubist_cell);
		float cubist_angle = (cubist_seed - 0.5) * 1.8;
		mat2 cubist_rotation = mat2(vec2(cos(cubist_angle), sin(cubist_angle)), vec2(-sin(cubist_angle), cos(cubist_angle)));
		vec2 cubist_rotated = cubist_rotation * cubist_local;
		vec2 cubist_uv = (cubist_cell + cubist_rotated + 0.5) * cubist_size / screen_size;
		filtered = textureLod(ui, cubist_uv, 0.0).rgb * tint_color.rgb;
	} else if (mode == 78) {
		float glass_size = max(effect_scale, 8.0);
		vec2 glass_grid = pixel / glass_size;
		vec2 glass_id = floor(glass_grid);
		vec2 glass_local = fract(glass_grid);
		vec2 glass_point = vec2(random_noise(glass_id), random_noise(glass_id + 17.3)) * 0.55 + 0.225;
		float glass_distance = length(glass_local - glass_point);
		vec2 glass_sample_uv = (glass_id + glass_point) * glass_size / screen_size;
		vec3 glass_color = floor(texture(ui, glass_sample_uv).rgb * 6.0 + 0.5) / 6.0 * tint_color.rgb;
		float glass_lead = (1.0 - smoothstep(0.4, 0.48, glass_distance)) * smoothstep(0.04, 0.11, glass_distance);
		filtered = glass_color * glass_lead;
	} else if (mode == 79) {
		float film_flow = fractal_noise(uv * (4.0 + effect_scale * 0.35) + vec2(TIME * 0.05, -TIME * 0.035));
		float film_phase = gray * 8.0 + film_flow * 10.0;
		vec3 iridescence = 0.5 + 0.5 * cos(film_phase + vec3(0.0, 2.094, 4.188));
		filtered = mix(base, iridescence, 0.58 + edge * 0.2);
	} else if (mode == 80) {
		vec2 marble_position = uv * (3.0 + effect_scale * 0.32);
		float marble_noise = fractal_noise(marble_position + vec2(TIME * 0.015, 0.0));
		float marble_vein = abs(sin((marble_position.x + marble_noise * 2.8) * 3.14159265));
		marble_vein = smoothstep(0.72, 0.96, marble_vein);
		filtered = mix(paper_color.rgb, ink_color.rgb, marble_vein * 0.82 + edge * 0.12);
	} else if (mode == 81) {
		float local_soft = luminance(textureLod(ui, uv, 3.5).rgb);
		float heat = 0.11 + smoothstep(0.01, 0.58, local_soft) * 0.61 + 0.28 * gray;
		filtered = mix(paper_color.rgb, ink_color.rgb, heat);
	} else if (mode == 82) {
		float melt_column = floor(pixel.x / max(effect_scale, 2.0));
		float melt_amount = random_noise(vec2(melt_column, floor(TIME * 0.7))) * effect_scale * 5.0;
		float melt_wave = sin(pixel.x * 0.025 + TIME * 1.7) * effect_scale;
		vec2 melt_uv = uv - vec2(0.0, (melt_amount + melt_wave) * texel.y * (0.3 + (1.0 - gray)));
		filtered = textureLod(ui, melt_uv, 0.0).rgb * tint_color.rgb;
	} else if (mode == 83) {
		float fractal = fractal_noise(uv * (4.0 + effect_scale * 0.42) + vec2(TIME * 0.04, -TIME * 0.03));
		vec3 fractal_color = 0.5 + 0.5 * cos(fractal * 9.0 + TIME * 0.15 + vec3(0.0, 2.0, 4.0));
		filtered = mix(base, fractal_color * tint_color.rgb, 0.52);
	} else if (mode == 84) {
		vec2 centered = uv - 0.5;
		float radius = length(centered);
		float angle = atan(centered.y, centered.x) / 6.2831853 + 0.5;
		vec2 polar_uv = vec2(fract(angle + TIME * 0.015), pow(radius * 1.4142, 0.72 + effect_scale * 0.04));
		filtered = adjusted(textureLod(ui, polar_uv, 0.0).rgb);
	} else if (mode == 85) {
		vec2 infinity_center = uv - 0.5;
		vec3 infinity_color = source * 0.38;
		infinity_color += texture(ui, infinity_center * 1.35 + 0.5).rgb * 0.27;
		infinity_color += texture(ui, infinity_center * 1.8 + 0.5).rgb * 0.19;
		infinity_color += texture(ui, infinity_center * 2.45 + 0.5).rgb * 0.11;
		infinity_color += texture(ui, infinity_center * 3.2 + 0.5).rgb * 0.05;
		filtered = infinity_color * tint_color.rgb;
	} else if (mode == 86) {
		float shard_size = max(effect_scale, 7.0);
		vec2 shard_grid = pixel / shard_size;
		vec2 shard_id = floor(shard_grid);
		vec2 shard_local = fract(shard_grid);
		float shard_half = step(shard_local.x, shard_local.y);
		vec2 shard_direction = normalize(vec2(random_noise(shard_id) - 0.5, random_noise(shard_id + 21.0) - 0.5) + vec2(0.001));
		vec2 shard_shift = shard_direction * shard_size * (0.08 + shard_half * 0.14) * texel;
		filtered = vec3(textureLod(ui, uv + shard_shift, 0.0).r, textureLod(ui, uv - shard_shift.yx, 0.0).g, textureLod(ui, uv - shard_shift, 0.0).b);
	} else if (mode == 87) {
		float pop_size = max(effect_scale, 6.0);
		vec2 pop_id = floor(pixel / pop_size);
		vec2 pop_uv = (pop_id * pop_size + pop_size * 0.5) / screen_size;
		vec3 pop_source = textureLod(ui, pop_uv, 0.0).rgb;
		float pop_gray = luminance(pop_source);
		vec3 pop_a = vec3(1.0, 0.18, 0.42) * tint_color.rgb;
		vec3 pop_b = vec3(0.05, 0.78, 1.0);
		vec3 pop_c = vec3(1.0, 0.88, 0.12);
		filtered = pop_gray < 0.34 ? pop_a : (pop_gray < 0.67 ? pop_b : pop_c);
		filtered *= 0.82 + 0.18 * step(0.5, random_noise(pop_id));
	}
	return filtered;
}
