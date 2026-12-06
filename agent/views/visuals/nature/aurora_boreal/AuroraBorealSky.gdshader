shader_type canvas_item;
render_mode unshaded, blend_mix;

// A Godot canvas-shader port of amycardoso's MIT-licensed p5 sketch "Aurora Boreal":
// https://github.com/amycardoso/creative-coding/tree/main/sketches/landscape/aurora-boreal
//
// The source is a 30fps animation on a 1080x1920 portrait canvas. The sky, stars, horizon glow and
// ridge remain source-inspired, but the aurora itself is rebuilt as four continuous ribbons. Each
// ribbon has a slowly wandering top edge, soft vertical falloff, irregular light filaments and a
// restrained colour bloom. Keeping the ribbon model continuous avoids the repeated rectangular
// bands and dense vertical wall produced by the previous inverse-fold implementation.
//
// The source's noise() is approximated with value-noise fBm. The shader uses low-frequency noise
// for the hanging edge and a separate warped sine/noise field for the fine filaments.
//
// The mountain ridges and their pines are CPU drawn above this canvas by AuroraBoreal.gd.

uniform vec2 render_size = vec2(1280.0, 720.0);
// Screen pixels per source pixel, so distances can be measured in the source's own units.
uniform float unit_scale = 0.5;
// The source's frameCount clock, in seconds: the sketch runs at 30fps.
uniform float aurora_time = 0.0;
// Per-run seed of the star field, standing in for the source's random() stars.
uniform float star_seed = 0.0;
uniform float overlay_opacity : hint_range(0.0, 1.0) = 1.0;
uniform float response_energy : hint_range(0.0, 1.0) = 0.0;
uniform float reasoning_energy : hint_range(0.0, 1.0) = 0.0;
uniform float tool_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float success_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float failure_pulse : hint_range(0.0, 1.0) = 0.0;

const float SOURCE_WIDTH = 1080.0;
const float SOURCE_HEIGHT = 1920.0;
const float HORIZON_Y = 1500.0;
const float BLOOM_STRENGTH = 0.10;
// Stars keep at least this radius on screen, so they survive the shrink onto a landscape window.
const float MIN_STAR_RADIUS = 0.6;
const float STAR_CELL = 30.0;
const float STAR_PRESENCE = 0.20;
const float STAR_MAX_HEIGHT = HORIZON_Y * 0.85;

// Ribbon centres, heights, edge motion, and filament spacing are kept in source pixels.
const int LAYER_COUNT = 4;
const float LAYER_Y_CENTER[4] = {360.0, 520.0, 440.0, 650.0};
const float LAYER_HEIGHT[4] = {520.0, 440.0, 620.0, 360.0};
const float LAYER_EDGE_AMPLITUDE[4] = {90.0, 72.0, 112.0, 58.0};
const float LAYER_ALPHA[4] = {0.24, 0.20, 0.17, 0.14};
const float LAYER_SPEED[4] = {0.055, 0.045, 0.035, 0.070};
const float LAYER_EDGE_SCALE[4] = {0.0028, 0.0035, 0.0022, 0.0045};
const float LAYER_FILAMENT_SCALE[4] = {0.026, 0.032, 0.022, 0.040};

float hash21(vec2 point) {
	return fract(sin(dot(point, vec2(127.1, 311.7))) * 43758.5453123);
}

// The source's value noise: hash the corners, smooth them, then bilerp.
float value_noise(vec2 point) {
	vec2 cell = floor(point);
	vec2 local = fract(point);
	local = local * local * (3.0 - 2.0 * local);
	return mix(
		mix(hash21(cell), hash21(cell + vec2(1.0, 0.0)), local.x),
		mix(hash21(cell + vec2(0.0, 1.0)), hash21(cell + vec2(1.0, 1.0)), local.x),
		local.y);
}

// p5's noise(): a fractal sum of octaves, normalised back into 0..1.
float fbm_noise(vec2 point, int octaves) {
	float value = 0.0;
	float amplitude = 0.5;
	float total = 0.0;
	vec2 octave_point = point;
	for (int octave = 0; octave < octaves; octave++) {
		value += amplitude * value_noise(octave_point);
		total += amplitude;
		octave_point *= 2.0;
		amplitude *= 0.5;
	}
	return value / max(total, 0.0001);
}

