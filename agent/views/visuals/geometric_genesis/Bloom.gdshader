shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform sampler2D plane : hint_screen_texture, repeat_disable, filter_linear_mipmap;

// Accumulate local highlights on the transparent ink sheet. Composite.gdshader
// then protects the interface below both the strokes and their light.
void fragment() {
	vec4 raw = textureLod(plane, SCREEN_UV, 0.0);
	vec3 mid = textureLod(plane, SCREEN_UV, 2.25).rgb;
	vec3 wide = textureLod(plane, SCREEN_UV, 4.25).rgb;
	vec3 outer = textureLod(plane, SCREEN_UV, 5.85).rgb;
	vec3 mist = 0.28*mid*mid + 0.42*wide*wide + 0.46*outer*outer;
	vec3 light = mist * (1.0 - 0.76*raw.a);
	float alpha = max(light.r, max(light.g, light.b));
	COLOR = vec4(raw.rgb + light * (1.0 - raw.rgb), raw.a + alpha * (1.0 - raw.a));
}
