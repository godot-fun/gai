shader_type canvas_item;
render_mode unshaded, blend_mix;

// Still water for "Sob a Lua": mirrors the painted buffer about the waterline with the source's
// depth-dependent sine wobble, then lays its blue fade, the waterline glow and the vignette over
// it. Sampling the same SubViewport texture as the top half reproduces the p5 `pg` reflection.

uniform sampler2D sky_texture : filter_linear, repeat_disable;
// Full effect size in the source's 800-space pixels.
uniform vec2 full_size = vec2(800.0, 800.0);
// Sky buffer width in the source's 800-space pixels (it grows on wide windows).
uniform float source_width = 800.0;
uniform float wobble_phase = 0.0;
uniform float wobble_scale = 1.0;
uniform vec2 uv_offset = vec2(0.0, 0.66);
uniform vec2 uv_scale = vec2(1.0, 0.34);
uniform float overlay_opacity : hint_range(0.0, 1.0) = 0.85;

const float HORIZON_SOURCE = 528.0;
const float WATER_SOURCE_HEIGHT = 272.0;
const vec3 FADE_NEAR_COLOR = vec3(0.055, 0.086, 0.212);
const vec3 FADE_FAR_COLOR = vec3(0.031, 0.047, 0.141);
const vec3 WATERLINE_COLOR = vec3(0.235, 0.314, 0.510);

void fragment() {
	float depth = UV.y;
	float depth_pixels = depth * WATER_SOURCE_HEIGHT;
	// `wob = (1.5 + depth * 7) * sin(yy * 0.06 + seed)` from the source, now time driven.
	float wobble = (1.5 + depth * 7.0) * wobble_scale * sin(depth_pixels * 0.06 + wobble_phase);
	vec2 sample_uv = vec2(
		(UV.x * source_width + wobble) / max(source_width, 1.0),
		(HORIZON_SOURCE - 2.0 - depth_pixels) / HORIZON_SOURCE);
	vec3 color = texture(sky_texture, clamp(sample_uv, vec2(0.0), vec2(1.0))).rgb;

	// Blue depth fade: rgba(14,22,54,0.15) at the waterline -> rgba(8,12,36,0.9) at the bottom.
	vec3 fade_color = mix(FADE_NEAR_COLOR, FADE_FAR_COLOR, depth);
	color = mix(color, fade_color, mix(0.15, 0.9, depth));

	// Waterline glow, a 2px line straddling the horizon in the source.
	float waterline = (1.0 - smoothstep(0.0, 2.0, depth_pixels)) * (60.0 / 255.0);
	color = mix(color, WATERLINE_COLOR, waterline);

	vec2 full_pixel = (uv_offset + UV * uv_scale) * full_size;
	float vignette_distance = length(full_pixel - vec2(full_size.x * 0.5, full_size.y * 0.47));
	float vignette = smoothstep(full_size.y * 0.3, full_size.y * 0.75, vignette_distance) * 0.5;
	COLOR = vec4(color * (1.0 - vignette), overlay_opacity);
}
