shader_type canvas_item;
render_mode unshaded;

uniform sampler2D glyph_map : filter_nearest, repeat_disable;
uniform sampler2D glyph_atlas : filter_linear, repeat_disable;
uniform vec2 glyph_map_size = vec2(256.0, 256.0);
// Logical pixels, before the atlas supersampling factor.
uniform vec2 atlas_size = vec2(1152.0, 20.0);
uniform vec2 resolution = vec2(1920.0, 1080.0);
uniform vec2 cell_size = vec2(18.0, 20.0);
uniform vec4 crest_color : source_color;
uniform vec4 shadow_color : source_color;
uniform float elapsed = 0.0;
uniform float blend_start = -1.0;
uniform float blend_seconds = 0.5;
uniform float reveal_start = 0.0;
uniform float reveal_seconds = 0.85;
uniform vec4 ink_color : source_color = vec4(1.0, 0.30, 0.40, 1.0);
uniform float ink_alpha : hint_range(0.0, 1.0) = 0.72;

float coverage(vec2 origin, vec2 point) {
	vec2 bounded = clamp(point, vec2(0.25), cell_size - 0.25);
	return texture(glyph_atlas, (origin + bounded) / atlas_size).a;
}

float glyph_coverage(vec2 atlas_cell, vec2 local_pixel, vec2 dx, vec2 dy) {
	vec2 origin = atlas_cell * cell_size;
	return 0.25 * (
		coverage(origin, local_pixel + dx + dy) +
		coverage(origin, local_pixel + dx - dy) +
		coverage(origin, local_pixel - dx + dy) +
		coverage(origin, local_pixel - dx - dy)
	);
}

// Map the screen back to the sheet. Shears preserve area. The derivatives
// along the compressed axes stay positive, so letters never turn inside out.
void fragment() {
	float span = min(960.0, min(resolution.y, resolution.x * 1.15));
	vec2 cloth = (UV - 0.5) * resolution / span;
	float t = elapsed * 0.76;
	cloth.x += 0.026 * sin(7.3 * cloth.y - 0.53 * t);
	float swell = 5.1 * cloth.x - 0.82 * t + 0.45 * sin(2.6 * cloth.x + 0.39 * t);
	cloth.y -= 0.123 * sin(swell) + 0.028 * sin(10.2 * cloth.x + 0.61 * t);
	cloth.x += 0.062 * sin(5.4 * cloth.y + 0.58 * t);

	float fold = 6.8 * cloth.y - 3.2 * cloth.x + 0.78 * t;
	cloth.y += 0.067 * sin(fold) + 0.010 * sin(2.0 * fold);
	float pleat = 6.0 * cloth.x + 3.7 * cloth.y - 0.65 * t;
	cloth.x += 0.051 * sin(pleat);

	// Sample the entire glyph in material coordinates, including its strokes.
	vec2 grid = (cloth * span + 0.5 * resolution) / cell_size;
	vec2 source_cell = floor(grid);
	vec2 local_pixel = fract(grid) * cell_size;
	vec2 sheet_cell = source_cell;
	source_cell.y += floor(source_cell.x / glyph_map_size.x) * 7.0;
	vec2 map_uv = (mod(source_cell, glyph_map_size) + 0.5) / glyph_map_size;
	vec4 slots = floor(texture(glyph_map, map_uv) * 255.0 + 0.5);
	// Filter the 2x atlas along the local axes of the sheet. Differentiate
	// before wrapping into atlas tiles to avoid sampling unrelated letters.
	vec2 dx = dFdx(grid) * cell_size * 0.25;
	vec2 dy = dFdy(grid) * cell_size * 0.25;
	float glyph_alpha = glyph_coverage(slots.rg, local_pixel, dx, dy);
	float age = elapsed - blend_start;
	float entry_age = elapsed - reveal_start;
	// Delays are anchored in the cloth, never screen space. A complete glyph
	// follows one opacity curve even while the silk is stretching.
	if (entry_age < reveal_seconds || age < blend_seconds) {
		vec2 position = (sheet_cell + 0.5) * cell_size / resolution;
		float wave = 0.5 + 0.5 * sin(5.0 * position.x - 3.4 * position.y);
		float delay = clamp(0.64 * position.y + 0.36 * wave, 0.0, 1.0);
		if (age < blend_seconds && any(notEqual(slots.rg, slots.ba))) {
			float old_alpha = glyph_coverage(slots.ba, local_pixel, dx, dy);
			float progress = smoothstep(0.0, 0.68, age / blend_seconds - 0.32 * delay);
			glyph_alpha = mix(old_alpha, glyph_alpha, progress);
		}
		glyph_alpha *= smoothstep(0.0, 0.72, entry_age / reveal_seconds - 0.28 * delay);
	}

	// The same folds that bend the rows determine their shading.
	float face = 0.5 - 0.5 * cos(fold);
	float sheen = pow(max(0.0, sin(fold - 0.4)), 6.0);
	float twist = 0.5 - 0.5 * cos(pleat);
	vec3 tint = mix(shadow_color.rgb, ink_color.rgb, face);
	tint = mix(tint, crest_color.rgb, sheen * (0.30 + 0.45 * twist));
	float alpha = glyph_alpha * (0.16 + 0.30 * face + 0.16 * twist + 0.22 * sheen) * COLOR.a;
	COLOR = vec4(tint, alpha * ink_alpha);
}
