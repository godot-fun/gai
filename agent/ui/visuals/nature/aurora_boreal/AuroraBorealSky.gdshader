shader_type canvas_item;
render_mode unshaded, blend_mix;

// A Godot canvas-shader port of amycardoso's MIT-licensed p5 sketch "Aurora Boreal":
// https://github.com/amycardoso/creative-coding/tree/main/sketches/landscape/aurora-boreal
//
// The source is a 30fps animation on a 1080x1920 portrait canvas. Everything above the ridge is
// ported here: the vertical sky ramp, the 300 twinkling stars, the green glow pooled 160px above
// the horizon and the four aurora curtains. The curtains keep the source's own numbers - y centre,
// height, fold amplitude, alpha ceiling, drift speed, noise scales - and the same 20 stacked
// segments per column, so the banding reads the way the sketch does. The bloom the source builds by
// shrinking the aurora buffer to a third, blurring it by four pixels and adding 0.18 of it back is
// reproduced from the same curtain alpha, smoothed rather than blurred.
//
// The source's noise() is a four-octave Perlin. The fold keeps all four octaves because its finest
// detail is what crowds the strokes into the curtains' bright ribs; the wave uses three, which is
// all its slowly undulating top edge needs. That keeps four layers affordable per pixel.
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

const float SOURCE_HEIGHT = 1920.0;
const float HORIZON_Y = 1500.0;
// The source stacks twenty segments down every curtain and steps its columns by two pixels.
const float CURTAIN_SEGMENTS = 20.0;
const float AURORA_STEP = 2.0;
// The bloom pass came from a third-size copy blurred by four pixels, which is twelve source pixels.
const float BLOOM_RADIUS = 12.0;
const float BLOOM_STRENGTH = 0.18;
// Value noise has a gentler slope than p5's Perlin, so the fold's two-pixel rise is stretched back
// out to keep the curtains' bright ribs (and the dark gaps between them) at the same contrast.
const float FOLD_GAIN = 2.0;
// Stars keep at least this radius on screen, so they survive the shrink onto a landscape window.
const float MIN_STAR_RADIUS = 0.6;
const float STAR_CELL = 30.0;
const float STAR_PRESENCE = 0.20;
const float STAR_MAX_HEIGHT = HORIZON_Y * 0.85;

// The source's auroraLayers table, in its own order: the loop paints the last one first.
const int LAYER_COUNT = 4;
const float LAYER_Y_CENTER[4] = {480.0, 600.0, 400.0, 720.0};
const float LAYER_HEIGHT[4] = {600.0, 480.0, 670.0, 360.0};
const float LAYER_FOLD_AMPLITUDE[4] = {70.0, 50.0, 95.0, 35.0};
const float LAYER_ALPHA[4] = {0.45, 0.35, 0.25, 0.30};
const float LAYER_SPEED[4] = {0.08, 0.06, 0.04, 0.10};
const float LAYER_NOISE_SCALE[4] = {0.003, 0.004, 0.002, 0.005};
const float LAYER_FOLD_SCALE[4] = {0.012, 0.010, 0.008, 0.015};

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

// auroraColor(): hue and brightness run from violet at the curtain top to green at its foot.
vec3 aurora_color(float segment, int layer) {
	float shift = hue_cycle() + float(layer) * 8.0;
	if (segment > 0.6) {
		float t = (segment - 0.6) / 0.4;
		return hsv_color(mod(130.0 + shift, 360.0), mix(0.75, 0.85, t), mix(0.70, 0.95, t));
	}
	if (segment > 0.25) {
		float t = (segment - 0.25) / 0.35;
		return hsv_color(mod(mix(170.0, 130.0, t) + shift, 360.0), mix(0.65, 0.75, t), mix(0.60, 0.70, t));
	}
	float t = segment / 0.25;
	return hsv_color(mod(mix(280.0, 170.0, t) + shift, 360.0), mix(0.50, 0.65, t), mix(0.40, 0.60, t));
}

// The source's vertical fade and its thin bright lip at the top of each curtain.
float curtain_alpha(float segment, float alpha_max) {
	if (segment <= 0.0 || segment >= 1.0) {
		return 0.0;
	}
	float vertical_fade = pow(1.0 - segment, 0.6);
	float edge_fade = segment < 0.1 ? segment / 0.1 : 1.0;
	return alpha_max * vertical_fade * edge_fade;
}

