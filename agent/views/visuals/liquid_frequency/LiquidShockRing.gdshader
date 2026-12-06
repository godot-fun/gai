shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled;

// Expanding energy ring on strong beats and on the burst. A camera-facing quad whose radial profile
// is evaluated in the fragment shader; the pool of eight lives in LiquidShockRings.gd.
//
// A ring that sits behind the sculpture is clipped by the SDF instead of the depth buffer, and the
// ring is drawn `over` the chat with its own strength as alpha — a purely additive ring would
// contribute no coverage to the transparent overlay and vanish.

#include "res://agent/views/visuals/liquid_frequency/LiquidStudioEnv.gdshaderinc"
#include "res://agent/views/visuals/liquid_frequency/LiquidSdf.gdshaderinc"

uniform float u_prog : hint_range(0.0, 1.0) = 1.0;
uniform float u_str = 0.0;
uniform vec3 u_color = vec3(0.82, 0.9, 1.0);

varying vec2 v_uv;
varying vec3 v_world;

void vertex() {
	v_uv = UV;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_uv * 2.0 - 1.0;
	float r = length(p);
	float radius = 0.12 + (1.0 - pow(1.0 - u_prog, 2.6)) * 0.86;
	float w = 0.0035 + u_prog * 0.016;
	float ring = exp(-pow((r - radius) / w, 2.0));
	float inner = exp(-pow((r - radius * 0.94) / (w * 4.0), 2.0)) * 0.12;
	float fade = pow(1.0 - u_prog, 1.8) * u_str;
	if (liquid_occludes(v_world)) {
		discard;
	}
	ALBEDO = pow(clamp(u_color / LF_HDR_MAX, vec3(0.0), vec3(1.0)), vec3(1.0 / 2.2));
	// Drawn over the chat rather than added to it, so the ring is capped well below opaque.
	ALPHA = clamp((ring * 1.5 + inner) * fade * 0.6, 0.0, 1.0);
}
