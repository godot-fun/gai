shader_type canvas_item;
render_mode unshaded;

#include "Paper.gdshaderinc"

void fragment() {
	COLOR.a *= 0.90 + 0.10 * grain(floor(FRAGCOORD.xy));
}
