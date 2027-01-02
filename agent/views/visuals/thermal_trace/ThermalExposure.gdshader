shader_type canvas_item;
render_mode blend_disabled;

// Each of four pixels meters one quadrant. A linear fetch at the center
// yields the screen average, without reading the field back to the CPU.
uniform sampler2D field_tex : repeat_disable, filter_nearest;

void fragment() {
	vec2 sum = vec2(0.0);
	for (int y = 0; y < 10; y++) {
		for (int x = 0; x < 16; x++) {
			vec2 sample_uv = UV - 0.25 + (vec2(float(x), float(y)) + 0.5) / vec2(32.0, 20.0);
			sum += texture(field_tex, sample_uv).rb;
		}
	}
	COLOR = vec4(sum / 160.0, 0.0, 1.0);
}
