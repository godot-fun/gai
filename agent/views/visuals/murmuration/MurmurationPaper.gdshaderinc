uniform sampler2D page : hint_screen_texture, filter_linear_mipmap, repeat_disable;

// A shared copy from before the first bird. Protect individual strokes and
// leave breathing room around lines of text, even on a coloured code block.
// The atlas and its light share the same mask, so a glow cannot refill a glyph.
float clearance(vec2 uv) {
	vec3 pixel = textureLod(page, uv, 0.0).rgb;
	vec3 glyph = textureLod(page, uv, 2.24).rgb;
	vec3 line = textureLod(page, uv, 5.05).rgb;
	vec3 contrast = max(abs(pixel - glyph), abs(pixel - line) * 1.24);
	float edge = max(contrast.r, max(contrast.g, contrast.b));
	return 1.0 - smoothstep(0.011, 0.135, edge);
}
