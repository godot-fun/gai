shader_type canvas_item;

// Each layer samples the unmodified screen. `mode` selects one algorithm while FilterCarousel.gd
// supplies palette and strength parameters. SCREEN_UV is required: UV would sample the ColorRect
// itself instead of the already-rendered application below it.
//
// Mode map:
//   1-9   monochrome, ink, halftone, sepia, negative, poster, pixel and CRT/terminal
//   10-18 night vision, thermal, RGB/glitch, blueprint, pencil, neon, handheld and dream
//   19-30 solarize, emboss, duotone, hue, comic, optical distortion, mirrors, mosaic and VHS
//   31-42 painting, watercolor, glass, blur, dither, X-ray, surveillance and corruption
//   43-52 ASCII/display simulation, print textures, anaglyph, tunnel, afterglow and hologram
//   53-63 physical media, exposure, prism, crystal, metal, JPEG and pseudo-Datamosh
//   64-75 sci-fi scanners, reconstructed maps, signal processing, recording and low light
//   76-87 polygonal, cubist, procedural material, polar, recursive and pop-art effects
//   88-93 film, relief, phosphor, dispersion, risograph and foil
//   94-99 photographic plates, line engraving, traces, caustics, phase gradients and cloth
//
// Datamosh and infinity-mirror modes are spatial approximations. True temporal feedback requires
// a history texture or ping-pong SubViewports and should not be hidden inside this single pass.
#include "res://agent/views/visuals/VisualBlend.gdshaderinc"

uniform float reveal = 1.0;
uniform float fault = 0.0;
uniform float activity = 0.0;
uniform float signal_time = 0.0;
uniform float pattern_scale = 1.0;
uniform bool protect_text = false;
uniform int mode = 1;
uniform int treatment = 0;
uniform float strength : hint_range(0.0, 1.0) = 0.82;
uniform float contrast : hint_range(0.5, 2.5) = 1.0;
uniform float levels : hint_range(2.0, 16.0) = 6.0;
uniform float effect_scale : hint_range(1.0, 32.0) = 3.0;
uniform float grain_strength : hint_range(0.0, 0.4) = 0.0;
uniform float vignette_strength : hint_range(0.0, 0.8) = 0.08;
uniform vec4 ink_color : source_color = vec4(0.08, 0.08, 0.08, 1.0);
uniform vec4 paper_color : source_color = vec4(0.93, 0.93, 0.91, 1.0);
uniform vec4 tint_color : source_color = vec4(1.0);

float luminance(vec3 color) {
	return dot(color, vec3(0.299, 0.587, 0.114));
}

// Integer screen-space hash. Grain and signal loss use the same event clock.
float random_noise(vec2 position) {
	vec3 h = fract(floor(position).xyx * vec3(0.1031, 0.1030, 0.0973));
	h += dot(h, h.yzx + 33.33);
	return fract((h.x + h.y) * h.z);
}

float value_noise(vec2 position) {
	vec2 cell = floor(position);
	vec2 local = fract(position);
	local = local * local * (3.0 - 2.0 * local);
	float a = random_noise(cell);
	float b = random_noise(cell + vec2(1.0, 0.0));
	float c = random_noise(cell + vec2(0.0, 1.0));
	float d = random_noise(cell + vec2(1.0, 1.0));
	return mix(mix(a, b, local.x), mix(c, d, local.x), local.y);
}

float fractal_noise(vec2 position) {
	// Four octaves are a deliberate ceiling: this shader runs over the entire application viewport.
	float result = 0.0;
	result += value_noise(position) * 0.5;
	result += value_noise(position * 2.03 + 7.1) * 0.25;
	result += value_noise(position * 4.07 + 13.7) * 0.125;
	result += value_noise(position * 8.11 + 29.3) * 0.0625;
	return result / 0.9375;
}

#include "res://agent/views/visuals/filter_carousel/Catalog.gdshaderinc"

#include "res://agent/views/visuals/filter_carousel/Prints.gdshaderinc"
#include "res://agent/views/visuals/filter_carousel/Surfaces.gdshaderinc"

