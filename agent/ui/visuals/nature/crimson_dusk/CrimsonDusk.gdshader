shader_type canvas_item;
render_mode unshaded, blend_mix;

// Port of amycardoso's MIT-licensed p5 sketch "Crimson Dusk":
// https://github.com/amycardoso/creative-coding/tree/main/sketches/landscape/crimson-dusk
//
// The painted backdrop runs on the GPU: the crimson-to-purple sky with its dusk haze, the warm
// horizon glow, the indigo ocean with its reflection shimmer, and the dark foreground gradient.
// The source strokes the shimmer as 38 sine polylines; evaluating only the nearest line per pixel
// reproduces them in constant time and lets them drift with time. Boat, terrain, lifeguard tower,
// birds are CPU drawn by CrimsonDusk.gd.
//
// All constants carry over from the source's 800x800 canvas, evaluated in that pixel space.

uniform vec2 render_size = vec2(800.0, 800.0);
// Screen pixels per source pixel; the painting keeps the source's 800-square proportions.
uniform float unit_scale = 1.0;
uniform float sky_seed = 0.0;
uniform float wave_phase = 0.0;
uniform float response_energy : hint_range(0.0, 1.0) = 0.0;
uniform float reasoning_energy : hint_range(0.0, 1.0) = 0.0;
uniform float success_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float failure_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float overlay_opacity : hint_range(0.0, 1.0) = 0.88;

const float SOURCE_HEIGHT = 800.0;
const float HORIZON_SOURCE = 452.0;
const float OCEAN_BOTTOM_SOURCE = 656.0;
const float SHIMMER_LINES = 38.0;
const vec3 GLOW_COLOR = vec3(0.949, 0.518, 0.322);
const vec3 OCEAN_NEAR_COLOR = vec3(0.188, 0.137, 0.580);
const vec3 OCEAN_FAR_COLOR = vec3(0.055, 0.086, 0.392);
const vec3 FOREGROUND_NEAR_COLOR = vec3(0.137, 0.031, 0.043);
const vec3 FOREGROUND_FAR_COLOR = vec3(0.024, 0.012, 0.020);
const vec3 SHIMMER_NEAR_COLOR = vec3(0.894, 0.431, 0.337);
const vec3 SHIMMER_FAR_COLOR = vec3(0.361, 0.188, 0.298);

float hash21(vec2 point) {
	return fract(sin(dot(point, vec2(127.1, 311.7))) * 43758.5453123);
}

float value_noise(vec2 point) {
	vec2 cell = floor(point);
	vec2 local = fract(point);
	local = local * local * (3.0 - 2.0 * local);
	return mix(
		mix(hash21(cell), hash21(cell + vec2(1.0, 0.0)), local.x),
		mix(hash21(cell + vec2(0.0, 1.0)), hash21(cell + vec2(1.0, 1.0)), local.x),
		local.y);
}

// Source palette: purple-crimson crown -> crimson -> orange -> warm dusk at the horizon.
vec3 sky_ramp(float position) {
	if (position < 0.18) {
		return mix(vec3(48.0, 5.0, 58.0), vec3(148.0, 14.0, 28.0), position / 0.18);
	}
	if (position < 0.44) {
		return mix(vec3(148.0, 14.0, 28.0), vec3(210.0, 54.0, 16.0), (position - 0.18) / 0.26);
	}
	if (position < 0.72) {
		return mix(vec3(210.0, 54.0, 16.0), vec3(232.0, 100.0, 30.0), (position - 0.44) / 0.28);
	}
	return mix(vec3(232.0, 100.0, 30.0), vec3(215.0, 82.0, 76.0), clamp((position - 0.72) / 0.28, 0.0, 1.0));
}

// One cheap evaluation of the source's 38 stroked shimmer polylines: the nearest line to this
// pixel is the only one that can cover it.
vec3 shimmer(vec3 ocean, vec2 source, float source_width) {
	float ocean_height = OCEAN_BOTTOM_SOURCE - HORIZON_SOURCE;
	float relative_depth = (source.y - HORIZON_SOURCE) / ocean_height;
	float line_index = clamp(floor(relative_depth * SHIMMER_LINES + 0.5), 0.0, SHIMMER_LINES - 1.0);
	float line_depth = line_index / SHIMMER_LINES;
	float line_y = HORIZON_SOURCE + line_depth * ocean_height;
	float phase = line_index * 0.6 + wave_phase;
	float wave_y = line_y + sin(source.x * 0.023 + phase) * 1.4 + sin(source.x * 0.011 + phase * 0.6) * 0.8;
	float line_width = source_width * mix(0.80, 0.10, line_depth);
	float line_start = (source_width - line_width) * 0.5;
	float inside = step(line_start, source.x) * step(source.x, line_start + line_width);
	float stroke = 1.0 - smoothstep(0.7, 1.8, abs(source.y - wave_y));
	float alpha = mix(70.0, 4.0, pow(line_depth, 0.55)) / 255.0;
	alpha *= 1.0 + response_energy * 0.45;
	vec3 line_color = mix(SHIMMER_NEAR_COLOR, SHIMMER_FAR_COLOR, line_depth) * 255.0;
	return mix(ocean, line_color, clamp(alpha * stroke * inside, 0.0, 1.0));
}

void fragment() {
	vec2 source = UV * render_size / max(unit_scale, 0.0001);
	float source_width = render_size.x / max(unit_scale, 0.0001);
	vec3 color;

	if (source.y < HORIZON_SOURCE) {
		float position = clamp(source.y / HORIZON_SOURCE, 0.0, 1.0);
		color = sky_ramp(position);
		// Thin horizontal atmosphere banding, as in the source.
		float haze = value_noise(vec2(sky_seed, source.y * 0.006)) * 14.0 - 7.0;
		float haze_fine = value_noise(vec2(sky_seed + 1.5, source.y * 0.018)) * 5.0 - 2.5;
		color += vec3(haze * 0.45 + haze_fine, haze * 0.1, haze_fine * 0.3);
		// Warm band hugging the horizon; agent activity breathes it.
		float glow_distance = abs(source.y - (HORIZON_SOURCE - 4.0)) / 20.0;
		float glow = max(0.0, 1.0 - glow_distance * glow_distance) * (160.0 / 255.0);
		glow *= 1.0 + reasoning_energy * 0.35 + response_energy * 0.15 + success_pulse * 0.30 - failure_pulse * 0.45;
		color = mix(color, GLOW_COLOR * 255.0, clamp(glow, 0.0, 1.0));
	} else if (source.y <= OCEAN_BOTTOM_SOURCE) {
		float depth = (source.y - HORIZON_SOURCE) / (OCEAN_BOTTOM_SOURCE - HORIZON_SOURCE);
		color = mix(OCEAN_NEAR_COLOR, OCEAN_FAR_COLOR, depth) * 255.0;
		color = shimmer(color, source, source_width);
	} else {
		float depth = (source.y - OCEAN_BOTTOM_SOURCE) / (SOURCE_HEIGHT - OCEAN_BOTTOM_SOURCE);
		color = mix(FOREGROUND_NEAR_COLOR, FOREGROUND_FAR_COLOR, depth) * 255.0;
	}

	COLOR = vec4(color / 255.0, overlay_opacity);
}
