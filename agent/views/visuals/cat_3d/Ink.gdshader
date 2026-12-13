shader_type spatial;
render_mode unshaded, cull_front;

uniform vec3 ink_color : source_color;
uniform bool tail = false;

#include "Tail.gdshaderinc"

#include "Paw.gdshaderinc"

void vertex() {
	if (soft_pad) {
		compress_pad(VERTEX, MODEL_MATRIX);
	}
	if (tail) {
		curve_tail(VERTEX, NORMAL);
	}
	vec3 n = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
	POSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0) + vec4(n * 0.022, 0.0));
}

void fragment() {
	ALBEDO = ink_color;
}
