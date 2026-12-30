shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

varying float opacity;

void vertex() {
	opacity = COLOR.a;
}

void fragment() {
	// The viewport supplies premultiplied ink. Fade color and coverage together.
	COLOR = texture(TEXTURE, UV) * opacity;
}
