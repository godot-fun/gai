shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

#include "jarvis_field.gdshaderinc"

varying vec2 plane;
varying float progress;

void vertex() {
	plane = VERTEX.xy;
	// Only the entrance and closing wave need this quad. Skip rasterization
	// between bursts so the gaps in the lattice stay transparent.
	progress = deployment < 1.0 ? deployment : smoothstep(0.48, 1.0, form.w) * abs(behavior.z);
	if (progress <= 0.0 || progress >= 1.0) {
		VERTEX.xy = vec2(0.0);
	}
	VERTEX.z = -1.64;
	VERTEX.xy *= 1.0 - VERTEX.z / camera_distance;
}

// Scattering in the wake of a moving front. The long streaks, sharp crest
// and second faint arc share a center, but have different lifetimes.
vec4 ignition(float radius, float angle, float t) {
	float front = 1.35 * (1.0 - sq(1.0 - t));
	float drift = angle + 0.35 * (front - radius);
	float lobes = sin(5.0 * drift + 3.0 * t) * cos(3.0 * drift - 1.7 * t);
	float d = radius - front * (1.0 + 0.016 * lobes);
	float shell = stripe(d, 0.0036);
	float trail = exp2(-19.0 * abs(d));
	float fringe = stripe(d + 0.033 + 0.018 * lobes, 0.0028) * (0.59 + 0.41 * lobes);
	float organic = 0.5 + 0.5 * sin(drift * 11.0 + lobes + 0.53 * sin(26.0 * drift));
	float spoke = 0.49 + 0.49 * cos(drift * 24.0 + lobes * 3.6);
	float rays = sq(organic) * (0.5 * spoke + 0.24 * sq(spoke) + 0.41 * stripe(sin(drift * 67.0 - lobes * 3.1), 0.12));
	rays *= exp2(-7.6 * abs(d + 0.103)) * smoothstep(0.02, 0.36, radius);
	float beam = exp2(-abs(plane.y) * 147.0 - abs(plane.x) * 2.45);
	float flash = bell((t - 0.204) / 0.219);
	float energy = (1.18 * shell + 0.66 * fringe + 0.36 * trail) * (0.82 + 0.35 * lobes);
	energy += 1.35 * rays + 1.66 * beam * flash + 0.34 * exp2(-4.0 * radius) * flash;
	float fade = smoothstep(0.0, 0.08, t) * (1.0 - smoothstep(0.53, 1.0, t));
	vec3 tint = mix(COBALT, primary.rgb, 0.5 + 0.47 * lobes);
	tint = mix(tint, GOLD, min(1.0, fringe + rays * 0.68));
	vec3 hot = light_theme ? primary.rgb * 0.45 : vec3(1.0);
	return vec4(mix(tint, hot, saturate(shell + beam)), saturate(energy) * fade);
}

void fragment() {
	float radius = length(plane);
	float angle = atan(plane.y, plane.x + 0.00001);
	vec4 burst = ignition(radius, angle, progress);
	ALBEDO = burst.rgb;
	ALPHA = burst.a * (1.0 - smoothstep(1.26, 1.38, radius));
}
