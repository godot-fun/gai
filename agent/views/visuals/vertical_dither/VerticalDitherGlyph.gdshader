shader_type canvas_item;
render_mode unshaded;

// Pass 2 of the vertical-bar dither: pixelate the lit slab onto a fixed cell grid and let each
// cell's luminance pick one of the nine vertical bars from the glyph strip.
//
// The source paints this over its own #101014 page; here the bars are the only ink, so everything
// the grid does not cover stays transparent and the cyber field behind it shows through.

uniform sampler2D ray_tex : filter_linear, repeat_disable;
uniform sampler2D glyph_tex : filter_linear, repeat_disable;
uniform vec2 glyph_size = vec2(360.0, 40.0);
uniform vec2 resolution = vec2(1.0, 1.0);
uniform float ink_opacity = 0.3;
uniform float assembly = 0.0;
uniform bool dissolving = false;
uniform float sweep = 1.0;
uniform float glyph_time = 0.0;
uniform vec3 activity = vec3(0.0); // reasoning, answer, tools
uniform vec2 results = vec2(0.0); // success and failure can arrive in the same frame
uniform vec3 success_ink;
uniform vec3 error_ink;
uniform bool stopped = false;
// Three ambient waves and up to three event bursts, in the square's local pixels.
uniform vec4 ripples[6]; // centre.xy, radius, strength
uniform float bands[6];
uniform int ripple_count = 0;
uniform vec3 ink = vec3(0.8941176470588236, 0.8941176470588236, 0.9058823529411765);

// Grid origin and density exactly as captured from their scene JSON.
const vec2 GRID_ORIGIN = vec2(0.5225128644939966, 0.5120068610634648);
const float GRID_DENSITY = 0.6780;

// Ordered thresholds stay on the bar lattice as the slab turns. mod also wraps
// the negative cell coordinates left of and above GRID_ORIGIN.
const float BAYER_4X4[16] = {
	 0.0,  8.0,  2.0, 10.0,
	12.0,  4.0, 14.0,  6.0,
	 3.0, 11.0,  1.0,  9.0,
	15.0,  7.0, 13.0,  5.0
};

float ordered_bar(float level, vec2 cell) {
	ivec2 tile = ivec2(mod(cell, 4.0));
	float threshold = (BAYER_4X4[tile.y * 4 + tile.x] + 0.5) / 16.0;
	return floor(level) + step(threshold, fract(level));
}

float crest_at(vec2 point) {
	float crest = 0.0;
	for (int i = 0; i < ripple_count; i++) {
		float gap = abs(distance(point, ripples[i].xy) - ripples[i].z);
		crest = max(crest, ripples[i].w * (1.0 - smoothstep(0.0, 1.6 * bands[i], gap)));
	}
	return min(crest, 1.0);
}

