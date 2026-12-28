shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

// Orthographic view from the key light. Pack height across two channels to
// resolve the fine gaps between stacked vanes in a standard 8-bit viewport.
#include "res://agent/views/visuals/murmuration/MurmurationRig.gdshaderinc"

uniform vec4 stroke;
uniform vec4 left_wing;
uniform vec4 right_wing;

varying float height;

void vertex() {
	vec3 p = VERTEX;
	vec3 n = NORMAL;
	pose_swift(p, n, UV, int(round(UV2.x)), UV2.y, stroke, left_wing, right_wing);
	VERTEX = p;
	height = (MODEL_MATRIX * vec4(p, 1.0)).z;
}

void fragment() {
	float value = (0.5 + height / 2.64) * 255.0;
	ALBEDO = vec3(floor(value) / 255.0, fract(value), 0.0);
}
