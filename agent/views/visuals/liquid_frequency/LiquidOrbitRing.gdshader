shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_never, shadows_disabled;

// Chrome gimbals use the same studio as the liquid and pulse along the tube.

#include "res://agent/views/visuals/liquid_frequency/LiquidStudioEnv.gdshaderinc"
#include "res://agent/views/visuals/liquid_frequency/LiquidState.gdshaderinc"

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
	vec3 n = normalize(v_normal_w);
	vec3 rd = normalize(v_world - CAMERA_POSITION_WORLD);
	if (dot(n, rd) > 0.0) {
		n = -n;
	}
	// Narrow tubes reflect a wide range of directions per screen pixel.
	float blur = min(0.36, 0.02 + 0.34 * length(fwidth(n)));
	vec3 col = lf_chrome(n, rd, blur, 1.0);
	// a pulse of light running around the ring
	float run = fract(v_uv.x - u_time * u_speed + 0.5) - 0.5;
	float pulse = lf_gauss(run, 0.005) * 0.35 + lf_gauss(run, 0.026) + 0.3 * lf_gauss(run + 0.065, 0.087);
	float fresnel = pow(1.0 - clamp(dot(n, -rd), 0.0, 1.0), 2.0);
	float chase = lf_gauss(fract(run + 0.64) - 0.5, 0.012);
	float band = 0.5 + 0.5 * cos(v_uv.x * 18.84956 + u_flow * 0.83);
	col = col * 0.58 + vec3(0.13, 0.57, 1.0) * (0.09 + 0.17 * band + pulse * u_glow * 3.0);
	col += vec3(0.65, 0.87, 1.0) * (0.25 * fresnel + 0.66 * chase * u_glow);
	ALPHA = 0.68 + 0.32 * min(pulse, 1.0);
	// The Compatibility renderer writes unshaded ALBEDO straight into an LDR target, so the linear
	// value is gamma encoded here and decoded again by the grading pass.
	ALBEDO = pow(clamp(col / LF_HDR_MAX, vec3(0.0), vec3(1.0)), vec3(1.0 / 2.2));
}
