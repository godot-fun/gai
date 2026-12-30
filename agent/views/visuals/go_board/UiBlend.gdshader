shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/visuals/VisualBlend.gdshaderinc"

void fragment() {
	// Only the board beneath this pass fades, so text stays clear during transitions.
	COLOR = protected_ui(SCREEN_UV);
}
