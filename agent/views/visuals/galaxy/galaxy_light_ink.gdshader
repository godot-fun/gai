shader_type canvas_item;
render_mode blend_mix, unshaded;

#include "res://agent/views/visuals/galaxy/galaxy_common.gdshaderinc"

// GALAXY cinema light, light theme. The additive pass sums bloom, the photon ring, the detonation
// shockwave and the anamorphic streak as light; on white chat that sums to nothing, and a bloom
// taken off a white frame would only smear it grey. The ink pass therefore keeps the structures
// that still read as shapes — the ring, the hot rim, the shockwave and the streak — and spends
// them as dark ink.

uniform vec2 resolution = vec2(1280.0, 720.0);
uniform vec2 hole_center = vec2(0.5, 0.5);
uniform float hole_radius = 0.06;
uniform float hole_strength = 0.0;
uniform float shock_radius = 0.0;
uniform float shock_strength = 0.0;
uniform float flare = 0.0;
uniform float flash = 0.0;
uniform float exposure = 1.0;
uniform float bloom_strength = 1.0;
uniform float uTime = 0.0;
uniform float fade = 1.0;

void fragment() {
	float aspect = resolution.x / max(resolution.y, 1.0);
	vec2 d = (UV - hole_center) * vec2(aspect, 1.0);
	float r = length(d);
	float rs = hole_radius;
	float shadow = 1.0 - hole_strength * (1.0 - smoothstep(rs * 0.92, rs * 1.04 + 1e-5, r));
	vec3 ink = vec3(0.0);
	if (rs > 1e-4 && hole_strength > 0.001) {
		vec3 ring = accretion_light(d / rs, uTime, 0.8 / (rs * resolution.y));
		ink += ring.bgr * vec3(0.38, 0.45, 0.62) * hole_strength;
	}

	// detonation shockwave
	float shock = shock_strength * gaussian((r - shock_radius) / (0.03 + shock_radius * 0.05));
	ink += vec3(0.30, 0.18, 0.06) * shock * 0.8;

	// anamorphic streak and the hot core, gated exactly as the additive pass gates them
	float streak = exp(-abs(d.y) / (0.010 + rs * 0.4)) * exp(-abs(d.x) / 0.5);
	float streak_gate = clamp(hole_strength * 1.5 + flash * 2.0 + bloom_strength - 0.55, 0.0, 1.0);
	ink += vec3(0.10, 0.16, 0.34) * streak * flare * 0.55 * streak_gate;
	float core = exp(-r * r / max(rs * rs * 2.4, 1e-6));
	ink += vec3(0.28, 0.20, 0.10) * core * flare * 0.6;
	ink += vec3(0.26, 0.18, 0.10) * flash * 0.5 * exp(-r * r * 5.0);

	// the ink layers keep their own values, so only the coverage follows the light the additive
	// pass would have summed
	float ink_level = dot(ink, vec3(0.299, 0.587, 0.114));
	float alpha = clamp(ink_level * 1.7 * shadow * exposure * fade, 0.0, 0.45);
	COLOR = vec4(clamp(ink * 1.3, vec3(0.05), vec3(0.46)), alpha);
}
