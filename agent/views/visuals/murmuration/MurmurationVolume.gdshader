shader_type canvas_item;
render_mode unshaded, blend_add;

#define SUN_VIEW
#include "res://agent/views/visuals/murmuration/MurmurationField.gdshaderinc"

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float fog = max(0.0, 1.0 - dot(p, p));
	COLOR = vec4(layers.rgb, layers.a * fog * fog);
}
