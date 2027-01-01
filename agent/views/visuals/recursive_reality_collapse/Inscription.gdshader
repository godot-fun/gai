shader_type canvas_item;
render_mode unshaded;

#include "Optics.gdshaderinc"

// The letters are drawn over the moving glass, but the mask comes from
// the original desktop, including the control under the pointer.
void fragment() {
	COLOR.a *= free_space(SCREEN_UV * extent, SCREEN_UV, protected_ui(SCREEN_UV));
}
