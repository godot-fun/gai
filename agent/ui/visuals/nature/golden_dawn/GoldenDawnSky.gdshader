shader_type canvas_item;
render_mode unshaded, blend_mix;

// A Godot canvas-shader port of amycardoso's MIT-licensed p5 sketch "Golden Dawn":
// https://github.com/amycardoso/creative-coding/tree/main/sketches/landscape/golden-dawn
//
// The source paints its 800x800 frame one row at a time: a four-stop sky ramp from deep violet
// through purple and magenta to gold, two thin noise bands jittering that ramp, a gold band on
// the horizon and a morning star with its halo. All of that is ported here, row for row. The land - the mountain silhouette, the foreground ridge, the pines, the cabin
// and the birds - is CPU drawn above this canvas by GoldenDawn.gd.
//
// This shader paints one opaque frame; GoldenDawn.gd composites it with the land and lays the
// finished picture over the chat at a single alpha, so the dark landscape never hides the text.

uniform vec2 render_size = vec2(1280.0, 720.0);
// Screen pixels per source pixel, so distances can be measured in the source's own units.
uniform float unit_scale = 1.0;
uniform float elapsed = 0.0;
// Seed of the two noise bands that break up the sky ramp.
uniform float sky_seed = 0.0;
// Morning star position in UV space.
uniform vec2 star_center = vec2(0.30, 0.14);
uniform float overlay_opacity : hint_range(0.0, 1.0) = 1.0;
uniform float response_energy : hint_range(0.0, 1.0) = 0.0;
uniform float reasoning_energy : hint_range(0.0, 1.0) = 0.0;
uniform float tool_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float success_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float failure_pulse : hint_range(0.0, 1.0) = 0.0;

// The source composes on an 800x800 canvas and ends the sky at 0.58.
const float SOURCE_SIZE = 800.0;
const float HORIZON = 0.58;

const vec3 STAR_HALO = vec3(232.0, 224.0, 192.0) / 255.0;
const vec3 STAR_CORE = vec3(255.0, 255.0, 245.0) / 255.0;
const vec3 HORIZON_GOLD = vec3(248.0, 200.0, 60.0) / 255.0;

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

// The source's four-stop ramp, kept in 0..255 so the noise bands can be added before clamping.
vec3 sky_ramp(float position) {
	if (position < 0.20) {
		return mix(vec3(12.0, 4.0, 32.0), vec3(40.0, 12.0, 80.0), position / 0.20);
	}
	if (position < 0.48) {
		return mix(vec3(40.0, 12.0, 80.0), vec3(104.0, 32.0, 160.0), (position - 0.20) / 0.28);
	}
	if (position < 0.74) {
		return mix(vec3(104.0, 32.0, 160.0), vec3(192.0, 96.0, 32.0), (position - 0.48) / 0.26);
	}
	return mix(vec3(192.0, 96.0, 32.0), vec3(248.0, 208.0, 80.0), clamp((position - 0.74) / 0.26, 0.0, 1.0));
}

void fragment() {
	vec2 uv = UV;
	// Source pixel coordinates: the 800px tall frame is mapped onto the overlay height.
	float source_y = uv.y * SOURCE_SIZE;
	float ramp_position = clamp(source_y / (HORIZON * SOURCE_SIZE), 0.0, 1.0);
	// Streaming, tool work and a finished reply walk the dawn up the sky; errors pull it back.
	ramp_position = clamp(
		ramp_position - response_energy * 0.05 - success_pulse * 0.03 + failure_pulse * 0.04,
		0.0, 1.0);

	vec3 sky = sky_ramp(ramp_position);

	// The source's two noise bands: a wide one carrying most of the red, a fine one the blue.
	float wide_band = value_noise(vec2(sky_seed + 0.5, source_y * 0.006)) * 14.0 - 7.0;
	float fine_band = value_noise(vec2(sky_seed + 1.5, source_y * 0.018)) * 5.0 - 2.5;
	// Reasoning makes the bands crawl, but never enough to read as movement.
	float shimmer = sin(elapsed * 0.55 + source_y * 0.05) * reasoning_energy * 1.6;
	sky.r += wide_band * 0.45 + fine_band + shimmer;
	sky.g += wide_band * 0.10;
	sky.b += fine_band * 0.30 - shimmer * 0.5;
	sky = clamp(sky, vec3(0.0), vec3(255.0)) / 255.0;

	// Gold band pooled on the horizon: (1 - d^2) over the 20px window around it.
	float glow_distance = abs(source_y - (HORIZON * SOURCE_SIZE - 4.0)) / 20.0;
	if (glow_distance < 1.0) {
		float glow = (1.0 - glow_distance * glow_distance) * (150.0 / 255.0);
		glow *= 1.0 + response_energy * 0.40 + tool_pulse * 0.25 + success_pulse * 0.30 - failure_pulse * 0.45;
		sky = mix(sky, HORIZON_GOLD, clamp(glow, 0.0, 1.0));
	}

	// The morning star: the source's four halo ellipses, as one smooth falloff, plus its core.
	vec2 star_offset = (uv - star_center) * render_size / max(unit_scale, 0.0001);
	float star_distance = length(star_offset);
	float twinkle = 0.86 + 0.14 * sin(elapsed * 1.1 + sky_seed);
	float flare = clamp(1.0 + tool_pulse * 0.45 + success_pulse * 0.50 - failure_pulse * 0.80, 0.0, 1.8);
	float halo = 0.10 * exp(-star_distance * 0.30)
		+ 0.30 * exp(-star_distance * 0.85)
		+ 0.85 * exp(-star_distance * 2.00);
	sky = mix(sky, STAR_HALO, clamp(halo * twinkle * flare * 0.9, 0.0, 1.0));
	float core = smoothstep(2.2, 0.6, star_distance) * clamp(flare, 0.0, 1.2);
	sky = mix(sky, STAR_CORE, clamp(core, 0.0, 1.0));

		COLOR = vec4(sky, overlay_opacity);
}
