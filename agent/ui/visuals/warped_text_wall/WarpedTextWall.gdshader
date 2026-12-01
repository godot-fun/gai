shader_type canvas_item;
render_mode unshaded;

uniform sampler2D glyph_map : filter_nearest, repeat_disable;
uniform sampler2D glyph_atlas : filter_linear, repeat_disable;
uniform vec2 glyph_map_size = vec2(256.0, 256.0);
uniform vec2 atlas_size = vec2(128.0, 78.0);
uniform vec2 resolution = vec2(1920.0, 1080.0);
uniform vec2 cell_size = vec2(6.0, 13.0);
uniform float grid_origin_x = -2.0;
uniform float elapsed = 0.0;
uniform float activity : hint_range(0.0, 1.0) = 0.3;
uniform vec4 ink_color : source_color = vec4(1.0, 0.30, 0.40, 1.0);
uniform float ink_alpha : hint_range(0.0, 1.0) = 0.72;

const float ATLAS_COLUMNS = 16.0;
const float ATLAS_ROWS = 16.0;

float hash3(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453123) * 2.0 - 1.0;
}

float noise3(vec3 p) {
	vec3 cell = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float x00 = mix(hash3(cell), hash3(cell + vec3(1.0, 0.0, 0.0)), f.x);
	float x10 = mix(hash3(cell + vec3(0.0, 1.0, 0.0)), hash3(cell + vec3(1.0, 1.0, 0.0)), f.x);
	float x01 = mix(hash3(cell + vec3(0.0, 0.0, 1.0)), hash3(cell + vec3(1.0, 0.0, 1.0)), f.x);
	float x11 = mix(hash3(cell + vec3(0.0, 1.0, 1.0)), hash3(cell + vec3(1.0, 1.0, 1.0)), f.x);
	return mix(mix(x00, x10, f.y), mix(x01, x11, f.y), f.z);
}

void fragment() {
	vec2 pixel = UV * resolution;
	vec2 grid_pixel = vec2(pixel.x - grid_origin_x, pixel.y);
	vec2 output_cell = floor(grid_pixel / cell_size);
	vec2 local_pixel = mod(grid_pixel, cell_size);
	vec2 cell_point = vec2(grid_origin_x + output_cell.x * cell_size.x, output_cell.y * cell_size.y);
	float span = max(resolution.x, resolution.y);
	float normalized_y = clamp(cell_point.y / max(resolution.y - cell_size.y, 1.0), 0.0, 1.0);
	float falloff = normalized_y * normalized_y;
	// This is the reference animation verbatim: time moves only the source-sampling field.
	// output_cell and local_pixel remain untouched, so glyphs never move off their screen lattice.
	float swirl = 1.2 + 2.9 * abs(noise3(vec3(cell_point.x / span * 3.0, cell_point.y / span * 3.0 - elapsed * 0.1, elapsed * 0.03)));
	float nx = (cell_point.x / span - 0.5) * swirl * 2.0;
	float ny = (cell_point.y / span - 0.5) * swirl - elapsed * 0.08;
	float depth = elapsed * 0.1;
	vec2 displacement = vec2(
		620.0 * noise3(vec3(nx + 31.7, ny, depth)),
		780.0 * noise3(vec3(nx, ny + 47.3, depth))
	) * falloff;
	vec2 source_point = cell_point + displacement;
	vec2 source_cell = floor(source_point / cell_size);
	vec2 map_uv = (source_cell + vec2(0.5)) / glyph_map_size;
	float glyph_index = floor(texture(glyph_map, map_uv).r * 255.0 + 0.5);
	vec2 atlas_cell = vec2(mod(glyph_index, ATLAS_COLUMNS), floor(glyph_index / ATLAS_COLUMNS));
	vec2 atlas_uv = (atlas_cell * cell_size + local_pixel) / atlas_size;
	float glyph_alpha = texture(glyph_atlas, atlas_uv).a;
	float map_edge = step(0.0, source_cell.x) * step(source_cell.x, glyph_map_size.x - 1.0)
		* step(0.0, source_cell.y) * step(source_cell.y, glyph_map_size.y - 1.0);
	float alpha = glyph_alpha * map_edge;
	COLOR = vec4(ink_color.rgb, alpha * ink_alpha);
}
