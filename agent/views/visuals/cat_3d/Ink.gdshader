shader_type spatial;
render_mode unshaded, cull_front;

uniform vec3 ink_color : source_color;
varying float sun;
uniform bool tail = false;

#include "Tail.gdshaderinc"

#include "Paw.gdshaderinc"

#include "Cheeks.gdshaderinc"

#include "Arm.gdshaderinc"

void vertex() {
	if (wrist.y < 0.0) {
		bend_arm(VERTEX, NORMAL);
	}
	if (cheek_fur) {
		shape_cheeks(VERTEX);
	}
	if (soft_pad) {
		compress_pad(VERTEX, MODEL_MATRIX);
	}
	if (tail) {
		curve_tail(VERTEX, NORMAL);
	}
	vec3 n = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
	sun = smoothstep(-0.52, 0.72, dot(n.xy, vec2(-0.48, 0.78)));
	float width = mix(1.19, 0.71, sun);
	POSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0) + vec4(n * width * mix(0.036, 0.022, smoothstep(380.0, 850.0, VIEWPORT_SIZE.y)), 0.0));
}

void fragment() {
	ALBEDO = mix(ink_color * 0.92, ink_color * 1.28 + vec3(0.038, 0.012, 0.003), sun);
}
