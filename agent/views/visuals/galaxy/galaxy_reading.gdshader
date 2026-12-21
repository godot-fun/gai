shader_type canvas_item;
render_mode unshaded, blend_mix;

// This copy predates the star field. Compare only local contrast, so the
// effect retains full exposure on a blank page in either theme.
uniform sampler2D page : hint_screen_texture, filter_linear_mipmap, repeat_disable;

void fragment() {
	vec3 original = textureLod(page, SCREEN_UV, 0.0).rgb;
	vec3 detail = abs(original - textureLod(page, SCREEN_UV, 1.45).rgb);
	vec3 line = abs(original - textureLod(page, SCREEN_UV, 4.3).rgb);
	float edge = max(detail.r, max(detail.g, detail.b));
	float area = max(line.r, max(line.g, line.b));
	float keep = 0.37 * smoothstep(0.006, 0.136, area) + 0.43 * smoothstep(0.012, 0.16, edge);
	keep += 0.2 * smoothstep(0.13, 0.31, max(edge, area));
	COLOR = vec4(original, keep);
}
