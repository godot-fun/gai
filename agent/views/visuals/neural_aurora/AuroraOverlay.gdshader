shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

uniform sampler2D caption : filter_linear, repeat_disable;
uniform vec2 canvas_size;
uniform vec2 caption_center;
uniform float caption_opacity;
varying flat float fade;

void vertex() {
	fade = COLOR.a;
}

void fragment() {
	COLOR.rgb *= COLOR.a;
	if (caption_opacity > 0.0) {
		vec2 size = vec2(textureSize(caption, 0));
		vec2 delta = UV * canvas_size - floor(caption_center - size * 0.5);
		if (delta.x >= 0.0 && delta.x < size.x && delta.y >= 0.0 && delta.y < size.y) {
			vec4 label = texture(caption, delta / size) * (caption_opacity * fade);
			COLOR = COLOR * (1.0 - label.a) + label;
		}
	}
}
