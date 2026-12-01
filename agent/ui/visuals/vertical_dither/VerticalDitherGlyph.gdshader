shader_type canvas_item;
render_mode unshaded;

// Pass 2 of the vertical-bar dither: pixelate the lit slab onto a fixed cell grid and let each
// cell's luminance pick one of the nine vertical bars from the glyph strip. Near-verbatim port of
// the source's `glyphDither` shader.
//
// The source paints this over its own #101014 page; here the bars are the only ink, so everything
// the grid does not cover stays transparent and the cyber field behind it shows through.

uniform sampler2D ray_tex : filter_linear, repeat_disable;
uniform sampler2D glyph_tex : filter_linear, repeat_disable;
uniform vec2 glyph_size = vec2(360.0, 40.0);
uniform vec2 resolution = vec2(1.0, 1.0);
uniform float ink_opacity = 0.3;
uniform vec3 ink = vec3(0.8941176470588236, 0.8941176470588236, 0.9058823529411765);

// Grid origin and density exactly as captured from their scene JSON.
const vec2 GRID_ORIGIN = vec2(0.5225128644939966, 0.5120068610634648);
const float GRID_DENSITY = 0.6780;

void fragment() {
	// The incoming color already carries the CanvasItem modulate chain, which is how the effect
	// fades in and out; keep its alpha instead of painting over it.
	float fade = COLOR.a;

	float aspect = resolution.x / max(resolution.y, 0.0001);
	float aspect_correction = mix(aspect, 1.0 / aspect, 0.5);

	float grid_size = mix(0.05, 0.005, GRID_DENSITY);
	float base_grid = 1.0 / grid_size;
	vec2 cell_size = vec2(1.0 / (base_grid * aspect), 1.0 / base_grid) * aspect_correction;
	vec2 offset_uv = UV - GRID_ORIGIN;
	vec2 cell = floor(offset_uv / cell_size);
	vec2 pixelated_uv = (cell + 0.5) * cell_size + GRID_ORIGIN;

	float luminance = dot(texture(ray_tex, pixelated_uv).rgb, vec3(0.2126, 0.7152, 0.0722));
	float gamma = pow(mix(0.2, 2.2, 1.4000), 2.2);

	float glyph_height = max(glyph_size.y, 1.0);
	float sprite_count = max(1.0, glyph_size.x / glyph_height);
	float scale_factor = grid_size / glyph_height;
	float sprite_index = clamp(floor(luminance * sprite_count * gamma), 0.0, sprite_count - 1.0);
	float inv_count = 1.0 / sprite_count;

	vec2 sprite_size = vec2(glyph_height / aspect, glyph_height) * scale_factor * aspect_correction;
	vec2 local = mod(UV - GRID_ORIGIN, sprite_size) / sprite_size;
	float inset = 0.5 / glyph_height;
	local = clamp(local, vec2(inset), vec2(1.0 - inset));

	vec2 sprite_uv = vec2(sprite_index * inv_count, 0.0) + vec2(local.x * inv_count, local.y);
	float bar = texture(glyph_tex, sprite_uv).r;
	float alpha = smoothstep(0.0, 1.0, bar) * ink_opacity * fade;

	COLOR = vec4(ink, alpha);
}
