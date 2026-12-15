shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

#include "jarvis_field.gdshaderinc"

varying vec2 plane;

void vertex() {
	plane = VERTEX.xy;
	// Keep the light behind even the most distant nodes. Compensate perspective
	// so its radii still match the network's center plane.
	VERTEX.z = -1.6;
	VERTEX.xy *= (1.0 - VERTEX.z / camera_distance) * smoothstep(0.0, 0.8, deployment);
}

void fragment() {
	float r = length(plane);
	float beat = 1.0 + 0.1 * sin(motion.y * 3.0) + 0.36 * exp2(-4.0 * wave.w);
	float core = exp2(-10.0 * max(0.0, r - 0.15));
	float ambient = exp2(-4.7 * r);
	float limb = exp2(-19.0 * abs(r - 1.02));
	float flare = exp2(-110.0 * abs(plane.y) - 3.2 * abs(plane.x));
	float ripple = exp2(-1400.0 * sq(r - 0.16 - wave.w * 1.15)) * (1.0 - smoothstep(0.7, 1.15, r));
	vec3 tint = mix(secondary.rgb, primary.rgb, 0.38 + 0.32 * plane.y);
	vec3 core_tint = mix(primary.rgb, vec3(1.0), 0.18);
	vec3 glow = mix(tint, core_tint, min(1.0, core + flare + ripple));
	float light = (0.59 * core + 0.33 * ambient + 0.8 * flare) * beat + 0.15 * limb + 0.3 * ripple;
	float a = min(light, 0.86) * (light_theme ? 0.55 : 1.0) * (1.0 - smoothstep(1.18, 1.38, r));
	// A soft shadow is confined to the shell so the lattice remains readable over chat.
	float shade = (1.0 - smoothstep(0.62, 1.15, r)) * 0.65 * (1.0 - a);
	vec3 ground = light_theme ? vec3(1.0) : secondary.rgb * 0.046;
	ALBEDO = (glow * a + ground * shade) / max(0.0001, a + shade);
	ALPHA = (a + shade) * smoothstep(0.0, 0.32, deployment);
}
