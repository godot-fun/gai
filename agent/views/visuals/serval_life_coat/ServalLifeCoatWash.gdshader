shader_type canvas_item;
render_mode blend_disabled, unshaded;

// The input is the isolated lattice. No UI pixel enters the glow.
uniform sampler2D light_field : filter_linear, repeat_disable;

void fragment() {
	vec2 step_uv = 2.0 / vec2(textureSize(light_field, 0));
	vec3 wash = vec3(0.0);
	for (int y = -2; y <= 2; y++) {
		for (int x = -2; x <= 2; x++) {
			vec2 d = vec2(float(x), float(y));
			wash += texture(light_field, UV + d * step_uv).rgb * (0.095 * exp(-0.26 * dot(d, d)));
		}
	}
	COLOR = vec4(wash, 1.0);
}