// An averaged sample alone misses thin or widely spaced lettering. Cover the
// four corners of a stroke-sized area and retain the strongest local contrast.
float stroke_neighborhood(vec2 uv, vec2 offset, float lod, vec3 source) {
	vec2 diagonal = vec2(offset.x, -offset.y);
	vec3 a = abs(textureLod(ui, uv + offset, lod).rgb - source);
	vec3 b = abs(textureLod(ui, uv - offset, lod).rgb - source);
	vec3 c = abs(textureLod(ui, uv + diagonal, lod).rgb - source);
	vec3 d = abs(textureLod(ui, uv - diagonal, lod).rgb - source);
	return visual_peak(max(max(a, b), max(c, d)));
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 resolution = vec2(textureSize(ui, 0));
	vec2 screen_size = resolution / pattern_scale;
	vec2 pixel = uv * resolution;
	vec4 backdrop = protect_text ? protected_ui(uv) : vec4(texture(ui, uv).rgb, 0.0);
	vec3 source = backdrop.rgb;
	vec3 filtered;
	if (mode == 94) {
		filtered = photographic_plate(uv, screen_size);
	} else if (mode == 95) {
		filtered = security_engraving(uv, screen_size);
	} else if (mode == 96) {
		filtered = trace_monitor(uv, screen_size);
	} else if (mode == 97) {
		filtered = refractive_sheet(uv, screen_size);
	} else if (mode == 98) {
		filtered = phase_plate(uv, screen_size);
	} else if (mode == 99) {
		filtered = woven_cloth(uv, screen_size);
	} else if (mode >= 88) {
		filtered = print_filter(uv, screen_size, source);
	} else {
		filtered = catalog_filter(uv, screen_size, source);
	}

	// Shared finishing stage. Presets can add subtle animated grain and vignette without duplicating
	// those operations in every branch; strength also guarantees a common path back to the source.
	if (grain_strength > 0.0) {
		float frame = signal_time * 8.0;
		vec2 seed = pixel + floor(frame) * vec2(37.0, 71.0);
		float grain = mix(random_noise(seed), random_noise(seed + vec2(37.0, 71.0)), smoothstep(0.0, 1.0, fract(frame)));
		filtered += (grain - 0.5) * grain_strength;
	}
	vec2 centered = uv * 2.0 - 1.0;
	float vignette = 1.0 - dot(centered, centered) * vignette_strength;
	filtered *= clamp(vignette, 0.25, 1.0);

	// Identify strokes by local detail, including white ink on a dark swatch
	// inside a light UI (and vice versa). Solid colour is still filterable.
	float amount = strength;
	if (protect_text) {
		float bias = log2(pattern_scale);
		vec3 local = textureLod(ui, uv, 2.0 + bias).rgb;
		vec3 line = textureLod(ui, uv, 3.4 + bias).rgb;
		float detail = max(visual_peak(abs(source - local)), 0.72 * visual_peak(abs(source - line)));
		float distance_to_paper = visual_peak(abs(source - paper.rgb));
		float panel = smoothstep(0.115, 0.46, distance_to_paper);
		// Avoid turning the spaces between strokes into a white or black outline.
		float opposite_stock = smoothstep(0.32, 0.51, visual_peak(abs(line - paper.rgb)));
		float core = max(opposite_stock, smoothstep(0.076, 0.23, distance_to_paper));
		float ink = smoothstep(0.052, 0.236, detail) * mix(0.4, 1.0, core);
		// Thin out dense patterns behind whole lines of copy. Uniform coloured
		// panels have no local contrast and keep their surface texture.
		vec3 region = textureLod(ui, uv, 4.6 + bias).rgb;
		float adjacent = stroke_neighborhood(uv, 2.1 / screen_size, 1.85 + bias, source);
		float surround = smoothstep(0.014, 0.086, max(adjacent, visual_peak(abs(source - region))));
		amount *= (1.0 - ink) * (1.0 - 0.18 * backdrop.a) * (1.0 - 0.39 * panel);
		if (mode < 88) {
			float lightness = luminance(filtered);
			vec3 luminous = filtered / (1.0 + 0.85 * max(0.0, lightness));
			float peak = max(0.0, visual_peak(filtered));
			vec3 absorption = 0.76 * peak - 0.48 * (filtered - lightness);
			vec3 dye = 1.0 - absorption / (1.0 + 0.53 * peak);
			float surface = mix(luminance(paper.rgb), luminance(line), panel);
			filtered = mix(luminous, dye, smoothstep(0.29, 0.71, surface));
		}
		filtered += activity * 0.042 * (1.0 - filtered);
		float shift = luminance(filtered - source);
		// A preserved gray glyph can still disappear when a highlight reaches
		// its brightness. Compress large excursions in the spaces around it.
		float shoulder = 0.84 / (1.0 + 4.2 * max(0.0, abs(shift) - 0.13));
		amount *= mix(1.0, shoulder, surround);
		filtered -= panel * 0.65 * sign(shift) * max(0.0, abs(shift) - 0.22);
	}
	if (fault > 0.0) {
		float band = random_noise(vec2(floor(pixel.y / 11.0), floor(TIME * 17.0)));
		float pulse = smoothstep(0.69, 0.91, band) * fault;
		vec2 slip = vec2(0.027 * pulse, 0.0);
		vec3 split = vec3(texture(ui, uv + slip).r, source.g, texture(ui, uv - slip).b);
		filtered = mix(filtered, split + vec3(0.72, 0.09, 0.12), pulse * 0.74);
	}
	// The base layer already carries the inherited fade. Bake the same fade into
	// the incoming RGB so compositing the two never applies parent opacity twice.
	if (reveal < 1.0) {
		amount *= COLOR.a;
		COLOR.a = smoothstep(0.0, 1.0, reveal);
	}
	COLOR.rgb = mix(source, clamp(filtered, 0.0, 1.0), amount);
}
