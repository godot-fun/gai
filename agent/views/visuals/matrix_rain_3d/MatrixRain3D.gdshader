shader_type canvas_item;
// Premultiplied output lets one material switch per theme: alpha 0 adds light on dark chat
// (the source's AdditiveBlending), alpha > 0 composites ink normally on a light background.
render_mode unshaded, blend_premul_alpha;

uniform sampler2D glyph_atlas : filter_linear_mipmap, repeat_disable;
uniform float atlas_grid = 16.0;
uniform float column_tiles = 40.0;
uniform float scroll_time = 0.0;
uniform float flicker_time = 0.0;
uniform float content_energy : hint_range(0.0, 1.0) = 0.0;
uniform float glow_strength = 0.75;
uniform float light_mode : hint_range(0.0, 1.0) = 0.0;
uniform float intensity = 1.0;

const float STREAM_PERIOD = 64.0;
const float GLYPH_LOD_GLOW = 2.5;

varying flat float column_speed;
varying flat float column_offset;
varying flat float column_highlight;
varying flat float column_seed;

float random(vec2 st) {
	return fract(sin(dot(st, vec2(12.9898, 78.233))) * 43758.5453123);
}

void vertex() {
	column_speed = INSTANCE_CUSTOM.x;
	column_offset = INSTANCE_CUSTOM.y;
	column_highlight = INSTANCE_CUSTOM.z;
	column_seed = INSTANCE_CUSTOM.w;
}

void fragment() {
	vec3 tint = COLOR.rgb;
	float fade = COLOR.a;
	// v grows upward along the column like three.js PlaneGeometry uv.y; content scrolls downward.
	float v = 1.0 - UV.y;
	float global_y = v * column_tiles + scroll_time * 5.0 * column_speed + column_offset;
	float cell_id = floor(global_y);

	// Integer streams: the lowest cell of each group is the falling head, older glyphs trail above.
	// Faster near columns (higher column_speed) stretch a longer trail for the outer green curtain.
	float trail_length = mix(18.0, 34.0, column_seed) + column_speed * 14.0 + column_highlight * 8.0;
	float from_head = mod(cell_id, STREAM_PERIOD);
	if (from_head >= trail_length) {
		discard;
	}
	float trail_share = from_head / trail_length;
	float trail = pow(1.0 - trail_share, 1.3);
	float head = 1.0 - step(1.0, from_head);

	// A few glyphs mutate in place, the rest stay put while their cell scrolls.
	float mutate_rate = 2.0 + random(vec2(cell_id, column_offset)) * 6.0;
	float mutate_tick = random(vec2(cell_id, 7.0 + column_seed)) < 0.18 ? floor(flicker_time * mutate_rate) : 0.0;
	float char_index = floor(random(vec2(cell_id + mutate_tick * 13.0, column_offset)) * atlas_grid * atlas_grid);
	vec2 atlas_cell = vec2(mod(char_index, atlas_grid), floor(char_index / atlas_grid));
	vec2 cell_uv = vec2(UV.x, 1.0 - fract(global_y));
	vec2 atlas_uv = (atlas_cell + cell_uv) / atlas_grid;
	float glyph = texture(glyph_atlas, atlas_uv).a;
	float halo = textureLod(glyph_atlas, atlas_uv, GLYPH_LOD_GLOW).a;

	float flicker = random(vec2(cell_id, floor(flicker_time * 12.0) + column_seed));
	float brightness = mix(0.6 + flicker * 0.5, 2.2 + flicker, head);
	brightness *= 1.0 + content_energy * 0.45 + column_highlight * 0.6;
	float end_fade = smoothstep(0.0, 0.08, v) * smoothstep(1.0, 0.92, v);
	float strength = fade * end_fade * mix(trail, 1.0, head) * intensity;

	vec3 head_tint = mix(tint, vec3(1.0), 0.72 * (1.0 - light_mode));
	vec3 color = mix(tint, head_tint, head);
	float ink = smoothstep(0.12, 0.6, glyph);
	float glow = halo * glow_strength * mix(1.0, 0.35, light_mode);
	float energy = (ink + glow * (1.0 - ink)) * brightness * strength;
	float alpha = clamp(energy, 0.0, 1.0) * light_mode;
	vec3 premultiplied = mix(color * energy, color * alpha, light_mode);
	COLOR = vec4(premultiplied, alpha);
}
