shader_type canvas_item;

// Midjourney hero "prompt vortex" (https://www.midjourney.com/home), worn over the live interface:
// the page behind stays readable while the swirling prompt wall and the wordmark glow on top.
//
// Every output pixel walks back through the reversed pipeline of the original:
//   1. the CRT post-process (barrel curvature, RGB chroma split, scanlines, soft-clip)
//   2. back into the prompt wall's character grid, which is rotated about the screen centre by
//      angle = time * 0.1 / max(0.1, radius) — tighter near the eye, so the text winds into a vortex
//   3. a copy of the source character cell, sampled from the pre-rendered wall texture.
// The wordmark at the eye of the vortex is a second and third static texture: its glyphs fade up
// white over the swirling characters of the same cells, gated by a per-cell mask. The banner is a
// fixed raster in output space, so it is sampled continuously rather than cell by cell.
//
// Unlike the opaque hero, nothing is painted over the screen: the interface behind is left exactly
// as it is and only the wall itself is composited on top of it, so the swirl reads as ink over the
// live chat instead of a veil across it.
//
// The wall/logo textures are rendered once by PromptVortex.gd, so a frame costs one shader run.

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D wall_texture : filter_linear, repeat_disable;
uniform sampler2D logo_texture : filter_linear, repeat_disable;
uniform sampler2D logo_bold_texture : filter_linear, repeat_disable;
uniform sampler2D logo_mask : filter_nearest, repeat_disable;

// Surface size in pixels; also the resolution the wall texture was rendered at.
uniform vec2 screen_px = vec2(1920.0, 1080.0);
uniform float elapsed_ms = 0.0;
uniform float row_count = 65.0;
uniform float column_count = 150.0;
// One character cell in pixels: (advance width, line height).
uniform vec2 cell_px = vec2(12.0, 21.0);
uniform float text_top_px = 0.0;
// Logo texture origin (cells) and its size in cells, including the padding ring.
uniform vec2 logo_origin_cell = vec2(0.0, 0.0);
uniform vec2 logo_cell_count = vec2(47.0, 7.0);
// Size of the wordmark textures in pixels.
uniform vec2 logo_size_px = vec2(1.0);
uniform float logo_fade = 0.0;
// Prompt ink, and the strength of the moving scanlines that travel with the wall.
uniform vec4 ink_color : source_color = vec4(0.235, 0.400, 0.760, 1.0);
// Theme-aware wordmark ink; unlike the prompt wall this must remain visible on light surfaces.
uniform vec4 logo_color : source_color = vec4(0.0, 0.84, 0.68, 1.0);
uniform float scanline_opacity : hint_range(0.0, 1.0) = 0.4;

const float CURVATURE_DURATION_MS = 3000.0;
const float SCANLINE_SPEED = 0.0000005;

float ease_out_quad(float t) {
	return t * (2.0 - t);
}

