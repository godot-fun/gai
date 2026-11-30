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
// Unlike the opaque hero, nothing is painted over the screen: the interface is only dimmed and
// lifted toward the hero's navy field, then the vortex light is added on top of it.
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
// hsl(220, 48%, 48%) prompt ink, and the #061434 field the interface is lifted toward.
uniform vec4 ink_color : source_color = vec4(0.2496, 0.4032, 0.7104, 1.0);
uniform vec4 field_color : source_color = vec4(0.0235, 0.0784, 0.2039, 1.0);
uniform float screen_dim : hint_range(0.0, 1.0) = 0.82;
uniform float screen_lift : hint_range(0.0, 1.0) = 0.14;
uniform float glow_gain = 1.8;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.30;
uniform float scanline_opacity : hint_range(0.0, 1.0) = 0.4;

const float CURVATURE_DURATION_MS = 3000.0;
const float SCANLINE_SPEED = 0.0000005;
// The page gradient of the hero, now only tinting the edges behind the curved frame.
const float STAGE_GRADIENT_START = 0.3;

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
			wordmark = vec4(mix(ink_color.rgb, vec3(1.0), logo_fade) * banner, banner);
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

	vec3 glow = vec3(0.0);
	// The curved tube: outside it the frame gives way to the hero's page gradient.
	float frame = 1.0;
	if (curved.x < 0.0 || curved.x > 1.0 || curved.y < 0.0 || curved.y > 1.0) {
		float from_bottom = 1.0 - UV.y;
		float blend = clamp((from_bottom - STAGE_GRADIENT_START) / (1.0 - STAGE_GRADIENT_START), 0.0, 1.0);
		frame = mix(0.55, 0.8, blend);
	} else {
		// RGB chroma split, decaying over the first second like a CRT warming up.
		float decay = 0.005 * exp(-elapsed_ms / 750.0);
		vec2 center_px = curved * screen_px;
		vec2 chroma_px = vec2(decay * screen_px.x, 0.0);
		vec4 center_ink = vortex_ink(center_px);
		glow = vec3(
			vortex_ink(center_px + chroma_px).r,
			center_ink.g,
			vortex_ink(center_px - chroma_px).b);

		// Moving scanlines modulate the glow instead of subtracting from the interface behind it.
		float scanline = max(0.0, sin((curved.y + elapsed_ms * SCANLINE_SPEED) * screen_px.y)) * 0.5;
		glow = mix(glow, glow * (1.0 - scanline), scanline_opacity);
		// exp() soft clip keeps the boosted glow from blowing out.
		glow = vec3(1.0) - exp(-glow * glow_gain);
	}

	// The interface is dimmed and lifted toward the hero's field, then the vortex light is added.
	vec3 treated = screen * screen_dim + field_color.rgb * screen_lift + glow;
	treated *= 1.0 - length(UV - vec2(0.5)) * vignette_strength;
	treated *= frame;
	COLOR = vec4(mix(screen, treated, fade), 1.0);
}
