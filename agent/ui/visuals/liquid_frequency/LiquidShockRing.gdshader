shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled;

// Expanding energy ring on strong beats and on the burst. A camera-facing quad whose radial profile
// is evaluated in the fragment shader; the pool of eight lives in LiquidFrequencyFx.gd.

uniform float u_prog : hint_range(0.0, 1.0) = 1.0;
uniform float u_str = 0.0;
uniform vec3 u_color = vec3(0.82, 0.9, 1.0);

// Must match LF_HDR_MAX in LiquidStudioEnv.gdshaderinc.
const float LF_HDR_MAX = 3.0;

varying vec2 v_uv;

void vertex() {
	v_uv = UV;
}

void fragment() {
	vec2 p = v_uv * 2.0 - 1.0;
	float r = length(p);
	float radius = 0.12 + (1.0 - pow(1.0 - u_prog, 2.6)) * 0.86;
	float w = 0.0035 + u_prog * 0.016;
	float ring = exp(-pow((r - radius) / w, 2.0));
	float inner = exp(-pow((r - radius * 0.94) / (w * 4.0), 2.0)) * 0.12;
	float fade = pow(1.0 - u_prog, 1.8) * u_str;
	// Drawn over the chat with its own strength as alpha, like the dust: a pure additive ring would
	// contribute no coverage to the transparent overlay and vanish.
	ALBEDO = pow(clamp(u_color / LF_HDR_MAX, vec3(0.0), vec3(1.0)), vec3(1.0 / 2.2));
	ALPHA = clamp((ring * 2.4 + inner) * fade, 0.0, 1.0);
}
