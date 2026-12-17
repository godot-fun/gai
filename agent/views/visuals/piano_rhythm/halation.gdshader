shader_type canvas_item;
render_mode unshaded, blend_disabled;

// Diffuse only the light produced on the private stage. This pass never
// sees the desktop, so a white paragraph cannot illuminate the animation.
uniform sampler2D score : hint_screen_texture, filter_linear_mipmap, repeat_disable;

float peak(vec3 color) {
	return max(max(color.x, color.y), color.z);
}

void fragment() {
	vec4 source = textureLod(score, SCREEN_UV, 0.0);
	float unit = clamp(log2(0.00078 / SCREEN_PIXEL_SIZE.x), -0.76, 1.22);
	vec3 core = textureLod(score, SCREEN_UV, 2.03 + unit).rgb;
	vec3 mid = textureLod(score, SCREEN_UV, 3.91 + unit).rgb;
	vec3 far = textureLod(score, SCREEN_UV, 5.3 + unit).rgb;
	vec3 light = core * 0.26 * smoothstep(0.16, 0.86, peak(core));
	light += mid * 0.56 * smoothstep(0.064, 0.56, peak(mid));
	light += far * 0.49 * smoothstep(0.037, 0.37, peak(far));
	float hot = peak(light);
	vec3 bloom = light * light / max(0.02, hot);
	float glass = 1.0 - smoothstep(0.09, 0.25, SCREEN_UV.y);
	float amount = (1.0 - 0.76 * glass) * (1.0 - 0.82 * smoothstep(0.14, 0.90, source.a));
	vec3 exposure = source.rgb + (vec3(1.0) - source.rgb) * bloom * amount;
	COLOR = vec4(exposure, source.a + (1.0 - source.a) * amount * hot);
}
