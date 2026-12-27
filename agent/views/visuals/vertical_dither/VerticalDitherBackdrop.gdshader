shader_type canvas_item;
render_mode unshaded;

// Only attenuate ink drawn by the ambient field. The chat beneath stays untouched.
uniform sampler2D ray_tex : filter_linear, repeat_disable;
uniform vec2 shape_origin;
uniform float shape_side = 1.0;
uniform float assembly = 0.0;
varying vec2 shape_uv;

void vertex() {
	shape_uv = (VERTEX - shape_origin) / shape_side;
}

void fragment() {
	if (assembly > 0.0 && all(lessThan(abs(shape_uv - 0.5), vec2(0.5)))) {
		float mask = texture(ray_tex, shape_uv).g;
		COLOR.a *= 1.0 - 0.50 * mask * smoothstep(0.0, 1.0, assembly);
	}
}
