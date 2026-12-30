shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;
#include "Valley.gdshaderinc"

void vertex() {
	vec2 xz = from_survey(UV);
	float h = elevation(xz)*lift(UV);
	vec2 ground = landform(xz)+drift(xz,h);
	VERTEX += vec3(ground.x,h,ground.y);
}

void fragment() {
	ALBEDO = COLOR.rgb;
}
