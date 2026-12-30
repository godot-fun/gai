// Sample before painting the effect, or capture the UI first with BackBufferCopy.
// The returned alpha is the fraction of the UI to preserve.
uniform sampler2D ui : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform vec4 paper : source_color;

float visual_peak(vec3 v) {
	return max(v.r, max(v.g, v.b));
}

vec4 protected_ui(vec2 uv) {
	vec4 original = textureLod(ui, uv, 0.0);
	float contrast = visual_peak(abs(original.rgb - paper.rgb));
	// Preserve colored syntax and solid glyph interiors even away from an edge.
	float ink = smoothstep(0.035, 0.12, contrast);
	float panel = smoothstep(0.006, 0.062, contrast);

	// Local contrast protects antialiasing and gaps between strokes. The wider
	// sample eases the artwork back in around text runs rather than each glyph.
	vec3 near_ink = textureLod(ui, uv, 2.0).rgb;
	vec3 line = textureLod(ui, uv, 3.4).rgb;
	vec3 region = textureLod(ui, uv, 4.6).rgb;
	float edge = smoothstep(0.012, 0.095, visual_peak(abs(original.rgb - near_ink)));
	float text = smoothstep(0.005, 0.11, visual_peak(abs(original.rgb - line)));
	float surround = smoothstep(0.003, 0.085, visual_peak(abs(original.rgb - region)));
	float art = mix(0.95, 0.40, panel) * (1.0 - max(ink, edge));
	art *= (1.0 - 0.78 * text) * (1.0 - 0.74 * surround);
	return vec4(original.rgb, original.a * (1.0 - art));
}
