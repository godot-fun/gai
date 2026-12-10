shader_type canvas_item;
render_mode unshaded, blend_mix;

// A Godot canvas-shader port of amycardoso's MIT-licensed p5 sketch "Luar do Sertão":
// https://github.com/amycardoso/creative-coding/tree/main/sketches/landscape/luar-do-sertao
// The sky wash, stars, low moon, serra ridge, caatinga ground and vignette are analytic here;
// the mandacaru cacti, windmill and fireflies are CPU drawn above this canvas by BacklandsMoonlight.gd.
//
// The p5 original paints a 800x800 still at full opacity. This overlay keeps the same palette
// but stays translucent where chat text lives, so the authored wash never hides the transcript.

uniform vec2 render_size = vec2(1280.0, 720.0);
uniform float horizon = 0.72;
uniform float elapsed = 0.0;
uniform vec2 moon_center = vec2(0.48, 0.24);
uniform float moon_radius = 0.11;
uniform float sky_seed = 0.0;
uniform float maria_seed = 0.0;
uniform float terrain_seed = 0.0;
uniform float response_energy : hint_range(0.0, 1.0) = 0.0;
uniform float reasoning_energy : hint_range(0.0, 1.0) = 0.0;
uniform float tool_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float success_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float failure_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float overlay_opacity : hint_range(0.0, 1.0) = 0.94;
// Dark landscape areas stay translucent so the transcript remains readable underneath.
uniform float dark_alpha : hint_range(0.0, 1.0) = 0.30;
uniform float bright_alpha : hint_range(0.0, 1.0) = 0.76;
uniform float dark_level : hint_range(0.0, 1.0) = 0.02;
uniform float bright_level : hint_range(0.0, 1.0) = 0.30;

const vec3 STAR_COLOR = vec3(0.839, 0.878, 0.957);
const vec3 MOON_COLOR = vec3(0.925, 0.925, 0.863);
const vec3 MARIA_COLOR = vec3(0.729, 0.749, 0.702);
const vec3 GLOW_COLOR = vec3(0.769, 0.839, 0.824);
const vec3 LIMB_COLOR = vec3(0.706, 0.769, 0.745);
const vec3 SERRA_COLOR = vec3(0.063, 0.133, 0.173);
const vec3 RIM_COLOR = vec3(0.471, 0.627, 0.620);
const vec3 GROUND_FAR_COLOR = vec3(0.039, 0.063, 0.078);
const vec3 GROUND_NEAR_COLOR = vec3(0.016, 0.024, 0.035);
const vec3 CAATINGA_COLOR = vec3(0.024, 0.035, 0.051);
const vec3 VIGNETTE_COLOR = vec3(0.008, 0.016, 0.031);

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

// Source palette: four indigo-to-teal stops, interpolated by height inside the sky.
vec3 sky_ramp(float position) {
	if (position < 0.30) {
		return mix(vec3(8.0, 6.0, 32.0), vec3(14.0, 18.0, 62.0), position / 0.30);
	}
	if (position < 0.62) {
		return mix(vec3(14.0, 18.0, 62.0), vec3(22.0, 52.0, 92.0), (position - 0.30) / 0.32);
	}
	if (position < 0.86) {
		return mix(vec3(22.0, 52.0, 92.0), vec3(34.0, 92.0, 108.0), (position - 0.62) / 0.24);
	}
	return mix(vec3(34.0, 92.0, 108.0), vec3(52.0, 122.0, 118.0), clamp((position - 0.86) / 0.14, 0.0, 1.0));
}

