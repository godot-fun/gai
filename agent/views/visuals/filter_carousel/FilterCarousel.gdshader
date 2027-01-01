shader_type canvas_item;

// Both layers share one source and one continuous material clock.
// Structure uses logical pixels, film grain uses physical pixels.
#include "res://agent/views/visuals/VisualBlend.gdshaderinc"

uniform bool incoming = false;
uniform float reveal = 0.0;
uniform float fault = 0.0;
uniform float activity = 0.0;
uniform float signal_time = 0.0;
uniform float pattern_scale = 1.0;
uniform vec4 ink_color : source_color = vec4(1.0);
uniform float surface_mix = 0.4;
uniform int mode = 1;
uniform int peer_mode = 1;
uniform float strength : hint_range(0.0, 1.0) = 1.0;
uniform float grain_strength = 0.0;
uniform float vignette_strength = 0.0;

// Register every exposure of the UI with the sharp print, including the
// smaller mip levels used for glow, paper relief and reflected light.
varying vec2 plate_offset;

float luminance(vec3 color) {
	return dot(color, vec3(0.299, 0.587, 0.114));
}

// Integer screen-space hash for stable surface detail.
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

bool light_stock() {
	return luminance(paper.rgb) > 0.5;
}

vec3 stock(vec3 negative, vec3 positive) {
	return light_stock() ? positive : negative;
}

// Normalize structure against the active paper instead of crushing the first
// few levels of dark UI surfaces or clipping the last few levels of light ones.
float exposure(vec3 c) {
	float distance_to_paper = visual_peak(abs(c - paper.rgb));
	return 1.0 - exp(-distance_to_paper * 3.8);
}

