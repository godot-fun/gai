shader_type canvas_item;
render_mode unshaded;

// Protect the existing chat glyphs and their immediate edges in either theme.
// Sampling here, after the tree has been composited, keeps the halo off the text too.
uniform sampler2D behind : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform bool night = true;

float ink(vec2 uv) {
	vec3 page = textureLod(behind, uv, 0.0).rgb;
	vec3 contrast = night ? page : 1.0 - page;
	return max(contrast.r, max(contrast.g, contrast.b));
}

void fragment() {
	vec4 paint = COLOR;
	if (paint.a > 0.01) {
		vec2 step_px = SCREEN_PIXEL_SIZE * 1.42;
		float center = ink(SCREEN_UV);
		float neighbors = max(max(ink(SCREEN_UV + step_px), ink(SCREEN_UV - step_px)),
				max(ink(SCREEN_UV + vec2(step_px.x, -step_px.y)), ink(SCREEN_UV + vec2(-step_px.x, step_px.y))));
		float text = smoothstep(0.22, 0.53, max(center, neighbors * 0.79));
		vec3 nearby = textureLod(behind, SCREEN_UV, 3.0).rgb;
		vec3 ground = textureLod(behind, SCREEN_UV, 5.5).rgb;
		float density = smoothstep(0.035, 0.161, length(nearby - ground));
		paint.a *= (1.0 - 0.98 * text) * (1.0 - 0.70 * density);
	}
	COLOR = paint;
}
