shader_type canvas_item;
// One quad per rain column: the CPU only moves the quad with its falling head, while this shader
// draws the trail glyphs, their per-row fade, the white head, and the tool highlight from the
// shared glyph atlas built by GlyphAtlas. Premultiplied output lets one material switch per theme:
// alpha 0 adds light on the dark chat (classic additive matrix glow), alpha > 0 composites ink
// normally on a light surface.
render_mode unshaded, blend_premul_alpha;

uniform sampler2D glyph_atlas : filter_linear_mipmap, repeat_disable;
uniform float atlas_grid = 16.0;
uniform float column_width = 22.0;
uniform float flicker_time = 0.0;
uniform float energy : hint_range(0.0, 2.0) = 0.0;
uniform float light_mode : hint_range(0.0, 1.0) = 0.0;
uniform float intensity = 1.0;

// Matches the CPU original: a failed tool column shakes its glyphs 2.5 px sideways.
const float JITTER_PIXELS = 2.5;
// Original glyph clock: every 0.055 s ticks once, and each cell refreshes on its own 1/2..1/5
// divider, so a cell changes 3.6-9 times per second.
const float GLYPH_TICK_SECONDS = 0.055;

varying flat float column_cells;
varying flat float column_highlight;
varying flat float column_seed;
varying flat float column_state;

float random(vec2 st) {
	return fract(sin(dot(st, vec2(12.9898, 78.233))) * 43758.5453123);
}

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
	// Cell 0 is the falling head; older glyphs trail upward inside the same quad.
	float cell = floor(UV.y * column_cells);
	float head = 1.0 - step(1.0, cell);
	float fade = 1.0 - cell / max(column_cells, 1.0);
	fade *= fade;

	// Every glyph refreshes, each cell on its own divider of the shared 18 Hz clock, so the whole
	// trail shimmers like the original instead of freezing between a few mutating cells.
	float tick = floor(flicker_time / GLYPH_TICK_SECONDS);
	float divisor = 2.0 + floor(random(vec2(cell, column_seed)) * 4.0);
	float mutate_tick = mod(floor(tick / divisor), 256.0);
	float char_index = floor(hash21(vec2(cell, mutate_tick + column_seed * 64.0)) * atlas_grid * atlas_grid);
	vec2 atlas_cell = vec2(mod(char_index, atlas_grid), floor(char_index / atlas_grid));

	float jitter = column_state > 2.5 ? sin(flicker_time * 36.0 + cell) * JITTER_PIXELS * column_highlight / column_width : 0.0;
	vec2 cell_uv = vec2(UV.x + jitter, fract(UV.y * column_cells));
	float glyph = texture(glyph_atlas, (atlas_cell + cell_uv) / atlas_grid).a;
	float ink = smoothstep(0.04, 0.42, glyph);

	float alpha = (0.08 + fade * 0.42) * (1.0 + energy * 0.32);
	alpha = min(1.0, alpha + column_highlight * (0.18 + fade * 0.58));
	alpha = mix(alpha, 0.62 + column_highlight * 0.35, head);

	vec3 tint = COLOR.rgb;
	vec3 head_tint = mix(tint, vec3(1.0), 0.72 * (1.0 - light_mode));
	vec3 color = mix(tint, head_tint, head);
	float strength = clamp(ink * alpha * intensity, 0.0, 1.0);
	float out_alpha = strength * light_mode;
	COLOR = vec4(mix(color * strength, color * out_alpha, light_mode), out_alpha);
}
