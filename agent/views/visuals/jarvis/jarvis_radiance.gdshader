shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

#include "jarvis_field.gdshaderinc"

varying vec2 plane;

void vertex() {
	plane = VERTEX.xy;
	// Leave the chat outside the projected volume untouched.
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

// Light grazes the rotating folds of gas between the fiber bundles. Keep the
// filaments mostly dark, with a higher density close to the horizon.
vec3 gas(float radius, float angle) {
	float distance_to_iris = max(0.0, radius - optics.x);
	float t = motion.y;
	float spiral = 3.0 * angle + 6.4 * radius + t * 0.56;
	float phi = spiral + 1.32 * sin(2.0 * angle - t * 0.43 + radius * 3.1);
	float n = 0.5 + 0.5 * cos(phi + 0.54 * sin(3.0 * phi + t) + 0.21 * sin(13.0 * angle - t));
	float stream = 0.5 + 0.5 * cos(13.0 * angle + 1.42 * sin(7.0 * angle + radius * 6.0 + t));
	float fire = sq(n) * (0.36 + 0.32 * stream + 0.21 * sq(stream));
	float mantle = exp2(-12.0 * distance_to_iris);
	float fog = exp2(-4.4 * distance_to_iris);
	float pulse = 1.0 + 0.083 * sin(t * 3.0) + 0.24 * exp2(-4.1 * wave.w);
	float echo = bell(28.0 * (distance_to_iris - wave.w * 1.04)) * (1.0 - smoothstep(0.63, 1.22, radius));
	float bounce = bell(distance_to_iris * 9.6) * (0.53 + 0.43 * sin(12.0 * angle + 0.9 * t));
	vec3 deep = mix(COBALT, primary.rgb, 0.35 + 0.34 * sin(spiral - 0.84 * radius));
	vec3 tint = mix(deep, primary.rgb, 0.65 * mantle);
	float ambient = 0.14 * exp2(-2.05 * radius) + 0.039 * bell(6.1 * (radius - 0.857));
	vec3 light = deep * (ambient + fog * (0.066 + 0.30 * fire));
	light += tint * (0.29 * mantle + 0.21 * bounce + 0.14 * echo) * pulse;
	light += ICE * mantle * (0.07 + 0.14 * n);
	vec3 impact = mix(CHAMPAGNE, FAULT, step(optics.z, -0.01));
	light += impact * abs(optics.z) * (0.51 * bounce + 0.25 * echo);
	return light;
}

void fragment() {
	float radius = length(plane);
	float angle = atan(plane.y, plane.x + 0.00001);
	float r = radius / max(0.0001, smoothstep(0.0, 0.81, deployment));
	float glare = exp2(-171.0 * abs(plane.y) - 3.6 * abs(plane.x));
	float backlight = exp2(-9.1 * abs(r - 0.88));
	float shade = 0.956 * (1.0 - smoothstep(0.93, 1.37, r));
	float gain = smoothstep(0.0, 0.27, deployment);
	vec3 light = gas(r, angle);
	light += (0.32 + 0.81 * abs(optics.z)) * glare * primary.rgb;
	light += COBALT * (0.027 * backlight);
	float mask = gain * (1.0 - smoothstep(1.1, 1.37, r));
	vec3 ground = light_theme ? vec3(0.865, 0.91, 0.966) : NIGHT * 0.58;
	float a = shade * gain;
	vec3 scattered = light_theme ? -light.bgr * vec3(0.36, 0.23, 0.096) : light;
	vec4 result = vec4(ground * a + scattered * mask, a);
	if (deployment < 1.0 || (form.w > 0.0 && form.w < 1.0 && behavior.z != 0.0)) {
		float t = deployment < 1.0 ? deployment : smoothstep(0.48, 1.0, form.w);
		vec4 burst = ignition(radius, angle, t);
		burst.a *= 1.0 - smoothstep(1.26, 1.38, radius);
		result = mix(result, vec4(burst.rgb, 1.0), burst.a);
	}
	ALBEDO = result.rgb / max(0.0001, result.a);
	ALPHA = result.a;
}