// Premultiplied vortex light at one point of the *unwarped* canvas.
vec4 vortex_ink(vec2 point_px) {
	vec4 ink = vec4(0.0);
	float column = floor(point_px.x / cell_px.x);
	float row_offset_px = point_px.y - text_top_px;
	bool inside = column >= 0.0 && column < column_count && row_offset_px >= 0.0 && row_offset_px < row_count * cell_px.y;
	if (!inside) {
		return ink;
	}
	float row = floor(row_offset_px / cell_px.y);
	vec2 local = vec2(fract(point_px.x / cell_px.x), fract(row_offset_px / cell_px.y));

	// Differential rotation: the angle grows as the radius shrinks, so the eye spins fastest.
	float nx = column * 2.0 / column_count - 1.0;
	float ny = 1.0 - row * 2.0 / row_count;
	float radius = sqrt(nx * nx + ny * ny);
	float angle = elapsed_ms * 0.001 * 0.1 / max(0.1, radius);
	float angle_sin = sin(angle);
	float angle_cos = cos(angle);
	float rotated_x = nx * angle_cos + ny * angle_sin;
	float rotated_y = nx * angle_sin - ny * angle_cos;
	float source_column = floor((rotated_x + 1.0) * 0.5 * column_count);
	float source_row = floor((rotated_y + 1.0) * 0.5 * row_count);
	float coverage = 0.0;
	if (source_column >= 0.0 && source_column < column_count && source_row >= 0.0) {
		source_row = mod(source_row, row_count);
		// Copy the whole source character cell, keeping the sub-cell offset of this pixel.
		vec2 wall_uv = (vec2(source_column, source_row) + local) / vec2(column_count, row_count);
		coverage = texture(wall_texture, wall_uv).a;
	}
	vec4 swirl = vec4(ink_color.rgb * coverage, coverage);

	// Wordmark: dissolve the swirling character of these cells and fade the banner glyph in.
	// The banner is a fixed raster in output space, so it is sampled continuously instead of one
	// character cell at a time — a figlet glyph's underscores and pipes cross cell bands.
	vec4 wordmark = vec4(0.0);
	if (logo_fade > 0.002) {
		// The banner texture starts at its top-left cell of the character grid.
		vec2 logo_origin_px = vec2(logo_origin_cell.x * cell_px.x, text_top_px + logo_origin_cell.y * cell_px.y);
		vec2 logo_px = point_px - logo_origin_px;
		if (logo_px.x >= 0.0 && logo_px.y >= 0.0 && logo_px.x < logo_size_px.x && logo_px.y < logo_size_px.y) {
			vec2 logo_uv = logo_px / logo_size_px;
			float regular = texture(logo_texture, logo_uv).a;
			float bold = texture(logo_bold_texture, logo_uv).a;
			// Which banner cell this pixel belongs to, for the per-cell dissolve mask.
			vec2 logo_cell = floor(logo_px / cell_px);
			float mask = texture(logo_mask, (logo_cell + vec2(0.5)) / logo_cell_count).r;
			swirl *= 1.0 - mask * logo_fade;
			float banner = max(regular, bold) * logo_fade;
			// Keep the original reveal transition, then add a restrained spatial shimmer so the
			// theme-colored wordmark continues to breathe instead of becoming a static flat mark.
			float logo_shimmer = 0.94 + 0.06 * sin(elapsed_ms * 0.0025 + logo_px.x * 0.015 + logo_px.y * 0.02);
			vec3 logo_ink = clamp(mix(ink_color.rgb, logo_color.rgb, logo_fade) * logo_shimmer, 0.0, 1.0);
			wordmark = vec4(logo_ink * banner, banner);
		}
	}
	return swirl + wordmark * (1.0 - swirl.a);
}

void fragment() {
	// The control's modulate alpha stays the run's fade in/out: below it blends back to the bare screen.
	float fade = COLOR.a;
	vec3 screen = texture(screen_texture, SCREEN_UV).rgb;

	// Barrel curvature eases in over the first three seconds of the run.
	float curvature = ease_out_quad(min(elapsed_ms / CURVATURE_DURATION_MS, 1.0));
	vec2 curved = UV * 2.0 - 1.0;
	curved *= 1.0 + 0.1 * curvature;
	curved *= 1.0 - 0.085 * curvature + 0.05 * curvature * pow(abs(curved.yx), vec2(2.0));
	curved = curved * 0.5 + 0.5;

	// Premultiplied wall ink at this pixel: rgb is colour * coverage, a is the coverage itself.
	// Only the tube inside the curved frame carries any ink at all.
	vec4 vortex = vec4(0.0);
	if (curved.x >= 0.0 && curved.x <= 1.0 && curved.y >= 0.0 && curved.y <= 1.0) {
		// RGB chroma split, decaying over the first second like a CRT warming up.
		float decay = 0.005 * exp(-elapsed_ms / 750.0);
		vec2 center_px = curved * screen_px;
		vec2 chroma_px = vec2(decay * screen_px.x, 0.0);
		vec4 center_ink = vortex_ink(center_px);
		vortex = vec4(
			vortex_ink(center_px + chroma_px).r,
			center_ink.g,
			vortex_ink(center_px - chroma_px).b,
			center_ink.a);

		// Moving scanlines travel with the wall, they never touch the interface behind it.
		float scanline = max(0.0, sin((curved.y + elapsed_ms * SCANLINE_SPEED) * screen_px.y)) * 0.5;
		vortex *= 1.0 - scanline * scanline_opacity;
	}

	// The wall is painted over the live interface, and everything it does not cover is left byte for
	// byte as it was: no dimming, no field tint, no vignette. The characters themselves stay opaque.
	vec3 ink = clamp(vortex.rgb / max(vortex.a, 0.001), 0.0, 1.0);
	vec3 treated = mix(screen, ink, clamp(vortex.a, 0.0, 1.0));
	COLOR = vec4(mix(screen, treated, fade), 1.0);
}
