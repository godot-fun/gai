shader_type canvas_item;
render_mode unshaded;

uniform vec2 resolution = vec2(1920.0, 1080.0);
uniform float elapsed = 0.0;
uniform float event_energy : hint_range(0.0, 2.0) = 0.0;
uniform float completion_fade : hint_range(0.0, 1.0) = 1.0;
uniform vec4 ink_color : source_color = vec4(1.0);
uniform float light_mode : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D glyph_atlas : filter_nearest, repeat_disable;
uniform sampler2D text_map : filter_nearest, repeat_disable;
uniform vec2 atlas_size = vec2(384.0, 448.0);
uniform vec2 atlas_cell_size = vec2(24.0, 28.0);
uniform float grid_columns = 1.0;
uniform float text_length = 1.0;

const float PI2 = 6.28318530718;
const float RING_SPACING = 13.0;
const float RING_SIGMA = 1.9;
const float WAVE_LENGTH = 36.0;
const float WAVE_PERIOD = 6.0;

float hash21(vec2 point) {
	return fract(sin(dot(point, vec2(127.1, 311.7))) * 43758.5453123);
}

float glyph_alpha(vec2 point, float index) {
	vec2 atlas_cell = vec2(mod(index, 16.0), floor(index / 16.0));
	// Stay a pixel inside the cell so the nearest sample cannot snap to the neighbor glyph.
	vec2 atlas_pixel = (atlas_cell + vec2(0.5)) * atlas_cell_size + (point - vec2(0.5)) * (atlas_cell_size - vec2(1.0));
	return texture(glyph_atlas, (atlas_pixel + vec2(0.5)) / atlas_size).a;
}

void fragment() {
	vec2 pixel = UV * resolution;
	float scale = clamp(min(resolution.x / 120.0, resolution.y / 60.0), 12.0, 18.0) / 16.0;
	vec2 cell_size = vec2(9.6, 20.8) * scale;
	float drift = sin(elapsed * PI2 / 26.0) * 22.0;
	vec2 field_pixel = pixel - vec2(drift, 0.0);
	vec2 cell = floor(field_pixel / cell_size);
	vec2 local = fract(field_pixel / cell_size);
	vec2 grid_size = resolution / cell_size;
	vec2 center = vec2(grid_size.x * 0.5, grid_size.y + 3.0);
	float distance_to_center = length(cell - center);
	float random_value = hash21(cell);

	float ring_distance = abs(mod(distance_to_center - 5.0 + RING_SPACING * 0.5, RING_SPACING) - RING_SPACING * 0.5);
	float ring_value = 0.5 * exp(-0.5 * pow(ring_distance / RING_SIGMA, 2.0));
	float core = 0.95 * exp(-(distance_to_center * distance_to_center) / (2.0 * 5.2 * 5.2));
	float base = floor(pow((core + ring_value) * (0.8 + 0.2 * random_value), 0.9) * 11.0);
	float wave = 2.3 * sin(distance_to_center / WAVE_LENGTH * PI2 - elapsed / WAVE_PERIOD * PI2);
	float shimmer = 0.18 * sin(cell.x * 0.37 + cell.y * 0.53 + elapsed * 1.8 + random_value * PI2);
	float density = clamp(floor(base + wave + shimmer + event_energy * 0.45 + hash21(cell + vec2(41.0, 73.0))), 0.0, 10.0);

	float sequence_index = mod(cell.x + cell.y * max(grid_columns, 1.0), max(text_length, 1.0));
	float map_u = (sequence_index + 0.5) / 512.0;
	float glyph_index = floor(texture(text_map, vec2(map_u, 0.5)).r * 255.0 + 0.5);
	float character_alpha = glyph_alpha(local, glyph_index);
	float density_alpha = smoothstep(0.5, 2.5, density) * mix(0.34, 1.0, density / 10.0);
	float vertical = pixel.y / max(resolution.y, 1.0);
	float vertical_mask = smoothstep(0.0, 0.08, vertical) * (1.0 - smoothstep(0.90, 1.0, vertical));
	float alpha = character_alpha * density_alpha * vertical_mask * (0.52 + event_energy * 0.12) * completion_fade;

	// A faint 26 px dot grid is folded into the same pass, keeping the overlay transparent.
	vec2 dot_local = mod(pixel, vec2(26.0)) - vec2(13.0);
	float dot_distance = length(dot_local);
	float dot = 1.0 - smoothstep(1.0, 1.0 + fwidth(dot_distance) * 1.5, dot_distance);
	float dot_fade = 1.0 - smoothstep(0.55, 1.0, vertical);
	alpha = max(alpha, dot * 0.055 * dot_fade * completion_fade);
	alpha *= mix(1.0, 1.35, light_mode);
	COLOR = vec4(ink_color.rgb, clamp(alpha, 0.0, 1.0));
}
