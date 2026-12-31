shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/visuals/VisualBlend.gdshaderinc"

uniform sampler2D charge : repeat_disable, filter_linear;
uniform bool sense = false;
uniform bool night;
uniform vec2 extent;
uniform vec4 driven;
uniform int cell_count;
uniform vec4 cells[24];
uniform float ages[24];
uniform vec4 fault : source_color;
uniform vec4 wave;  // sweep, opening (-1) / closing (1), failed, presence
uniform vec3 drive; // fast updates, full grayscale writes, accumulated charge
uniform vec4 tool;  // busy, phase, success, stuck

const vec3 LUMA = vec3(0.299, 0.587, 0.114);
const vec3 WHITE = vec3(0.927, 0.919, 0.872);
const vec3 BLACK = vec3(0.111, 0.114, 0.109);

float grain(vec2 p) {
	vec3 p3 = fract(p.xyx * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// Convert the UI to sixteen stable reflectance levels. Keep the original
// subpixel coverage near strokes. Grays on broad fills use a fixed dot screen.
float density(vec3 source, float protection, vec2 pixel) {
	float luminance = dot(source, LUMA);
	float coverage = night ? (luminance - 0.078) / 0.85 : (0.98 - luminance) / 0.86;
	float screen = fract(52.982 * fract(dot(pixel, vec2(0.06711056, 0.00583715))));
	float level = floor(coverage * 15.0 + screen) / 15.0;
	return clamp(mix(level, coverage, 0.48 + 0.49 * protection), -0.052, 1.0);
}

// Green and blue record independent clear and print pulses. React to
// live changes immediately when the stored mask is at native resolution.
vec3 partial(vec3 base, vec3 stock, vec3 pigment, vec2 uv, float seed, vec4 reading, vec2 screen_uv) {
	vec4 state = texture(charge, uv);
	float value = dot(base, LUMA);
	float depth = night ? value : 1.0 - value;
	float current = step(0.5, depth);
	bool exact = all(equal(textureSize(charge, 0), ivec2(extent)));
	float removed = state.g;
	float added = state.b;
	if (exact) {
		removed = max(removed, state.r * (1.0 - step(0.45, depth)));
		added = max(added, (1.0 - state.r) * step(0.55, depth));
	}

	// Preserve the center of each stroke. Let new text rise through the
	// halftones, then briefly sharpen it before the original coverage returns.
	float first = smoothstep(0.70, 1.0, added);
	float fast = smoothstep(0.0, 0.65, drive.x) * (1.0 - drive.y);
	float typing = smoothstep(0.0, 0.7, max(drive.x, drive.y));
	float deposit = first * (0.38 + 0.31 * seed + 0.24 * typing) * smoothstep(0.51, 0.64, depth);
	float impulse = 0.64 * (1.0 - first) * added + 0.26 * state.a * fast;
	base = mix(base, vec3(0.5), deposit);
	base = mix(base, mix(stock, pigment, current), impulse * (0.84 + 0.14 * fast));

	// Reduce ghost contrast in the gaps between strokes of a live line.
	float clean = 1.0 - smoothstep(0.19, 0.42, depth);
	vec3 neighborhood = textureLod(ui, screen_uv, 3.2).rgb;
	float edge = smoothstep(0.019, 0.099, abs(dot(reading.rgb - neighborhood, LUMA)));
	float retained = removed * (0.086 + 0.05 * drive.z) * (1.0 - 0.81 * tool.z);
	retained *= 1.0 - 0.84 * edge;
	float tick = tool.x * step(0.5, tool.y);
	float dose = (0.19 + 0.19 * drive.y + 0.056 * tick) * state.a;
	float pulse = (0.028 * state.a + 0.18 * step(1.0 - dose, seed)) * edge;
	base = mix(base, pigment, clean * max(retained, pulse));
	float speck = step(0.928, seed) * clean * (1.0 - edge) * max(state.a, removed);
	return mix(base, fault.rgb, speck * tool.w * 0.44);
}

// The display keeps the UI's own antialiased strokes in every phase.
// The local charge runs through short banks of rows, like the page drive.
vec3 imprint(vec3 base, vec3 stock, vec3 pigment, float ink, vec2 pos, vec2 screen_uv, float seed) {
	for (int i = 0; i < cell_count; i++) {
		vec4 box = cells[i];
		if (any(lessThan(pos, box.xy)) || any(greaterThanEqual(pos, box.zw))) {
			continue;
		}
		vec2 q = (pos - box.xy) / (box.zw - box.xy);
		float bank = floor(q.y * 9.0) * 0.00130;
		float t = ages[i] - bank - (seed - 0.5) * 0.005;
		float coverage = smoothstep(0.095, 0.785, ink);
		float size = clamp((box.w - box.y) / 32.0, 0.64, 1.7);
		vec2 inset = min(vec2(2.75 * size), (box.zw - box.xy) * 0.48);
		vec2 offset = clamp(pos, box.xy + inset, box.zw - inset) - pos;
		vec2 field_uv = screen_uv + offset / vec2(textureSize(ui, 0));
		vec3 haze = textureLod(ui, field_uv, 1.78 + log2(size)).rgb;
		float value = dot(haze, LUMA);
		float near_ink = max(0.0, night ? value - 0.113 : 0.965 - value);

		// Reverse only the capsules surrounding each stroke. Break the
		// contour into dots, keeping the paper color in the open spaces.
		float field = smoothstep(0.036, 0.124, near_ink + (seed - 0.5) * 0.055);
		field *= smoothstep(0.046, 0.169, min(q.y, 1.0 - q.y));
		field *= 0.42 + 0.58 * smoothstep(0.0, 0.095, min(q.x, 1.0 - q.x));
		float strength = (night ? 0.755 : 0.82) + (seed - 0.5) * 0.11;
		vec3 paper_color = mix(base, stock, smoothstep(0.05, 0.32, ink));
		vec3 reverse = mix(paper_color, pigment, field * strength * (1.0 - coverage));
		vec3 latent = mix(paper_color, base, 0.055);
		vec3 image = mix(latent, reverse, smoothstep(-0.016, 0.008, t));

		// A short binary drive fattens the edges, then the continuous
		// coverage returns as the excess pigment falls away.
		float edge = smoothstep(0.127, 0.46, ink + 0.41 * near_ink + (seed - 0.5) * 0.10);
		vec3 punch = mix(paper_color, pigment, edge);
		// Release the background before the foreground crosses it.
		image = mix(image, paper_color, smoothstep(0.029, 0.038, t));
		vec3 transfer = mix(base, punch, smoothstep(0.045, 0.063, t));
		image = mix(image, transfer, smoothstep(0.034, 0.053, t));
		return mix(image, base, smoothstep(0.095, 0.222, t));
	}
	return base;
}

// Rows switch in banks. First pull the pigment away from the glass, drive
// the negative, then print a high-contrast pass and let the grays settle.
vec3 refresh(vec3 base, vec3 source, float ink, vec3 stock, vec3 pigment, float y, float seed) {
	float bank = floor(y * extent.y / 4.0);
	float row = bank * 4.0 / extent.y;
	float lag = (grain(vec2(bank, 1.0)) - 0.5) * 0.0014 + (seed - 0.5) * 0.005;
	float t = wave.x - 0.085 * row - lag;
	float pale = smoothstep(0.0, 0.18, t);
	if (wave.y < -0.5) {
		base = mix(source, base, pale);
	}

	// White and black pigment reach the surface at slightly different
	// times. A soft shoulder on the pulse keeps rows from looking cut out.
	float timing = t - 0.009 * ink;
	float reverse = smoothstep(0.173, 0.202, timing) * (1.0 - smoothstep(0.299, 0.337, timing));
	float erase = pale * (1.0 - smoothstep(0.34, 0.48, t));
	float overdrive = smoothstep(0.4, 0.48, t) * (1.0 - smoothstep(0.52, 0.77, t));
	float bit = step(0.35 + 0.3 * seed, ink);
	base = mix(base, stock, erase * 0.28);
	base = mix(base, mix(stock, pigment, bit), overdrive * 0.33);
	float inverse = 1.0 - smoothstep(-0.02, 0.98, ink);
	vec3 negative = mix(stock, pigment, inverse * (night ? 0.577 : 0.827));
	negative = mix(negative, fault.rgb, wave.z * 0.21 * inverse);
	base = mix(base, negative, reverse);
	return mix(base, source, max(0.0, wave.y) * smoothstep(0.47, 0.84, t));
}

void fragment() {
	vec4 reading = protected_ui(SCREEN_UV);
	vec2 pixel = floor(FRAGCOORD.xy);
	float seed = grain(pixel);
	float tooth = grain(floor(pixel * 0.46));
	float fiber = grain(floor(pixel * vec2(0.11, 0.47)));
	float texture_value = (seed - 0.5) * 0.032 + (tooth - 0.5) * 0.016 + (fiber - 0.5) * 0.009;
	vec3 stock = night ? BLACK + vec3(0.026, 0.026, 0.024) : WHITE;
	vec3 pigment = night ? WHITE : BLACK;
	float ink = density(reading.rgb, reading.a, pixel);
	vec3 base = mix(stock, pigment, ink);
	// Let status and syntax colors show through the gray filter.
	vec3 chroma = reading.rgb - dot(reading.rgb, LUMA);
	base += chroma * (0.11 + 0.14 * reading.a);
	base += texture_value * (1.0 - 0.63 * reading.a);
	vec2 pos = UV * extent;
	if (cell_count > 0 && all(greaterThanEqual(pos, driven.xy)) && all(lessThan(pos, driven.zw))) {
		base = imprint(base, stock, pigment, ink, pos, SCREEN_UV, seed);
	} else if (wave.x < 1.0) {
		base = refresh(base, reading.rgb, ink, stock, pigment, UV.y, seed);
	} else if (sense) {
		base = partial(base, stock, pigment, UV, seed, reading, SCREEN_UV);
	}
	COLOR = vec4(base, COLOR.a * wave.w);
}