float plate_at(vec2 uv, float lod) {
	return exposure(textureLod(ui, uv + plate_offset, lod + log2(pattern_scale)).rgb);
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

vec2 plate_gradient(vec2 uv, vec2 delta, float lod) {
	return vec2(
		plate_at(uv + vec2(delta.x, 0.0), lod) - plate_at(uv - vec2(delta.x, 0.0), lod),
		plate_at(uv + vec2(0.0, delta.y), lod) - plate_at(uv - vec2(0.0, delta.y), lod)
	);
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

// Four symmetric pairs cover eight different rows and columns. Keep
// the footprint stable so fine threads and moving ledges do not sparkle.
vec2 surface_sample(int pair_id) {
	const vec2 offsets[4] = vec2[4](vec2(1.0, 3.0), vec2(5.0, -1.0), vec2(7.0, 5.0), vec2(3.0, -7.0));
	return offsets[pair_id] / 16.0;
}

#include "res://agent/views/visuals/filter_carousel/Catalog.gdshaderinc"
#include "res://agent/views/visuals/filter_carousel/Prints.gdshaderinc"
#include "res://agent/views/visuals/filter_carousel/Surfaces.gdshaderinc"
#include "res://agent/views/visuals/filter_carousel/Growth.gdshaderinc"
#include "res://agent/views/visuals/filter_carousel/Craft.gdshaderinc"
#include "res://agent/views/visuals/filter_carousel/Optics.gdshaderinc"
#include "res://agent/views/visuals/filter_carousel/Projection.gdshaderinc"

// Resolve the live image at full resolution. The wide samples that drive
// the material cannot carry glyphs, coloured syntax or single-pixel rules.
vec3 screen_print(vec2 at, vec2 size, vec3 image, vec3 material) {
	vec3 local = textureLod(ui, at, 1.6 + log2(pattern_scale)).rgb;
	vec3 field = textureLod(ui, at, 3.1 + log2(pattern_scale)).rgb;
	vec3 dye = ink_color.rgb;
	float polarity = light_stock() ? -1.0 : 1.0;
	vec3 signal = (image - paper.rgb) * polarity;
	float value = max(luminance(signal), 0.60 * visual_peak(signal));
	float edge = luminance(image - local) * polarity;
	float light = luminance(material);
	float relief = polarity * luminance(local - field);
	vec3 chroma = image - luminance(image);
	float bleed = 0.0;
	vec3 fringe = vec3(0.0);
	if (mode == 8 || mode == 60 || mode == 93 || mode == 105 || mode == 109) {
		// Register the colour plates on either side of the sharp impression.
		vec2 delta = vec2(1.0, mode == 105 ? 0.68 : 0.0) * (0.55 + 0.94 * light) / size;
		vec3 left = textureLod(ui, at - delta, 0.0).rgb;
		vec3 right = textureLod(ui, at + delta, 0.0).rgb;
		fringe = vec3(left.r - image.r, 0.0, right.b - image.b) * 0.31;
	} else if (mode == 31 || mode == 95 || mode == 77 || mode == 65 || mode == 80 || mode == 107) {
		// Raking light catches opposite sides of the actual UI relief.
		vec2 delta = vec2(1.2, 1.6) * (0.78 + 0.35 * light) / size;
		vec3 ridge = textureLod(ui, at + delta, 0.0).rgb - textureLod(ui, at - delta, 0.0).rgb;
		bleed = 0.32 * luminance(ridge) * polarity;
	} else if (mode == 43 || mode == 96 || mode == 106 || mode == 57 || mode == 101 || mode == 110) {
		// Halation comes from the screen's strokes, including newly streamed text.
		float halo = max(0.0, polarity * luminance(field - image));
		bleed = 0.76 * max(0.0, relief) + (0.63 + 0.39 * activity) * halo;
		if (mode == 101 || mode == 57) {
			dye = mix(vec3(1.0, 0.24, 0.041), vec3(1.0, 0.84, 0.22), smoothstep(0.1, 0.87, value + light * 0.7));
		}
	} else if (mode == 1 || mode == 94 || mode == 56) {
		// Develop the blue-sensitive silver plate in monochrome.
		if (mode == 94) {
			value = dot(signal, vec3(0.09, 0.36, 0.55));
			value += 0.24 * smoothstep(0.025, 0.34, value) * (1.0 - value);
		}
		if (mode != 56) chroma = vec3(0.0);
		value = mix(value, floor(value * 6.0 + 0.5) / 6.0, 0.35);
	}

	// Map the whole tonal range, including the lettering, through the
	// material. A narrow contrast boost leaves space for small type.
	// Leave room for fine detail inside a swatch of the opposite polarity.
	float reverse = smoothstep(0.46, 0.76, polarity * luminance(field - paper.rgb));
	float weight = clamp(mix(1.24, 1.03, reverse) * value + 0.42 * edge + 0.16 * relief + bleed, 0.0, 1.0);
	// Small changes near the clear colour describe panels, fields and cards.
	// Give them a distinct tone even when the incoming UI is nearly neutral.
	float panel = smoothstep(0.004, 0.064, visual_peak(abs(image - paper.rgb)));
	float wash = smoothstep(0.012, 0.17, visual_peak(abs(field - paper.rgb)));
	vec3 ground = mix(stock(0.023 * dye, 0.91 + 0.09 * dye), material, surface_mix * (1.0 - 0.56 * wash));
	vec3 border = stock(0.17 * dye, 0.78 + 0.14 * dye);
	ground = mix(ground, border, panel * 0.54);
	// Let the incident light move across the foreground as well as the ground.
	float shine = smoothstep(0.36, 1.0, weight) * (0.28 + 0.67 * light);
	vec3 ink = stock(mix(dye, vec3(1.0), shine), dye * (0.40 - 0.37 * shine));
	vec3 printed = mix(ground, ink, weight);
	return printed + 0.53 * chroma + fringe;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 resolution = vec2(textureSize(ui, 0));
	vec2 screen_size = resolution / pattern_scale;
	vec2 pixel = uv * resolution;
	// Both inks follow one moving image. Only fading the effect itself
	// should bring the screen back to its original coordinates.
	int from_mode = incoming ? peer_mode : mode;
	int to_mode = incoming ? mode : peer_mode;
	float sweep = smoothstep(0.5, 1.0, COLOR.a * strength);
	plate_offset = sweep * screen_offset(from_mode, to_mode, reveal, uv, screen_size);
	// Both sides of a transition use the exact same unfiltered canvas.
	vec3 source = texelFetch(ui, ivec2(pixel), 0).rgb;
	vec3 filtered = source;
	if (mode == 1) {
		filtered = noir(uv, screen_size);
	} else if (mode == 94) {
		filtered = photographic_plate(uv, screen_size);
	} else if (mode == 57) {
		filtered = light_leak(uv, screen_size);
	} else if (mode == 31) {
		filtered = impasto(uv, screen_size);
	} else if (mode == 32) {
		filtered = watercolor(uv, screen_size);
	} else if (mode == 56) {
		filtered = wax_pencil(uv, screen_size);
	} else if (mode == 95) {
		filtered = intaglio(uv, screen_size);
	} else if (mode == 8) {
		filtered = cathode_ray(uv, screen_size);
	} else if (mode == 43) {
		filtered = character_display(uv, screen_size);
	} else if (mode == 96) {
		filtered = trace_monitor(uv, screen_size);
	} else if (mode == 41) {
		filtered = column_sort(uv, screen_size);
	} else if (mode == 76) {
		filtered = origami(uv, screen_size);
	} else if (mode == 77) {
		filtered = isometric(uv, screen_size);
	} else if (mode == 28) {
		filtered = mirror_cut(uv, screen_size);
	} else if (mode == 84) {
		filtered = logarithmic_spiral(uv, screen_size);
	} else if (mode == 65) {
		filtered = topography(uv, screen_size);
	} else if (mode == 97) {
		filtered = refractive_sheet(uv, screen_size);
	} else if (mode == 59) {
		filtered = fluted_glass(uv, screen_size);
	} else if (mode == 60) {
		filtered = fresnel_lens(uv, screen_size);
	} else if (mode == 78) {
		filtered = leaded_glass(uv, screen_size);
	} else if (mode == 80) {
		filtered = stone(uv, screen_size);
	} else if (mode == 99) {
		filtered = brocade(uv, screen_size);
	} else if (mode == 61) {
		filtered = liquid_chrome(uv, screen_size);
	} else if (mode == 93) {
		filtered = diffraction(uv, screen_size);
	} else if (mode == 100) {
		filtered = frost_ferns(uv, screen_size);
	} else if (mode == 101) {
		filtered = basalt_rift(uv, screen_size);
	} else if (mode == 102) {
		filtered = coral_labyrinth(uv, screen_size);
	} else if (mode == 103) {
		filtered = cable_knit(uv, screen_size);
	} else if (mode == 104) {
		filtered = combed_marble(uv, screen_size);
	} else if (mode == 105) {
		filtered = offset_rosette(uv, screen_size);
	} else if (mode == 106) {
		filtered = circuit_traces(uv, screen_size);
	} else if (mode == 107) {
		filtered = porcelain_gyroid(uv, screen_size);
	} else if (mode == 108) {
		filtered = crown_cut(uv, screen_size);
	} else if (mode == 109) {
		filtered = thin_film(uv, screen_size);
	} else if (mode == 110) {
		filtered = aurora_veil(uv, screen_size);
	} else if (mode == 111) {
		filtered = cloisonne_fans(uv, screen_size);
	}

	// Keep the grain bound to the substrate. Its visibility follows the
	// changing exposure so the weave, ink edges and highlights stay clean.
	if (grain_strength > 0.0) {
		float midtone = 1.0 - abs(2.0 * clamp(luminance(filtered), 0.0, 1.0) - 1.0);
		filtered += (random_noise(pixel) - 0.5) * grain_strength * (0.66 + 0.34 * midtone);
	}

	vec2 centered = uv * 2.0 - 1.0;
	float vignette = 1.0 - dot(centered, centered) * vignette_strength;
	filtered *= clamp(mix(vignette, 1.0, light_stock() ? 0.54 : 0.0), 0.25, 1.0);

	vec2 at = uv + plate_offset;
	vec3 image = textureLod(ui, at, 0.0).rgb;
	filtered = screen_print(at, screen_size, image, clamp(filtered, 0.0, 1.0));
	filtered += activity * 0.042 * (1.0 - filtered);
	if (fault > 0.0) {
		float band = random_noise(vec2(floor(pixel.y / 11.0), floor(TIME * 17.0)));
		float pulse = smoothstep(0.69, 0.91, band) * fault;
		vec2 slip = vec2(0.027 * pulse, 0.0);
		vec3 split = vec3(texture(ui, uv + slip).r, source.g, texture(ui, uv - slip).b);
		filtered = mix(filtered, split + vec3(0.72, 0.09, 0.12), pulse * 0.74);
	}
	// During a sweep, fade the ink over the moving image itself. Blending with
	// the stationary canvas would leave a second copy of every moving stroke.
	float amount = strength;
	bool moving = dot(plate_offset, plate_offset) > 0.0;
	if (incoming || moving) {
		amount *= COLOR.a;
		COLOR.a = incoming ? reveal : 1.0;
	}
	COLOR.rgb = mix(moving ? image : source, clamp(filtered, 0.0, 1.0), amount);
}
