shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

#include "jarvis_field.gdshaderinc"

varying vec2 plane;

void vertex() {
	plane = VERTEX.xy;
	// Keep the light behind even the most distant nodes. Compensate perspective
	// so its radii still match the network's center plane.
	VERTEX.z = -1.6;
	VERTEX.xy *= 1.0 - VERTEX.z / camera_distance;
}

// A compressive front travels just ahead of the solid lattice. Reversing
// deployment also reverses its trajectory during the final collapse.
vec4 ignition(float radius, float t) {
	float progress = 1.0 - sq(1.0 - t);
	float angle = atan(plane.y, plane.x + 0.00001);
	float width = max(fwidth(radius), 0.0001);
	float front = 1.31 * progress;
	float drift = angle + 0.38 * (front - radius);
	float lobes = sin(5.0 * drift + 3.0 * t) * cos(3.0 * drift - 1.7 * t);
	float d = radius - front * (1.0 + 0.021 * lobes);
	float w = max(0.004, width);
	float shell = exp2(-sq(d / w)) * 0.004 / w;
	float trail = exp2(-22.0 * abs(d));
	float fringe = exp2(-sq((d + 0.043) / w)) * (0.52 + 0.48 * lobes);
	float spoke = 0.5 + 0.5 * sin(drift * 53.0 + 4.6 * lobes);
	float ray = sq(sq(spoke)) * (0.5 + 0.5 * sin(drift * 31.0 - 5.0 * t));
	float rays = ray * exp2(-7.0 * abs(d + 0.12)) * smoothstep(0.09, 0.32, radius);
	float beam = exp2(-abs(plane.y) * 106.0 - abs(plane.x) * 2.25);
	float flash = exp2(-sq((t - 0.23) / 0.25));
	float power = (0.84 * shell + 0.43 * fringe + 0.38 * trail) * (0.82 + 0.35 * lobes);
	power += 1.2 * rays + 1.6 * beam * flash + 0.24 * exp2(-4.0 * radius) * flash;
	float fade = smoothstep(0.0, 0.10, t) * (1.0 - smoothstep(0.51, 1.0, t));
	vec3 tint = mix(secondary.rgb, primary.rgb, 0.5 + 0.47 * lobes);
	tint = mix(tint, signal_color.rgb, min(1.0, fringe + rays * 0.68));
	vec3 hot = light_theme ? primary.rgb * 0.45 : vec3(1.0);
	return vec4(mix(tint, hot, min(1.0, shell + beam)), min(1.0, power) * fade);
}

void fragment() {
	float radius = length(plane);
	float r = radius / max(0.0001, smoothstep(0.0, 0.8, deployment));
	float beat = 1.0 + 0.1 * sin(motion.y * 3.0) + 0.36 * exp2(-4.0 * wave.w);
	float core = exp2(-15.0 * max(0.0, r - core_radius));
	float ambient = exp2(-4.7 * r);
	float limb = exp2(-19.0 * abs(r - 1.02));
	float flare = exp2(-110.0 * abs(plane.y) - 3.2 * abs(plane.x));
	float ripple = exp2(-1400.0 * sq(r - core_radius - wave.w * 1.15)) * (1.0 - smoothstep(0.7, 1.15, r));
	vec3 tint = mix(secondary.rgb, primary.rgb, 0.38 + 0.32 * plane.y);
	vec3 core_tint = mix(primary.rgb, vec3(1.0), 0.18);
	vec3 glow = mix(tint, core_tint, min(1.0, core + flare + ripple));
	float light = (0.53 * core + 0.25 * ambient + 0.66 * flare) * beat + 0.088 * limb + 0.25 * ripple;
	float a = min(light, 0.86) * (light_theme ? 0.55 : 1.0) * (1.0 - smoothstep(1.18, 1.38, r));
	// A soft shadow is confined to the shell so the lattice remains readable over chat.
	float shade = (1.0 - smoothstep(0.99, 1.37, r)) * 0.85 * (1.0 - a);
	vec3 ground = light_theme ? vec3(1.0) : secondary.rgb * 0.046;
	float gain = smoothstep(0.0, 0.32, deployment);
	vec4 result = vec4(glow * a + ground * shade, a + shade) * gain;
	if (deployment < 1.0 || (form.w > 0.0 && form.w < 1.0)) {
		float t = deployment < 1.0 ? deployment : form.w;
		vec4 burst = ignition(radius, t);
		burst.a *= 1.0 - smoothstep(1.26, 1.38, radius);
		result = mix(result, vec4(burst.rgb, 1.0), burst.a);
	}
	ALBEDO = result.rgb / max(0.0001, result.a);
	ALPHA = result.a;
}
