shader_type canvas_item;
render_mode unshaded;

// Local contrast controls opacity only. The overlay never moves or outputs page
// pixels. The light passes and any saved effect textures contain only the sky.
uniform sampler2D page : hint_screen_texture, repeat_disable, filter_linear_mipmap;

float contrast(vec3 a, vec3 b) {
	vec3 delta = abs(a - b);
	return max(delta.x, max(delta.y, delta.z));
}

void fragment() {
	if (COLOR.a > 0.015) {
		vec2 tap = SCREEN_PIXEL_SIZE * vec2(2.7, 1.6);
		vec2 other = vec2(tap.x, -tap.y);
		vec3 pixel = textureLod(page, SCREEN_UV, 0.0).rgb;
		vec3 a = textureLod(page, SCREEN_UV + tap, 1.75).rgb;
		vec3 b = textureLod(page, SCREEN_UV - tap, 1.75).rgb;
		vec3 c = textureLod(page, SCREEN_UV + other, 1.75).rgb;
		vec3 d = textureLod(page, SCREEN_UV - other, 1.75).rgb;
		vec3 lo = min(min(a, b), min(c, d));
		vec3 hi = max(max(a, b), max(c, d));
		float detail = max(contrast(lo, hi), contrast(pixel, (lo + hi) * 0.5));
		float clear = 1.0 / (1.0 + 150.0 * detail * detail);
		COLOR.a *= 0.07 + 0.93 * clear;
	}
}
