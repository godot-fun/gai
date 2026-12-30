shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/visuals/VisualBlend.gdshaderinc"

void fragment() {
	COLOR = protected_ui(SCREEN_UV);
}
