shader_type spatial;
render_mode unshaded, cull_front;

uniform bool tail = false;

#include "Tail.gdshaderinc"

void vertex() {
	if (tail) {
		curve_tail(VERTEX, NORMAL);
	}
	vec3 n = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
	POSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0) + vec4(n * 0.022, 0.0));
}

void fragment() {
	ALBEDO = vec3(0.106, 0.038, 0.039);
}