// One star per hash-selected cell. The p5 source scatters 360 seeded points; a cell grid gives
// the same density in a single pass, and the vertical gate thins them toward the horizon.
float star_field(vec2 pixel, float cell_px, float seed, float occupancy) {
	vec2 cell = floor(pixel / cell_px);
	vec2 local = fract(pixel / cell_px);
	float gate = hash21(cell + vec2(seed, seed * 0.37));
	float presence = step(1.0 - occupancy, gate);
	vec2 center = vec2(
		hash21(cell + vec2(seed + 11.3, 5.1)),
		0.18 + 0.64 * hash21(cell + vec2(seed + 27.7, 9.3)));
	float size = mix(0.55, 1.7, hash21(cell + vec2(seed + 41.9, 3.3)));
	float bright = 0.22 + 0.78 * hash21(cell + vec2(seed + 53.1, 7.7));
	float twinkle = 0.62 + 0.38 * sin(elapsed * (0.7 + 2.4 * hash21(cell + vec2(seed + 61.3, 2.9))) + gate * 6.2831853);
	float distance_to_star = length((local - center) * cell_px);
	return presence * bright * twinkle * (1.0 - smoothstep(size * 0.35, size * 1.5, distance_to_star));
}

// Straight-alpha "source over" accumulation. Keeping the coverage separate from the colour lets
// the finished scene multiply once by overlay_opacity instead of per layer.
void source_over(inout vec3 color, inout float coverage, vec3 source, float source_coverage) {
	float clamped_source = clamp(source_coverage, 0.0, 1.0);
	float out_coverage = coverage + clamped_source * (1.0 - coverage);
	float weight = out_coverage > 0.0001 ? clamped_source / out_coverage : 0.0;
	color = mix(color, source, weight);
	coverage = out_coverage;
}