// The sketch runs in HSB(360, 100, 100); this is the same conversion, in the same units.
vec3 hsv_color(float hue, float saturation, float brightness) {
	vec3 shape = clamp(abs(mod(hue / 60.0 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0);
	return brightness * mix(vec3(1.0), shape, saturation);
}

// The source wobbles every hue by sin(frameCount * 0.001) * 15 degrees; reasoning widens it.
float hue_cycle() {
	return sin(aurora_time * 0.03) * (15.0 + reasoning_energy * 12.0);
}

// renderSkyGradient(): hue 230..220, saturation 80..60, brightness 8..18 over the full height.
vec3 sky_gradient(float source_y) {
	float t = clamp(source_y / SOURCE_HEIGHT, 0.0, 1.0);
	return hsv_color(mix(230.0, 220.0, t), mix(0.80, 0.60, t), mix(0.08, 0.18, t));
}

// drawStars(): one star per noise-picked cell, twinkling between 0.2 and 0.9 alpha.
vec3 composite_stars(vec3 color, vec2 source_pos) {
	if (source_pos.y > STAR_MAX_HEIGHT) {
		return color;
	}
	vec2 cell = floor(source_pos / STAR_CELL);
	vec2 seeded = cell + vec2(star_seed, star_seed * 0.37);
	if (hash21(seeded) > STAR_PRESENCE) {
		return color;
	}
	vec2 position = (cell + 0.1 + vec2(hash21(seeded + 13.7), hash21(seeded + 41.3)) * 0.8) * STAR_CELL;
	float diameter = mix(1.0, 2.5, hash21(seeded + 7.1));
	float brightness = mix(60.0, 100.0, hash21(seeded + 23.4));
	float twinkle_speed = mix(0.60, 1.80, hash21(seeded + 31.9));
	float phase = hash21(seeded + 57.2) * TAU;
	float radius = max(diameter * 0.5, MIN_STAR_RADIUS / max(unit_scale, 0.001));
	float twinkle = 0.5 + 0.5 * sin(aurora_time * twinkle_speed + phase);
	float cover = smoothstep(radius + 0.7, max(radius - 0.7, 0.01), length(source_pos - position));
	vec3 star_color = hsv_color(50.0, 0.10, brightness / 100.0);
	return mix(color, star_color, mix(0.2, 0.9, twinkle) * cover);
}

// drawAtmosphericGlow(): sixty green bands thinning out 160px above the horizon.
vec3 composite_glow(vec3 color, vec2 source_pos) {
	float t = (source_pos.y - (HORIZON_Y - 160.0)) / 150.0;
	if (t < 0.0 || t > 1.0) {
		return color;
	}
	vec3 glow_color = hsv_color(140.0 + hue_cycle(), 0.70, 0.50);
	return mix(color, glow_color, (1.0 - t) * 0.06);
}

// Hue moves from violet at the upper edge to cyan and green toward the trailing edge.
vec3 aurora_color(float segment, int layer) {
	float shift = hue_cycle() + float(layer) * 7.0;
	float upper = smoothstep(0.0, 0.34, segment);
	float lower = smoothstep(0.34, 1.0, segment);
	vec3 violet = hsv_color(mod(278.0 + shift, 360.0), 0.58, 0.62);
	vec3 cyan = hsv_color(mod(178.0 + shift, 360.0), 0.66, 0.68);
	vec3 green = hsv_color(mod(132.0 + shift, 360.0), 0.78, 0.78);
	return mix(mix(violet, cyan, upper), green, lower);
}

// A continuous ribbon: a soft entrance at the top, a broad body, and a long transparent tail.
float ribbon_profile(float segment) {
	float inside = smoothstep(0.0, 0.12, segment);
	float tail = 1.0 - smoothstep(0.52, 1.0, segment);
	float top_lip = exp(-pow((segment - 0.10) / 0.075, 2.0));
	return inside * tail * (0.58 + top_lip * 0.42);
}

float signed_fbm(vec2 point, int octaves) {
	return fbm_noise(point, octaves) * 2.0 - 1.0;
}

// Irregular vertical filaments. The slow noise bends their phase so they do not read as a grid.
float filament_field(float source_x, float source_y, float time, float scale, int layer) {
	float warp = signed_fbm(vec2(source_x * 0.006 + float(layer) * 9.0, time * 0.12 + float(layer) * 13.0), 3);
	float fine = fbm_noise(vec2(source_x * 0.018 + float(layer) * 4.0, source_y * 0.0025), 3);
	float phase = source_x * scale + warp * 4.6 + fine * 1.8 + time * (0.18 + float(layer) * 0.025);
	float ridge = abs(sin(phase));
	float filaments = smoothstep(0.70, 0.985, ridge);
	float variation = mix(0.70, 1.0, fbm_noise(vec2(source_x * 0.010 + 19.0, time * 0.08 + float(layer) * 5.0), 2));
	return mix(0.22, 0.92, filaments) * variation;
}

// Four overlapping ribbons form one coherent aurora. The result is smooth in y and only the
// filament field supplies sharp structure, so the curtain never becomes a stack of hard blocks.
vec4 aurora_curtains(vec2 source_pos, out vec3 bloom) {
	vec4 result = vec4(0.0);
	bloom = vec3(0.0);
	float lift = clamp(1.0 + response_energy * 0.25 + reasoning_energy * 0.18 + success_pulse * 0.12 + tool_pulse * 0.10 - failure_pulse * 0.18, 0.72, 1.35);
	float time = aurora_time;
	for (int layer = LAYER_COUNT - 1; layer >= 0; layer--) {
		float height = LAYER_HEIGHT[layer];
		float drift = time * LAYER_SPEED[layer];
		float edge_noise = signed_fbm(vec2(source_pos.x * LAYER_EDGE_SCALE[layer], drift + float(layer) * 17.0), 3);
		float long_wave = sin(source_pos.x * 0.009 + drift * 0.8 + float(layer) * 1.9) * 0.35;
		float center = LAYER_Y_CENTER[layer] + (edge_noise + long_wave) * LAYER_EDGE_AMPLITUDE[layer];
		float top = center - height * 0.5;
		float segment = (source_pos.y - top) / height;
		if (segment <= 0.0 || segment >= 1.0) {
			continue;
		}

		float profile = ribbon_profile(segment);
		float filaments = filament_field(source_pos.x, source_pos.y, time, LAYER_FILAMENT_SCALE[layer], layer);
		float alpha = profile * filaments * LAYER_ALPHA[layer] * lift;
		vec3 colour = aurora_color(segment, layer);
		result.rgb = colour * alpha + result.rgb * (1.0 - alpha);
		result.a = alpha + result.a * (1.0 - alpha);

		float glow = profile * (0.35 + filaments * 0.65) * LAYER_ALPHA[layer] * 0.34;
		bloom += colour * glow;
	}
	return result;
}

void fragment() {
	vec2 uv = UV;
	vec2 frame_source = render_size / max(unit_scale, 0.0001);
	// Keep one source composition on wide overlays. A previous version expanded the noise field to
	// the full viewport width, which exposed several extra repetitions and created a striped wall.
	float visible_source_width = min(frame_source.x, SOURCE_WIDTH);
	vec2 source_pos = vec2(
		(uv.x - 0.5) * visible_source_width + SOURCE_WIDTH * 0.5,
		uv.y * SOURCE_HEIGHT
	);

	vec3 color = sky_gradient(source_pos.y);
	color = composite_stars(color, source_pos);
	color = composite_glow(color, source_pos);

	vec3 bloom = vec3(0.0);
	vec4 aurora = aurora_curtains(source_pos, bloom);
	color = color * (1.0 - aurora.a) + aurora.rgb;
	color += bloom * BLOOM_STRENGTH;

	COLOR = vec4(color, overlay_opacity);
}
