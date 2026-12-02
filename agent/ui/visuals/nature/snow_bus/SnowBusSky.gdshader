shader_type canvas_item;
render_mode unshaded, blend_mix;

// Port of amycardoso's MIT-licensed p5 sketch "Bus 142". The effect is named "Snow Bus" for what it
// paints rather than for the story the source borrowed it from:
// https://github.com/amycardoso/creative-coding/tree/main/sketches/landscape/bus-142
//
// The world thaws from cold isolation to warmth: the source lerps a cold and a warm palette by a
// cycle progress value. Here that backdrop runs on the GPU — sky gradient, fading stars, the three
// noise mountain ridges and the warm horizon glow — while SnowBus.gd draws the treeline,
// the ground, the bus, the seated figure, the drifting particles and the quote on top.
//
// All constants carry over from the source's 800x500 canvas, evaluated in that pixel space.

uniform vec2 render_size = vec2(800.0, 500.0);
// Screen pixels per source pixel; the canvas keeps the source's 8:5 proportions.
uniform float unit_scale = 1.0;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float star_seed = 0.0;
uniform float elapsed = 0.0;
uniform float overlay_opacity : hint_range(0.0, 1.0) = 0.88;

const float SOURCE_HEIGHT = 500.0;
const float HORIZON_SOURCE = 300.0;
const vec3 COLD_SKY_TOP = vec3(0.039, 0.086, 0.157);
const vec3 COLD_SKY_BOTTOM = vec3(0.102, 0.165, 0.267);
const vec3 WARM_SKY_TOP = vec3(0.831, 0.569, 0.227);
const vec3 WARM_SKY_BOTTOM = vec3(0.780, 0.361, 0.227);
const vec3 COLD_MOUNTAIN_0 = vec3(0.051, 0.122, 0.227);
const vec3 COLD_MOUNTAIN_1 = vec3(0.078, 0.157, 0.267);
const vec3 COLD_MOUNTAIN_2 = vec3(0.102, 0.188, 0.314);
const vec3 WARM_MOUNTAIN_0 = vec3(0.353, 0.227, 0.165);
const vec3 WARM_MOUNTAIN_1 = vec3(0.416, 0.290, 0.188);
const vec3 WARM_MOUNTAIN_2 = vec3(0.478, 0.353, 0.220);
const vec3 GLOW_COLOR = vec3(0.902, 0.627, 0.196);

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

// One mountain layering pass: baseline is a fraction of the canvas, amplitude in source pixels.
float ridge_height(float x, float baseline, float amplitude, float noise_scale, float noise_offset) {
	float height = value_noise(vec2(x * noise_scale + noise_offset, noise_offset * 0.37));
	return baseline * SOURCE_HEIGHT - height * amplitude;
}

void fragment() {
	vec2 source = UV * render_size / max(unit_scale, 0.0001);
	float source_width = render_size.x / max(unit_scale, 0.0001);
	float vertical = clamp(source.y / SOURCE_HEIGHT, 0.0, 1.0);
	vec3 color = mix(mix(COLD_SKY_TOP, WARM_SKY_TOP, progress), mix(COLD_SKY_BOTTOM, WARM_SKY_BOTTOM, progress), vertical);

	// Stars fade as the world warms.
	if (source.y < HORIZON_SOURCE) {
		float cell = 34.0;
		vec2 grid = floor(source / cell);
		vec2 local = fract(source / cell);
		float gate = hash21(grid + vec2(star_seed, star_seed * 0.41));
		float presence = step(0.72, gate);
		vec2 center = vec2(hash21(grid + vec2(star_seed + 9.1, 3.3)), hash21(grid + vec2(star_seed + 21.7, 7.9)));
		float radius = mix(0.5, 1.5, hash21(grid + vec2(star_seed + 33.1, 1.7)));
		float twinkle = 0.65 + 0.35 * sin(elapsed * (1.2 + 2.4 * hash21(grid + vec2(star_seed + 45.3, 5.9))) + gate * 6.2831853);
		float body = 1.0 - smoothstep(radius * 0.5, radius * 1.5, length((local - center) * cell));
		float star = presence * body * twinkle * (1.0 - progress);
		color = mix(color, vec3(1.0), clamp(star, 0.0, 1.0));
	}

	// Three overlapping ridges, nearest last so it wins over the ones behind it.
	float ridge_0 = ridge_height(source.x, 0.32, 120.0, 0.005, 0.0);
	float ridge_1 = ridge_height(source.x, 0.40, 90.0, 0.007, 100.0);
	float ridge_2 = ridge_height(source.x, 0.48, 60.0, 0.009, 200.0);
	if (source.y > ridge_0) {
		color = mix(COLD_MOUNTAIN_0, WARM_MOUNTAIN_0, progress);
	}
	if (source.y > ridge_1) {
		color = mix(COLD_MOUNTAIN_1, WARM_MOUNTAIN_1, progress);
	}
	if (source.y > ridge_2) {
		color = mix(COLD_MOUNTAIN_2, WARM_MOUNTAIN_2, progress);
	}

	// Warm horizon glow, fading in only once the thaw starts.
	float glow_amount = smoothstep(0.2, 1.0, progress);
	vec2 glow_distance = vec2(
		(source.x - source_width * 0.5) / (source_width * 0.62),
		(source.y - HORIZON_SOURCE) / 90.0);
	float glow = pow(clamp(1.0 - length(glow_distance), 0.0, 1.0), 1.3);
	color = mix(color, GLOW_COLOR, glow * 0.32 * glow_amount);

	COLOR = vec4(color, overlay_opacity);
}