// The source's folded noise: a warp of up to the layer's fold amplitude either way.
float fold_offset(float source_x, float fold_scale, float fold_time, float fold_amplitude) {
	return (fbm_noise(vec2(source_x * fold_scale, fold_time), 4) - 0.5) * 2.0 * fold_amplitude;
}

// drawAuroraLayer(), four times over: each column paints one vertical curtain, folded sideways and
// brightest where the fold turns. [param bloom] collects the softened copy the bloom pass adds back.
vec4 aurora_curtains(vec2 source_pos, out vec3 bloom) {
	vec4 result = vec4(0.0);
	bloom = vec3(0.0);
	float lift = 1.0 + response_energy * 0.50 + success_pulse * 0.25 + tool_pulse * 0.20 - failure_pulse * 0.45;
	for (int layer = LAYER_COUNT - 1; layer >= 0; layer--) {
		float height = LAYER_HEIGHT[layer];
		float fold_amplitude = LAYER_FOLD_AMPLITUDE[layer];
		float fold_scale = LAYER_FOLD_SCALE[layer];
		// The source's frameCount * speed * 0.01 clock, converted to the seconds this shader gets.
		float drift = aurora_time * LAYER_SPEED[layer] * 0.3;
		float fold_time = drift * 1.5 + float(layer) * 50.0;
		float wave_time = drift + float(layer) * 100.0;

		// The stroke for column x is painted at x + fold(x), so step back through the fold once to
		// find the column that actually lands on this pixel.
		float fold_here = fold_offset(source_pos.x, fold_scale, fold_time, fold_amplitude);
		float column = source_pos.x - fold_here;
		float fold_next = fold_offset(column + AURORA_STEP, fold_scale, fold_time, fold_amplitude);
		// A steep fold crowds the strokes together, which is where the curtain's bright ribs come from.
		float fold_brightness = clamp(abs(fold_next - fold_here) * FOLD_GAIN / (fold_amplitude * 0.3), 0.3, 1.0);

		float wave = fbm_noise(vec2(column * LAYER_NOISE_SCALE[layer], wave_time), 3);
		float base_y = LAYER_Y_CENTER[layer] + wave * height - height * 0.5;
		float curtain_top = base_y - height * 0.3;
		float curtain_bottom = base_y + height * 0.7;
		float segment = (source_pos.y - curtain_top) / (curtain_bottom - curtain_top);
		if (segment <= -0.05 || segment >= 1.05) {
			continue;
		}

		// The curtain itself is painted in the source's twenty flat segments.
		float quantized = clamp(floor(segment * CURTAIN_SEGMENTS) / CURTAIN_SEGMENTS, 0.0, 1.0);
		float alpha = curtain_alpha(quantized, LAYER_ALPHA[layer] * lift) * fold_brightness;
		vec3 color = aurora_color(quantized, layer);
		result = vec4(color * alpha + result.rgb * (1.0 - alpha), alpha + result.a * (1.0 - alpha));

		// The bloom keeps the same curtain without the segment stair-stepping, and is widened in y
		// by the radius the source's blur covered before it is added back.
		vec3 bloom_color = vec3(0.0);
		for (int tap = -1; tap <= 1; tap++) {
			float tap_y = source_pos.y + float(tap) * BLOOM_RADIUS;
			float tap_segment = clamp((tap_y - curtain_top) / (curtain_bottom - curtain_top), 0.0, 1.0);
			bloom_color += aurora_color(tap_segment, layer) * curtain_alpha(tap_segment, LAYER_ALPHA[layer] * lift);
		}
		// The blur also smears the fold ribs, so they reach the bloom at a third of their contrast.
		bloom += bloom_color * (fold_brightness * 0.35 + 0.65) / 3.0;
	}
	return result;
}

void fragment() {
	vec2 uv = UV;
	vec2 frame_source = render_size / max(unit_scale, 0.0001);
	// Source pixel coordinates: the 1920px tall frame is mapped onto the overlay height.
	vec2 source_pos = vec2(uv.x * frame_source.x, uv.y * SOURCE_HEIGHT);

	vec3 color = sky_gradient(source_pos.y);
	color = composite_stars(color, source_pos);
	color = composite_glow(color, source_pos);

	vec3 bloom = vec3(0.0);
	vec4 aurora = aurora_curtains(source_pos, bloom);
	color = color * (1.0 - aurora.a) + aurora.rgb;
	// The sketch adds a third-size blurred copy of the curtains back on top, at 0.18 of its colour.
	color += bloom * BLOOM_STRENGTH;

	COLOR = vec4(color, overlay_opacity);
}