// Stable ordering on the fixed grid, independent of the rotating silhouette.
float cell_phase(vec2 cell) {
	vec3 p = fract(cell.xyx * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

// Nearby bars breathe together at first, then drift apart over 5–8 second cycles.
// Stagger the one-second flash windows so cells never reroll on a shared frame.
float local_light(vec2 cell, float phase) {
	float seed = cell_phase(cell + vec2(17.0, 43.0));
	float angle = TAU * (glyph_time / mix(5.0, 8.0, seed) + 0.22 * phase);
	float breath = sin(angle + dot(cell, vec2(0.37, -0.24)));
	float clock_s = glyph_time + phase;
	float slot = floor(clock_s);
	float roll = cell_phase(cell + mod(slot, 4096.0) * vec2(1.7, -2.3) + vec2(31.0, 11.0));
	// 5% chance per second x 0.30 s mean duration ≈ 1.5% of cells active.
	float duration = mix(0.225, 0.375, seed);
	float pulse = 1.0 - smoothstep(0.0, 0.5 * duration, abs(fract(clock_s) - 0.5));
	float flash = (1.0 - step(0.05, roll)) * pulse;
	return 0.045 * breath + 0.14 * flash;
}

void fragment() {
	// The incoming color already carries the CanvasItem modulate chain, which is how the effect
	// fades in and out; keep its alpha instead of painting over it.
	float fade = COLOR.a;

	float aspect = resolution.x / max(resolution.y, 0.0001);
	float aspect_correction = mix(aspect, 1.0 / aspect, 0.5);

	float grid_size = mix(0.05, 0.005, GRID_DENSITY);
	float base_grid = 1.0 / grid_size;
	vec2 cell_size = vec2(1.0 / (base_grid * aspect), 1.0 / base_grid) * aspect_correction;
	vec2 offset_uv = UV - GRID_ORIGIN;
	vec2 cell = floor(offset_uv / cell_size);
	vec2 pixelated_uv = (cell + 0.5) * cell_size + GRID_ORIGIN;

	float luminance = texture(ray_tex, pixelated_uv).r;
	if (luminance < 0.06) {
		discard;
	}
	float phase = cell_phase(cell);
	float reveal = smoothstep(0.0, 0.42, assembly - 0.58 * phase);
	if (dissolving) {
		// Give the final sweep the first part of the existing 0.6 s fade.
		float remaining = stopped ? fade : min(1.0, fade / 0.63);
		reveal *= smoothstep(0.0, 0.45, remaining - 0.55 * (1.0 - phase));
	}
	float diagonal = pixelated_uv.x + (pixelated_uv.y - 0.5) * 0.34;
	float beam = 1.0 - smoothstep(0.0, 0.065, abs(diagonal - mix(-0.18, 1.18, sweep)));
	float crest = stopped ? 0.0 : crest_at(pixelated_uv * resolution);
	float accent = min(1.0, beam + 0.75 * crest);

	float glyph_height = max(glyph_size.y, 1.0);
	float sprite_count = max(1.0, glyph_size.x / glyph_height);
	float scale_factor = grid_size / glyph_height;
	// Quantize after lighting. Index zero is empty, index eight is the brightest bar.
	float level = luminance * (sprite_count - 1.0) + 1.5 * accent;
	float sprite_index = ordered_bar(min(level, sprite_count - 1.0) * reveal, cell);
	float inv_count = 1.0 / sprite_count;

	vec2 sprite_size = vec2(glyph_height / aspect, glyph_height) * scale_factor * aspect_correction;
	vec2 local = mod(UV - GRID_ORIGIN, sprite_size) / sprite_size;
	float inset = 0.5 / glyph_height;
	local = clamp(local, vec2(inset), vec2(1.0 - inset));

	vec2 sprite_uv = vec2(sprite_index * inv_count, 0.0) + vec2(local.x * inv_count, local.y);
	float bar = texture(glyph_tex, sprite_uv).r;
	float light = 0.88 + 0.30 * luminance + 0.17 * accent;
	// Modulate only existing ink. Leave the atlas index, silhouette and peak accents alone.
	float quiet = smoothstep(0.7, 1.0, assembly) * (1.0 - accent) * fade;
	light *= 1.0 + quiet * local_light(cell, phase);
	// Small clusters pulse in place during reasoning. Output travels across columns,
	// while a vertical chase keeps long-running tools visible after their first sweep.
	if (any(greaterThan(activity, vec3(0.0)))) {
		float cluster = cell_phase(floor(cell / 2.0));
		float thinking = smoothstep(0.45, 1.0, sin(TAU * (cluster + glyph_time * 0.53)));
		float writing = smoothstep(0.10, 1.0, cos(TAU * (pixelated_uv.x * 2.0 - glyph_time * 1.1)));
		float working = smoothstep(0.40, 1.0, cos(TAU * (pixelated_uv.y * 3.0 - glyph_time * 0.85)));
		vec3 gains = vec3(0.32 * thinking, 0.24 * writing, 0.30 * working);
		light *= 1.0 + quiet * min(0.36, dot(gains, activity));
	}
	// Separate cell sets keep concurrent green/red feedback legible.
	float ok = results.x * (1.0 - smoothstep(0.14, 0.24, phase));
	float failed = results.y * smoothstep(0.76, 0.86, phase);
	if (dissolving) {
		ok = max(ok, results.x * beam);
		failed = max(failed, results.y * beam);
	}
	float signal_gain = max(ok, failed);
	light *= 1.0 + 0.32 * signal_gain;
	float alpha = smoothstep(0.0, 1.0, bar) * ink_opacity * light * fade;

	COLOR = vec4(ink, alpha);
	COLOR.rgb = mix(ink, failed > ok ? error_ink : success_ink, 0.85 * signal_gain);
}
