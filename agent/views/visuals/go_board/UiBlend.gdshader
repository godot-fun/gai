shader_type canvas_item;
render_mode unshaded;

// The board's first child captured the UI before any of the artwork was drawn.
uniform sampler2D ui : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform vec4 paper : source_color;

float peak(vec3 v) {
	return max(v.r, max(v.g, v.b));
}

void fragment() {
	vec4 original = textureLod(ui, SCREEN_UV, 0.0);
	float contrast = peak(abs(original.rgb - paper.rgb));
	// Preserve colored syntax and solid glyph interiors even away from an edge.
	float ink = smoothstep(0.035, 0.12, contrast);
	float panel = smoothstep(0.006, 0.062, contrast);

	// Local contrast protects antialiasing and gaps between strokes. The wider
	// sample eases the artwork back in around text runs rather than each glyph.
	vec3 near_ink = textureLod(ui, SCREEN_UV, 2.0).rgb;
	vec3 line = textureLod(ui, SCREEN_UV, 3.4).rgb;
	vec3 region = textureLod(ui, SCREEN_UV, 4.6).rgb;
	float edge = smoothstep(0.012, 0.095, peak(abs(original.rgb - near_ink)));
	float text = smoothstep(0.005, 0.11, peak(abs(original.rgb - line)));
	float surround = smoothstep(0.003, 0.085, peak(abs(original.rgb - region)));
	float art = mix(0.95, 0.40, panel) * (1.0 - max(ink, edge));
	art *= (1.0 - 0.78 * text) * (1.0 - 0.74 * surround);

	// Only the art beneath this pass fades. Fading the mask too would flash
	// the board over letters halfway through the transition.
	COLOR = vec4(original.rgb, original.a * (1.0 - art));
}
