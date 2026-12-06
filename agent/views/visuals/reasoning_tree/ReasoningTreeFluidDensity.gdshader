shader_type canvas_item;
render_mode blend_disabled;

#include "res://agent/views/visuals/simulation/SimulationField.gdshaderinc"

const int PASS_CLEAR = 0;

void fragment() {
	if (reset || pass_kind == PASS_CLEAR) {
		COLOR = vec4(0.0, 0.0, 0.0, 1.0);
	} else {
		float density = 0.0;
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				density += state_offset(UV, vec2(float(x), float(y))).r;
			}
		}
		COLOR = vec4(density / 3.0, 0.0, 0.0, 1.0);
	}
}
