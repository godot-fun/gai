shader_type canvas_item;
render_mode unshaded;

// Protect the existing chat glyphs and their immediate edges in either theme.
// Sampling here, after the tree has been composited, keeps the halo off the text too.
uniform sampler2D behind : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform bool night = true;
uniform vec3 paper : source_color;

float ink(vec2 uv) {
	vec3 page = textureLod(behind, uv, 0.0).rgb;
	vec3 contrast = night ? page : 1.0 - page;
	return max(contrast.r, max(contrast.g, contrast.b));
}

void fragment() {
	vec4 paint = COLOR;
	if (paint.a > 0.01) {
		vec2 step_px = SCREEN_PIXEL_SIZE * 1.27;
		float center = ink(SCREEN_UV);
		float neighbors = max(max(ink(SCREEN_UV + step_px), ink(SCREEN_UV - step_px)),
				max(ink(SCREEN_UV + vec2(step_px.x, -step_px.y)), ink(SCREEN_UV + vec2(-step_px.x, step_px.y))));
		float text = smoothstep(0.19, 0.40, max(center, neighbors * 0.94));
		// Sample the line as well as the glyphs. Softening a strip of moving
		// detail keeps the spaces inside a character as quiet as its outline.
		vec2 along = vec2(SCREEN_PIXEL_SIZE.x * 9.5, 0.0);
		vec3 ground = textureLod(behind, SCREEN_UV, 6.3).rgb;
		vec3 nearby = textureLod(behind, SCREEN_UV, 3.34).rgb;
		vec3 left = textureLod(behind, SCREEN_UV - along, 3.78).rgb;
		vec3 right = textureLod(behind, SCREEN_UV + along, 3.78).rgb;
		vec3 row = mix(nearby, (left + right) * 0.5, 0.47);
		vec3 broad = textureLod(behind, SCREEN_UV, 4.68).rgb;
		vec3 luma = vec3(0.24, 0.62, 0.14) * (night ? 1.0 : -1.0);
		float baseline = min(0.022, dot(ground - paper, luma));
		float strip = smoothstep(0.005, 0.083, dot(row - paper, luma) - baseline);
		float region = smoothstep(0.008, 0.085, dot(broad - paper, luma) - baseline);
		paint.a *= (1.0 - text) * (1.0 - 0.65 * strip) * (1.0 - 0.47 * region);
	}
	COLOR = paint;
}
