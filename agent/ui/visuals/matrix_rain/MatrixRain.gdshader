shader_type canvas_item;
// One quad per rain column: the CPU only moves the quad with its falling head, while this shader
// draws the trail glyphs, their per-row fade, the white head, and the tool highlight from the
// shared glyph atlas built by GlyphAtlas. Normal alpha compositing keeps the glyph exactly the
// tinted-text colour the CPU original drew; additive or premultiplied output would wash the green
// out into a pale haze, because the mip-filtered glyph fringes would all add light.
render_mode unshaded;

uniform sampler2D glyph_atlas : filter_linear, repeat_disable;
uniform float atlas_grid = 16.0;
uniform float column_width = 22.0;
uniform float flicker_time = 0.0;
uniform float energy : hint_range(0.0, 2.0) = 0.0;
uniform float light_mode : hint_range(0.0, 1.0) = 0.0;

// Matches the CPU original: a failed tool column shakes its glyphs 2.5 px sideways.
const float JITTER_PIXELS = 2.5;
// Original glyph clock: every 0.055 s ticks once, and each cell refreshes on its own 1/2..1/5
// divider, so a cell changes 3.6-9 times per second.
const float GLYPH_TICK_SECONDS = 0.055;
// Pixel height of one trail cell, matching the CPU's 18-21 px step. Columns are narrower than a
// cell is tall, so the horizontal sample shrinks by that ratio and the glyph keeps its shape.
const float CELL_HEIGHT_PIXELS = 19.5;

varying flat float column_cells;
varying flat float column_highlight;
varying flat float column_seed;
varying flat float column_state;

// Hash without sine: the character pick feeds it a tick counter, and sin() loses too much
// precision on large arguments to stay well distributed.
float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	column_cells = INSTANCE_CUSTOM.x;
	column_highlight = INSTANCE_CUSTOM.y;
	column_seed = INSTANCE_CUSTOM.z;
	column_state = INSTANCE_CUSTOM.w;
}

void fragment() {
	// The quad's bottom edge is the falling head (UV.y 1); older glyphs trail upward inside it.
	// Rows count up from the head, so cell 0 is the leading glyph and the alpha ramp brightens
	// toward it, exactly like the CPU original's row 0.
	float row_position = (1.0 - UV.y) * column_cells;
	float cell = floor(row_position);
	float head = 1.0 - step(1.0, cell);
	float fade = 1.0 - cell / max(column_cells, 1.0);
	fade *= fade;

	// Every glyph refreshes, each cell on its own divider of the shared 18 Hz clock, so the whole
	// trail shimmers like the original instead of freezing between a few mutating cells.
	float tick = floor(flicker_time / GLYPH_TICK_SECONDS);
	float divisor = 2.0 + floor(hash21(vec2(cell, column_seed)) * 4.0);
	float mutate_tick = mod(floor(tick / divisor), 256.0);
	float char_index = floor(hash21(vec2(cell, mutate_tick + column_seed * 64.0)) * atlas_grid * atlas_grid);
	vec2 atlas_cell = vec2(mod(char_index, atlas_grid), floor(char_index / atlas_grid));

	float jitter = column_state > 2.5 ? sin(flicker_time * 36.0 + cell) * JITTER_PIXELS * column_highlight / column_width : 0.0;
	// Columns are narrower than one cell is tall, so the cell samples a proportional band of the
	// atlas *horizontally*; without it the glyph would be squeezed sideways into a tall sliver.
	float glyph_span = clamp(column_width / CELL_HEIGHT_PIXELS, 0.45, 1.0);
	// 1 - fract() keeps the glyph upright: the atlas cell runs top-down, the trail row bottom-up.
	vec2 cell_uv = vec2(0.5 + (UV.x + jitter - 0.5) * glyph_span, 1.0 - fract(row_position));
	// The sampler has no mipmaps on purpose: the cell UV wraps once per row, and a level-of-detail
	// guess would blur whole glyphs at those seams.
	float glyph = texture(glyph_atlas, (atlas_cell + cell_uv) / atlas_grid).a;
	// The atlas is drawn slightly smaller than it was rasterized, so filtering spreads each stroke
	// over a soft fringe. Re-tighten it, or the rain fades into a pale haze instead of tinted text.
	float ink = smoothstep(0.12, 0.55, glyph);

	float alpha = (0.08 + fade * 0.42) * (1.0 + energy * 0.32);
	alpha = min(1.0, alpha + column_highlight * (0.18 + fade * 0.58));
	alpha = mix(alpha, 0.62 + column_highlight * 0.35, head);

	// The leading glyph is plain white on dark chats like the CPU original; a white head would
	// vanish on a light chat, so there it keeps the column tint.
	vec3 tint = COLOR.rgb;
	vec3 head_tint = mix(vec3(1.0), tint, light_mode);
	vec3 color = mix(tint, head_tint, head);
	COLOR = vec4(color, clamp(ink * alpha, 0.0, 1.0));
}
