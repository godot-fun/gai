shader_type canvas_item;
render_mode unshaded;

uniform sampler2D glyph_atlas : filter_linear, repeat_disable;
uniform vec2 atlas_size = vec2(216.0, 28.0);
uniform vec2 atlas_cell_size = vec2(24.0, 28.0);
uniform vec2 resolution = vec2(1920.0, 1080.0);
uniform vec3 layer_offsets = vec3(0.0);
uniform float elapsed = 0.0;
uniform float activity : hint_range(0.0, 1.0) = 0.0;
uniform float color_energy : hint_range(0.0, 1.0) = 0.18;
uniform float failure_energy : hint_range(0.0, 1.0) = 0.0;
uniform vec4 accent_color : source_color = vec4(0.38, 0.72, 1.0, 1.0);
uniform vec4 base_color : source_color = vec4(0.88, 0.92, 0.96, 1.0);
uniform vec4 error_color : source_color = vec4(1.0, 0.3, 0.3, 1.0);
uniform float light_mode : hint_range(0.0, 1.0) = 0.0;
uniform float presentation_strength : hint_range(0.0, 1.0) = 1.0;

const vec2 CELL_SIZE = vec2(18.0, 22.0);
const float BASE_DENSITY = 0.026;
const vec3 LAYER_WEIGHTS = vec3(0.50, 0.33, 0.17);
const vec3 LAYER_ALPHA = vec3(0.26, 0.52, 0.90);
const float TAU_VALUE = 6.28318530718;

float hash21(vec2 point) {
	return fract(sin(dot(point, vec2(127.1, 311.7))) * 43758.5453123);
}

float star_hash(vec2 source_cell, float layer, float salt) {
	return hash21(source_cell + vec2(layer * 173.3 + salt * 37.1, layer * 91.7 + salt * 53.9));
}

vec3 white_palette(float layer, float value) {
	if (layer < 0.5) {
		if (value < 0.25) return vec3(0.345);
		if (value < 0.50) return vec3(0.424);
		if (value < 0.75) return vec3(0.502);
		return vec3(0.580);
	}
	if (layer < 1.5) {
		if (value < 0.25) return vec3(0.698);
		if (value < 0.50) return vec3(0.737);
		if (value < 0.75) return vec3(0.776);
		return vec3(0.816);
	}
	if (value < 0.20) return vec3(0.933);
	if (value < 0.60) return vec3(1.0);
	if (value < 0.80) return vec3(0.855);
	return vec3(0.894);
}

vec3 color_palette(float layer, float value) {
	if (layer < 0.5) {
		if (value < 0.143) return vec3(0.373, 0.373, 0.529);
		if (value < 0.286) return vec3(0.373, 0.529, 0.686);
		if (value < 0.429) return vec3(0.373, 0.529, 0.843);
		if (value < 0.572) return vec3(0.000, 0.373, 0.529);
		if (value < 0.715) return vec3(0.000, 0.373, 0.686);
		if (value < 0.858) return vec3(0.000, 0.529, 0.686);
		return vec3(0.529, 0.373, 0.373);
	}
	if (layer < 1.5) {
		if (value < 0.111) return vec3(0.373, 0.529, 1.000);
		if (value < 0.222) return vec3(0.373, 0.686, 1.000);
		if (value < 0.333) return vec3(0.529, 0.686, 0.843);
		if (value < 0.444) return vec3(0.529, 0.686, 1.000);
		if (value < 0.555) return vec3(0.529, 0.843, 0.843);
		if (value < 0.666) return vec3(0.373, 0.686, 0.843);
		if (value < 0.777) return vec3(0.686, 0.686, 0.843);
		if (value < 0.888) return vec3(0.843, 0.686, 0.529);
		return vec3(0.843, 0.529, 0.843);
	}
	if (value < 0.111) return vec3(0.529, 0.843, 1.000);
	if (value < 0.222) return vec3(0.686, 0.843, 1.000);
	if (value < 0.333) return vec3(0.686, 1.000, 1.000);
	if (value < 0.444) return vec3(0.529, 1.000, 1.000);
	if (value < 0.555) return vec3(0.373, 1.000, 1.000);
	if (value < 0.666) return vec3(1.000, 0.529, 1.000);
	if (value < 0.777) return vec3(1.000, 0.686, 1.000);
	if (value < 0.888) return vec3(1.000, 1.000, 0.529);
	return vec3(1.000, 0.529, 0.529);
}

float glyph_alpha(vec2 local, float glyph_index) {
	vec2 atlas_pixel = (vec2(glyph_index, 0.0) + local) * atlas_cell_size;
	return texture(glyph_atlas, atlas_pixel / atlas_size).a;
}

void fragment() {
	vec2 pixel = UV * resolution;
	vec2 grid_position = pixel / CELL_SIZE;
	vec2 grid_size = max(floor(resolution / CELL_SIZE), vec2(1.0));
	float total_density = max(BASE_DENSITY, 20.0 / (grid_size.x * grid_size.y));
	float winning_layer = -1.0;
	vec2 winning_source = vec2(0.0);
	vec2 winning_local = vec2(0.0);

	for (int layer_index = 0; layer_index < 3; layer_index++) {
		float layer = float(layer_index);
		float offset = layer_index == 0 ? layer_offsets.x : (layer_index == 1 ? layer_offsets.y : layer_offsets.z);
		vec2 layer_grid = grid_position + vec2(offset, 0.0);
		vec2 source_cell = floor(layer_grid);
		source_cell.x = mod(source_cell.x, 4096.0);
		float weight = layer_index == 0 ? LAYER_WEIGHTS.x : (layer_index == 1 ? LAYER_WEIGHTS.y : LAYER_WEIGHTS.z);
		if (star_hash(source_cell, layer, 0.0) < total_density * weight) {
			winning_layer = layer;
			winning_source = source_cell;
			winning_local = fract(layer_grid);
		}
	}

	if (winning_layer < 0.0) {
		COLOR = vec4(0.0);
	} else {
		float glyph_index = floor(star_hash(winning_source, winning_layer, 1.0) * 9.0);
		float character = glyph_alpha(winning_local, glyph_index);
		float color_epoch = floor(elapsed * 0.15 + star_hash(winning_source, winning_layer, 2.0));
		float color_pick = star_hash(winning_source + vec2(color_epoch * 19.0, 0.0), winning_layer, 3.0);
		float saturation_pick = star_hash(winning_source + vec2(color_epoch * 7.0, 0.0), winning_layer, 4.0);
		vec3 star_color = saturation_pick < color_energy ? color_palette(winning_layer, color_pick) : white_palette(winning_layer, color_pick);
		if (saturation_pick < color_energy) {
			star_color = mix(star_color, accent_color.rgb, 0.22);
		}
		star_color = mix(star_color, base_color.rgb, mix(0.12, 0.42, light_mode));
		float layer_alpha = winning_layer < 0.5 ? LAYER_ALPHA.x : (winning_layer < 1.5 ? LAYER_ALPHA.y : LAYER_ALPHA.z);
		float phase = star_hash(winning_source, winning_layer, 5.0) * TAU_VALUE;
		float twinkle = 0.72 + 0.28 * sin(elapsed * (1.3 + phase / TAU_VALUE * 2.0) + phase);
		float pulse = 0.92 + sin(elapsed * 2.4) * 0.08;
		float alpha = character * layer_alpha * mix(0.78, pulse, activity) * twinkle;
		star_color = mix(star_color, error_color.rgb, failure_energy * (0.25 + winning_layer * 0.175));
		COLOR = vec4(star_color, clamp(alpha * presentation_strength, 0.0, 1.0));
	}
}