void fragment() {
	vec2 pixel = UV * render_size;
	float height = max(render_size.y, 1.0);
	float width = max(render_size.x, 1.0);
	float horizon_y = height * horizon;
	vec2 moon_px = moon_center * render_size;
	float moon_r = moon_radius * height;

	// Sky wash with the source's thin horizontal haze bands.
	float position = clamp(pixel.y / max(horizon_y, 1.0), 0.0, 1.0);
	vec3 sky = sky_ramp(position);
	float band_y = pixel.y / height * 4.8;
	float wide = (value_noise(vec2(sky_seed, band_y)) - 0.5) * 20.0;
	float fine = (value_noise(vec2(sky_seed + 17.0, band_y * 3.0)) - 0.5) * 8.0;
	sky = (sky + vec3(fine * 0.4, wide * 0.25, wide * 0.45 + fine)) / 255.0;
	// Thinnest in the middle of the sky, where the chat transcript sits.
	float sky_coverage = mix(mix(0.74, 0.46, smoothstep(0.0, 0.45, position)), 0.66, smoothstep(0.45, 1.0, position));
	vec3 color = sky;
	float coverage = sky_coverage;

	// Stars, fading out inside the moon's halo and toward the horizon.
	float halo = clamp((length(pixel - moon_px) - moon_r * 1.15) / (moon_r * 2.2), 0.0, 1.0);
	float horizon_fade = clamp(1.0 - pixel.y / max(horizon_y, 1.0), 0.15, 1.0);
	float sky_only = 1.0 - step(horizon_y, pixel.y);
	float stars = star_field(pixel, 27.0, sky_seed, 0.42)
		+ star_field(pixel, 63.0, sky_seed + 40.0, 0.30) * 1.45;
	stars *= halo * horizon_fade * sky_only * (1.0 + success_pulse * 0.35 - failure_pulse * 0.4);
	source_over(color, coverage, STAR_COLOR, clamp(stars, 0.0, 1.0));

	// The source stacks 42 halo circles out to a radius of ~0.75 of the canvas; reproducing that
	// accumulation analytically gives the same wide, slowly decaying glow in one evaluation.
	float glow_spread = clamp((length(pixel - moon_px) - moon_r) / max(height * 0.75, 1.0), 0.0, 1.0);
	float glow = 0.34 * (1.0 - sqrt(glow_spread));
	glow += exp(-max(length(pixel - moon_px) - moon_r, 0.0) / max(moon_r * 0.55, 1.0)) * 0.22;
	glow *= 1.0 + reasoning_energy * 0.24 + tool_pulse * 0.18 + success_pulse * 0.22 - failure_pulse * 0.30;
	source_over(color, coverage, GLOW_COLOR, clamp(glow, 0.0, 0.85));

	// Moon disc with drifting two-octave maria.
	float moon_distance = length(pixel - moon_px);
	float disc = 1.0 - smoothstep(moon_r - 1.5, moon_r + 0.5, moon_distance);
	vec2 maria_drift = vec2(elapsed * 0.35, elapsed * 0.12);
	float maria = value_noise((pixel - moon_px + maria_drift) * 0.02 + vec2(maria_seed, 0.0)) * 0.7
		+ value_noise((pixel - moon_px + maria_drift) * 0.055 + vec2(maria_seed + 50.0, 0.0)) * 0.3;
	vec3 moon_color = mix(MOON_COLOR, MARIA_COLOR, smoothstep(0.50, 0.72, maria) * 0.55);
	moon_color *= clamp(1.0 - failure_pulse * 0.18, 0.0, 1.0);
	source_over(color, coverage, moon_color, disc * 0.97);
	source_over(color, coverage, LIMB_COLOR, (1.0 - smoothstep(0.4, 1.8, abs(moon_distance - moon_r))) * 0.09);

	// Distant serra: squared noise ridge with a faint moonlit crest line.
	float ridge_noise = value_noise(vec2(pixel.x / width * 3.2 + terrain_seed, 4.7));
	ridge_noise *= ridge_noise;
	float ridge_y = horizon_y - ridge_noise * height * 0.0575 - height * 0.005;
	float serra = smoothstep(ridge_y - 0.7, ridge_y + 0.7, pixel.y) * (1.0 - step(horizon_y, pixel.y));
	source_over(color, coverage, SERRA_COLOR, serra * 0.95);
	float rim = (1.0 - smoothstep(0.4, 1.7, abs(pixel.y - ridge_y))) * (1.0 - step(horizon_y, pixel.y)) * 0.18;
	source_over(color, coverage, RIM_COLOR, rim);

	// Ground gradient, then the near-black caatinga scrub contour.
	float ground_mask = smoothstep(horizon_y - 0.7, horizon_y + 0.7, pixel.y);
	float ground_position = clamp((pixel.y - horizon_y) / max(height - horizon_y, 1.0), 0.0, 1.0);
	source_over(color, coverage, mix(GROUND_FAR_COLOR, GROUND_NEAR_COLOR, ground_position), ground_mask * 0.94);
	float contour_noise = value_noise(vec2(pixel.x / width * 11.0 + terrain_seed, 12.3))
		+ value_noise(vec2(pixel.x / width * 26.0 + terrain_seed, 31.7));
	float contour_y = height * (0.845 + (contour_noise - 1.0) * 0.032);
	source_over(color, coverage, CAATINGA_COLOR, smoothstep(contour_y - 1.0, contour_y + 1.0, pixel.y) * 0.96);

	// Soft vignette. The source also strokes a 10px deep blue-black picture border, but a hard
	// frame around a full-screen overlay reads as a rendering seam, so only the soft falloff of
	// that border is kept. The dither term keeps the low alpha from banding.
	vec2 edge_point = min(pixel, render_size - pixel);
	float edge = max(min(edge_point.x, edge_point.y), 0.0);
	float vignette = 1.0 - smoothstep(0.0, height * 0.185, edge);
	float vignette_dither = (hash21(floor(pixel)) - 0.5) / 255.0;
	source_over(color, coverage, VIGNETTE_COLOR, clamp(vignette * 0.30 + vignette_dither, 0.0, 0.6));

	// Weight the final alpha by the scene brightness. This keeps the moonlit sky vivid while
	// preventing the near-black ground from becoming an opaque panel over the transcript.
	float brightness = max(max(color.r, color.g), color.b);
	float scene_alpha = mix(dark_alpha, bright_alpha, smoothstep(dark_level, bright_level, brightness));
	COLOR = vec4(color, clamp(scene_alpha * overlay_opacity, 0.0, 1.0));
}
