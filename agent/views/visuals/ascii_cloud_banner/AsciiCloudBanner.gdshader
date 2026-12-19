shader_type canvas_item;
render_mode unshaded;

uniform sampler2D underlay : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform vec2 resolution = vec2(1920.0, 1080.0);
uniform float elapsed = 0.0;
uniform float event_energy : hint_range(0.0, 2.0) = 0.0;
uniform float completion_fade : hint_range(0.0, 1.0) = 1.0;
uniform vec4 ink_color : source_color = vec4(1.0);
uniform float light_mode : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D glyph_atlas : filter_linear, repeat_disable;
uniform sampler2D text_map : filter_nearest, repeat_disable;
uniform vec2 atlas_size = vec2(576.0, 672.0);
uniform vec2 atlas_cell_size = vec2(24.0, 28.0);
uniform float text_length = 0.0;
uniform float ready_slots = 0.0;
uniform float ramp_size = 11.0;
uniform vec4 depth_color : source_color;
uniform vec4 crest_color : source_color;
uniform float pulse_age = 10.0;

float hash21(vec2 p) {
	vec3 p3 = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float glyph_alpha(vec2 point, float index) {
	float columns = atlas_size.x / atlas_cell_size.x;
	vec2 atlas_cell = vec2(mod(index, columns), floor(index / columns));
	vec2 atlas_pixel = (atlas_cell + 0.5) * atlas_cell_size + (point - 0.5) * (atlas_cell_size - 1.0);
	vec2 uv = atlas_pixel / atlas_size;
	vec2 tap = vec2(0.48, 0.48) / atlas_size;
	return 0.25 * (texture(glyph_atlas, uv + tap).a + texture(glyph_atlas, uv - tap).a
		+ texture(glyph_atlas, uv + vec2(tap.x, -tap.y)).a + texture(glyph_atlas, uv + vec2(-tap.x, tap.y)).a);
}

// A narrow illuminated edge and a longer, softly folded underside.
float bank(float d, float width) {
	float falloff = d / (width * (0.42 + 0.58 * smoothstep(-0.04, 0.04, d)));
	return exp2(-falloff * falloff);
}

// A few luminous flecks lift out of the wave. Each tile has its own phase and trajectory.
float spray(vec2 pixel, float pitch, float t) {
	vec2 grid = pixel / (pitch * 5.0) + vec2(-0.32, 0.45) * t;
	vec2 tile = floor(grid);
	float seed = hash21(tile);
	vec2 offset = vec2(seed, hash21(tile + 23.0)) * 0.68 + 0.16;
	vec2 p = (fract(grid) - offset) * pitch * 5.0;
	float flash = pow(0.5 + 0.5 * sin(t * 4.0 + seed * TAU), 4.0);
	float core = 1.0 - smoothstep(0.35, 1.65, length(p));
	float rays = exp2(-min(abs(p.x), abs(p.y)) * 2.8 - length(p) * 0.39);
	return flash * (core + rays + 0.19 * exp2(-dot(p, p) * 0.055));
}

// Compare the original strokes and their surroundings with a line-sized average.
// Quiet surfaces keep the full wave, while chat text gets a soft margin on either theme.
float readability(vec2 uv) {
	vec3 pixel = textureLod(underlay, uv, 0.0).rgb;
	vec3 local = textureLod(underlay, uv, 2.5).rgb;
	vec3 line = textureLod(underlay, uv, 4.8).rgb;
	vec3 contrast = max(abs(pixel - line), abs(local - line) * 1.25);
	float threshold = mix(0.125, 0.094, light_mode);
	return 1.0 - smoothstep(0.013, threshold, max(contrast.r, max(contrast.g, contrast.b)));
}

// Each current carries its own rows of type. Anchor the row to a fraction of the
// wave height so it can rise through the illuminated edge without shearing too far.
float lettering(vec2 pixel, float ridge, float pitch, float speed, float bend,
		float width, float intensity, float pulse, float phase) {
	vec2 cell_size = vec2(pitch, pitch * 1.14);
	float row = (pixel.y - resolution.y * (0.5 + bend * (ridge - 0.5))) / cell_size.y;
	float seed = hash21(vec2(floor(row), phase));
	float drift = elapsed * speed * (0.78 + 0.44 * seed);
	vec2 grid = vec2(pixel.x / pitch - drift + seed, row);
	vec2 cell = floor(grid);
	vec2 local = fract(grid);
	float random_value = hash21(cell + phase);
	float d = (pixel.y + (0.5 - local.y) * cell_size.y) / resolution.y - ridge;
	float fold = 0.87 + 0.13 * sin(d * 115.0 + phase + elapsed * 0.74);
	float sparkle = 0.5 + 0.5 * sin(TAU * random_value + elapsed * 1.1);
	float strength = bank(d, width) * intensity * fold * (0.74 + 0.38 * random_value + 0.17 * sparkle + 0.22 * pulse);
	if (strength <= 0.045) {
		return 0.0;
	}

	// Each row starts at a different position. Echo progressively longer phrases in
	// unfilled blocks without shifting the whole cloud when a new token arrives.
	float capacity = float(textureSize(text_map, 0).x);
	float index = mod(cell.x + floor(seed * capacity), capacity);
	for (int i = 0; i < 5; i++) {
		if (index < text_length) {
			break;
		}
		capacity *= 0.5;
		index = mod(index, capacity);
	}
	float weight = 0.0;
	float slot = 0.0;
	if (index < text_length) {
		vec2 entry = texelFetch(text_map, ivec2(int(index), 0), 0).rg;
		slot = entry.r;
		if (slot >= 0.0 && slot < ready_slots) {
			float reveal = smoothstep(0.0, 0.24, elapsed - entry.g - random_value * 0.09);
			weight = smoothstep(0.29, 0.57, strength) * reveal;
		}
	}
	float glyph = 0.0;
	if (weight < 1.0) {
		float ramp = clamp(strength, 0.0, 1.0) * (ramp_size - 1.0);
		glyph = mix(glyph_alpha(local, floor(ramp)), glyph_alpha(local, ceil(ramp)), fract(ramp));
	}
	if (weight > 0.0) {
		glyph = mix(glyph, glyph_alpha(local, slot), weight);
	}
	return min(glyph * 1.52, 1.0) * smoothstep(0.045, 0.87, strength);
}

// A bundle of silk-thin trajectories opens above the crest and folds back into it.
float strands(float offset, float spread, float flow, float scale) {
	float p = offset / spread;
	float lane = p * 6.0 + 0.24 * sin(p * 5.0 + flow);
	float distance_px = abs(fract(lane + 0.5) - 0.5) * spread * scale / 6.0;
	float line = 1.0 - smoothstep(0.0, 1.25, distance_px);
	float taper = exp2(-p * p * 1.8) * smoothstep(9.0, 32.0, spread * scale);
	return line * taper * (0.56 + 0.44 * cos(lane * 1.7 - flow));
}

void fragment() {
	vec2 pixel = UV * resolution;
	float t = elapsed * 0.34;
	float aspect = clamp(resolution.x / resolution.y, 1.05, 2.8);
	float x = UV.x * aspect;
	float wind = 4.3 * x - t;
	float swell = sin(wind + 0.48 * sin(3.1 * x + t * 0.73));
	float curl = sin(8.0 * x + 1.6 * swell - t * 1.35);
	float wave = 0.515 + 0.145 * swell + 0.038 * curl;
	float far_wave = 0.405 + 0.138 * sin(3.6 * x + t * 0.54 + 2.1) + 0.041 * sin(7.2 * x + t);
	float near_wave = 0.69 + 0.115 * sin(5.1 * x - t * 1.23 + 1.8) - 0.055 * swell;
	float width = 0.102 + 0.042 * sin(5.7 * x - t + 1.4);
	float distance_to_center = abs(UV.x - 0.5);
	float pulse = bank(distance_to_center - pulse_age * 0.37, 0.085);
	float pitch = clamp(resolution.y / 57.0, 10.5, 18.0);
	vec3 offsets = UV.y - vec3(wave, far_wave, near_wave);
	float front = bank(offsets.x, width);
	float back = bank(offsets.y, 0.11);
	float foreground = bank(offsets.z, 0.08);
	float letters = 0.0;
	if (front > 0.008) {
		letters = lettering(pixel, wave, pitch, 1.35, 0.52, width, 1.0, pulse, 3.0);
	}
	if (back > 0.008 && front < 0.72) {
		float far_type = lettering(pixel, far_wave, pitch * 0.74, -0.54, 0.42, 0.11, 0.79, pulse, 17.0);
		letters = max(letters, far_type * 0.74 * (1.0 - smoothstep(0.04, 0.72, front)));
	}
	if (foreground > 0.008) {
		float near_type = lettering(pixel, near_wave, pitch * 1.23, 1.85, 0.56, 0.08, 0.88, pulse, 31.0);
		letters = max(letters * (1.0 - smoothstep(0.2, 0.94, foreground)), near_type * 0.88);
	}
	float alpha = letters * (0.64 + event_energy * 0.085);

	vec3 lines = abs(offsets) * resolution.y;
	float sheen = 0.64 + 0.36 * sin(9.0 * x - t * 2.8 + curl);
	float glint = pow(0.5 + 0.5 * cos(7.4 * x - 4.1 * t), 18.0);
	vec3 rim = 1.0 - smoothstep(vec3(0.0), vec3(1.55), lines);
	vec3 glow = exp2(-lines * 0.062);
	float thread = dot(rim * 0.52 + glow * 0.16, vec3(1.0, 0.36, 0.57)) * (sheen + pulse * 0.72 + glint * 0.76);
	float spread = 0.052 + 0.044 * sin(wind + curl * 0.76);
	float veil = strands(offsets.x + spread * 0.57, spread, wind - 2.4 * t, resolution.y);
	float wake = strands(offsets.z - 0.013, 0.046 + 0.033 * curl, wind + t * 2.0, resolution.y);
	thread += (veil + 0.55 * wake) * (0.26 + 0.2 * sheen + pulse * 0.26);
	// Tiny luminous points follow the main current, with a brighter pair on tool pulses.
	float travel = abs(fract((7.4 * x - 4.1 * t) / TAU + 0.5) - 0.5) * (resolution.x / aspect * TAU / 7.4);
	float pulse_distance = abs(distance_to_center - pulse_age * 0.37) * resolution.x;
	float along = min(travel, pulse_distance);
	float focus = length(vec2(along, lines.x));
	float beacon = exp2(-focus * 0.155) + 0.27 * exp2(-focus * 0.045);
	beacon += 0.62 * exp2(-lines.x * 1.4 - along * 0.037) + 0.56 * exp2(-along * 1.6 - lines.x * 0.11);
	float fleck = spray(pixel, pitch, t) * bank(wave - UV.y, 0.29) * (0.47 + 0.16 * event_energy);
	alpha = max(alpha, thread) + fleck + beacon * (0.67 - 0.32 * light_mode);

	float light = max(front * (1.0 - 0.55 * foreground), foreground * 0.61);
	vec3 ink = mix(depth_color.rgb, ink_color.rgb, smoothstep(0.0, 0.82, light));
	ink = mix(ink, crest_color.rgb, clamp(front * (0.12 + 0.39 * sheen) + veil * 0.7, 0.0, 1.0));
	float highlight = beacon + fleck + 0.66 * thread + 0.42 * pulse + (0.065 + 0.37 * glint) * front;
	ink = mix(ink, vec3(1.0), (1.0 - light_mode) * min(highlight, 0.86));
	float vertical_mask = smoothstep(0.02, 0.18, UV.y) * (1.0 - smoothstep(0.85, 1.0, UV.y));
	float dissolve = smoothstep(0.0, 0.46, completion_fade - 0.54 * (1.0 - front));
	alpha *= readability(SCREEN_UV);
	COLOR = vec4(ink, min(alpha * (1.0 - 0.04 * light_mode), 0.9) * vertical_mask * dissolve * COLOR.a);
}
