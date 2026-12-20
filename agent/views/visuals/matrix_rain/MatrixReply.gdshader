shader_type canvas_item;
render_mode unshaded;
#include "res://agent/views/visuals/matrix_rain/MatrixPaper.gdshaderinc"

void fragment() {
	COLOR.a *= ink_space(SCREEN_UV, SCREEN_PIXEL_SIZE);
}
