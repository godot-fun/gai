shader_type canvas_item;
render_mode blend_premul_alpha, unshaded;

void vertex() {
	COLOR.rgb *= COLOR.a;
}
