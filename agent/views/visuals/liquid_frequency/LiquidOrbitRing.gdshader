shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_never, depth_test_disabled, shadows_disabled;

// The SINGULARITY's chrome orbit rings: the same studio environment as the liquid, plus a pulse of
// light running around the tube. Where a ring passes behind the sculpture it is clipped by the SDF,
// because the liquid cannot write a custom depth in the Compatibility renderer.

#include "res://agent/views/visuals/liquid_frequency/LiquidStudioEnv.gdshaderinc"
#include "res://agent/views/visuals/liquid_frequency/LiquidSdf.gdshaderinc"

uniform float u_glow = 0.0;
uniform float u_speed = 0.35;

varying vec3 v_world;
varying vec3 v_normal_w;
varying vec2 v_uv;

void vertex() {
	vec4 w = MODEL_MATRIX * vec4(VERTEX, 1.0);
	v_world = w.xyz;
	v_normal_w = normalize(mat3(MODEL_MATRIX) * NORMAL);
	v_uv = UV;
}

void fragment() {
	if (liquid_occludes(v_world)) {
		discard;
	}
	vec3 n = normalize(v_normal_w);
	vec3 rd = normalize(v_world - CAMERA_POSITION_WORLD);
	if (dot(n, rd) > 0.0) {
		n = -n;
	}
	vec3 col = lf_chrome(n, rd, 0.03, 1.0);
	// a pulse of light running around the ring
	float run = fract(v_uv.x - u_time * u_speed);
	float pulse = pow(smoothstep(0.75, 1.0, run), 6.0);
	col += mix(vec3(0.75, 0.86, 1.0), u_accent, 0.4) * pulse * u_glow * 6.0;
	// The Compatibility renderer writes unshaded ALBEDO straight into an LDR target, so the linear
	// value is gamma encoded here and decoded again by the grading pass.
	ALBEDO = pow(clamp(col / LF_HDR_MAX, vec3(0.0), vec3(1.0)), vec3(1.0 / 2.2));
}
