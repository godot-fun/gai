shader_type spatial;
render_mode unshaded, cull_front;

uniform vec3 ink_color : source_color;
varying float sun;
uniform bool ear_shell = false;
uniform bool tail = false;

#include "Tail.gdshaderinc"

#include "Paw.gdshaderinc"

#include "Cheeks.gdshaderinc"

#include "Arm.gdshaderinc"

void vertex() {
	if (wrist.y < 0.0) {
		bend_arm(VERTEX, NORMAL);
	}
	if (squash != 0.0) {
		shape_chest(VERTEX);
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
	float width = mix(1.25, 0.64, sun);
	if (ear_shell) {
		width *= 1.0 - 0.46 * smoothstep(0.12, 0.43, VERTEX.y);
	}
	if (wrist.y < 0.0) {
		width *= mix(0.44, 1.0, smoothstep(0.07, 0.24, distance(VERTEX, wrist)));
	}
	if (cheek_fur) {
		width *= 1.0 + 0.14 * sin(15.0 * VERTEX.y + 3.0 * VERTEX.x);
	}
	POSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0) + vec4(n * width * mix(0.041, 0.023, smoothstep(380.0, 850.0, VIEWPORT_SIZE.y)), 0.0));
}

void fragment() {
	ALBEDO = mix(ink_color * 0.92, ink_color * 1.28 + vec3(0.038, 0.012, 0.003), sun);
}
