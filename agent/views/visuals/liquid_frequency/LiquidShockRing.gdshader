shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// Expanding energy ring on strong beats and on the burst. A camera-facing quad whose radial profile
// is evaluated in the fragment shader; the pool of eight lives in LiquidShockRings.gd.

#include "res://agent/views/visuals/liquid_frequency/LiquidStudioEnv.gdshaderinc"
#include "res://agent/views/visuals/liquid_frequency/LiquidState.gdshaderinc"

uniform float u_prog : hint_range(0.0, 1.0) = 1.0;
uniform float u_str = 0.0;
uniform vec3 u_color = vec3(0.82, 0.9, 1.0);

varying vec2 v_uv;

void vertex() {
	v_uv = UV;
}

void fragment() {
	vec2 p = v_uv * 2.0 - 1.0;
	float r = length(p);
	float radius = 0.12 + (1.0 - pow(1.0 - u_prog, 2.6)) * 0.86;
	float w = 0.0035 + u_prog * 0.016;
	float width = max(w * 0.73, fwidth(r) * 0.8);
	float ring = lf_gauss(r - radius, width);
	ring += 0.32 * lf_gauss(r - radius + w * 2.9, width * 0.68);
	ring *= 0.74 + 0.26 * sin(3.0 * atan(p.y, p.x) + 1.5 * u_prog);
	float inner = lf_gauss(r - radius * 0.94, w * 4.0) * 0.12;
	float fade = pow(1.0 - u_prog, 1.8) * u_str;
	if ((ring + inner) * fade < 0.003) {
		discard;
	}
	ALBEDO = pow(clamp(u_color / LF_HDR_MAX, vec3(0.0), vec3(1.0)), vec3(1.0 / 2.2));
	// Drawn over the chat rather than added to it, so the ring is capped well below opaque.
	ALPHA = clamp((ring * 1.5 + inner) * fade * 0.6, 0.0, 1.0);
}
