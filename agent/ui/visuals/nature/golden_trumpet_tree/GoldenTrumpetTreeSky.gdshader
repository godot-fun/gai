shader_type canvas_item;
render_mode unshaded, blend_mix;

// Port of amycardoso's MIT-licensed p5 sketch "Ipê no Cerrado":
// https://github.com/amycardoso/creative-coding/tree/main/sketches/landscape/ipe-no-cerrado
//
// The painted backdrop (lilac-to-rose-gold sky with thin dusk haze, the horizon glow and the dusky
// mauve earth) runs on the GPU. The tree, blossoms, termite mounds, dry grass and settled petals
// are CPU drawn once per night into an offscreen buffer by GoldenTrumpetTree.gd, because the source's
// crown is several thousand blossom puffs.
//
// Constants carry over from the source's 800x800 canvas, evaluated in that pixel space.

uniform vec2 render_size = vec2(800.0, 800.0);
// Screen pixels per source pixel; the painting keeps the source's 800-square proportions.
uniform float unit_scale = 1.0;
uniform float sky_seed = 0.0;
uniform float response_energy : hint_range(0.0, 1.0) = 0.0;
uniform float reasoning_energy : hint_range(0.0, 1.0) = 0.0;
uniform float success_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float failure_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float overlay_opacity : hint_range(0.0, 1.0) = 0.88;

const float SOURCE_HEIGHT = 800.0;
const float HORIZON_SOURCE = 592.0;
const vec3 GLOW_COLOR = vec3(1.0, 0.839, 0.549);
const vec3 GROUND_NEAR_COLOR = vec3(0.290, 0.133, 0.173);
const vec3 GROUND_FAR_COLOR = vec3(0.063, 0.031, 0.055);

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

// Source palette: deep lilac crown -> rose -> warm gold at the horizon.
vec3 sky_ramp(float position) {
	if (position < 0.26) {
		return mix(vec3(62.0, 38.0, 110.0), vec3(108.0, 62.0, 148.0), position / 0.26);
	}
	if (position < 0.55) {
		return mix(vec3(108.0, 62.0, 148.0), vec3(196.0, 104.0, 150.0), (position - 0.26) / 0.29);
	}
	if (position < 0.82) {
		return mix(vec3(196.0, 104.0, 150.0), vec3(244.0, 156.0, 128.0), (position - 0.55) / 0.27);
	}
	return mix(vec3(244.0, 156.0, 128.0), vec3(252.0, 196.0, 122.0), clamp((position - 0.82) / 0.18, 0.0, 1.0));
}

void fragment() {
	vec2 source = UV * render_size / max(unit_scale, 0.0001);
	float position = clamp(source.y / HORIZON_SOURCE, 0.0, 1.0);
	vec3 color = sky_ramp(position);

	// Thin horizontal dusk haze.
	float haze = value_noise(vec2(sky_seed, source.y * 0.006)) * 12.0 - 6.0;
	float haze_fine = value_noise(vec2(sky_seed + 1.5, source.y * 0.018)) * 5.0 - 2.5;
	color += vec3(haze * 0.5 + haze_fine, haze * 0.2, haze_fine * 0.5);

	// Warm band hugging the horizon; agent activity breathes it.
	float glow_distance = clamp(abs(source.y - (HORIZON_SOURCE - 5.0)) / 22.0, 0.0, 1.0);
	float glow = (1.0 - glow_distance * glow_distance) * (130.0 / 255.0);
	glow *= 1.0 + reasoning_energy * 0.40 + response_energy * 0.20 + success_pulse * 0.30 - failure_pulse * 0.45;
	color = mix(color, GLOW_COLOR * 255.0, clamp(glow, 0.0, 1.0));

	// Dusky mauve earth fading into a dark plum floor.
	float depth = clamp((source.y - HORIZON_SOURCE) / (SOURCE_HEIGHT - HORIZON_SOURCE), 0.0, 1.0);
	vec3 ground = mix(GROUND_NEAR_COLOR, GROUND_FAR_COLOR, depth) * 255.0;
	color = mix(color, ground, step(HORIZON_SOURCE, source.y));

	COLOR = vec4(color / 255.0, overlay_opacity);
}
