shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://agent/views/visuals/aurora_fjord/FjordCommon.gdshaderinc"

void fragment() {
	// R is the value noise field, GB place stars and A offsets snowflakes.
	vec2 p = floor((UV - 0.25) / SCREEN_PIXEL_SIZE);
	COLOR = vec4(hash(p), hash(p + 9.0), hash(p - 7.0), hash(p + 87.0));
}
