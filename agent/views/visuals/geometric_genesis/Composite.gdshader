shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

uniform sampler2D desktop : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform bool night;
varying float opacity;

void vertex() {
	opacity = COLOR.a;
}

vec3 contrast(vec2 uv, float level) {
	vec4 page = textureLod(desktop, uv, level);
	return night ? page.rgb : max(vec3(0.0), vec3(page.a) - page.rgb);
}

float luminance(vec3 c) {
	return dot(c, vec3(0.25, 0.64, 0.11));
}

void fragment() {
	// Viewport colors are premultiplied. Fade both RGB and coverage, leaving
	// the desktop untouched where there is no ink. Mip levels distinguish
	// individual glyphs, text rows and the flat surfaces behind them.
	vec4 ink = texture(TEXTURE, UV);
	if (ink.a > 0.0) {
		vec3 pixel = contrast(SCREEN_UV, 0.0);
		vec3 fine = max(pixel, contrast(SCREEN_UV, 1.3));
		float glyph = max(fine.r, max(fine.g, fine.b));
		// Use the brighter neighbour on each axis. This keeps the holes
		// inside letters, indentation and spaces between words quiet too.
		vec2 dx = vec2(SCREEN_PIXEL_SIZE.x*6.0, 0.0);
		vec2 dy = vec2(0.0, SCREEN_PIXEL_SIZE.y*3.0);
		float line = luminance(max(contrast(SCREEN_UV - dx, 3.1), contrast(SCREEN_UV + dx, 3.1)));
		float row = luminance(max(contrast(SCREEN_UV - dy, 2.85), contrast(SCREEN_UV + dy, 2.85)));
		float field = luminance(contrast(SCREEN_UV, 4.9));
		float base = min(luminance(pixel), field);
		float words = smoothstep(0.004, 0.067, max(line, row) - base);
		float text = smoothstep(0.007, 0.087, field - base);
		float space = (1.0 - 0.87*words) * (1.0 - 0.62*text);
		ink *= space * (1.0 - smoothstep(0.18, 0.37, glyph));
	}
	COLOR = ink * opacity;
}
