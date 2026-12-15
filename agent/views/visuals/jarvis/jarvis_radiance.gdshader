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

// Two counter-moving sheets of gas wind into a common throat. Sampling
// in a rotating Cartesian frame keeps the polar seam invisible.
float cloud(vec2 st) {
	vec2 cell = floor(st);
	vec2 f = fract(st);
	f = f * f * (3.0 - 2.0 * f);
	vec4 h = vec4(cell.x, cell.x + 1.0, cell.x, cell.x + 1.0);
	h += vec4(cell.yy, cell.yy + 1.0) * 71.0;
	h = fract(h * 0.1031);
	h *= h + 33.33;
	h = fract((h + h) * h);
	vec2 row = mix(h.xz, h.yw, f.x);
	return mix(row.x, row.y, f.y);
}

vec3 gas(float r, float angle) {
	float x = max(0.0, r - optics.x);
	float t = motion.y * 0.37;
	float spin = 1.0 - 1.68 * form.y;
	float twist = spin * (3.4 * x - 1.27 * x * x) - motion.w * 0.24;
	vec2 point = r * polar(angle + twist);
	float swirl = cloud(point * 3.9 + vec2(0.07 * t, 2.8));
	vec2 q = turn(1.24 + 0.38 * swirl) * point;
	float n = cloud(q * 9.0 - vec2(0.13 * t, 0.0));
	float fine = cloud(q * 21.0 + n * 0.76 + vec2(0.0, 0.24 * t));
	float density = 0.63 * swirl + 0.24 * n + 0.13 * fine;
	float theta = angle + twist + density * 0.96;
	float eddy = sin(3.0 * theta + 0.29 * t + 1.04 * sin(2.0 * theta - t * 0.66));
	float cloud_edge = eddy + 0.31 * n - 0.59;
	float filament = bell(5.8 * cloud_edge) + 0.39 * bell(10.9 * (cloud_edge + 0.28));
	float slices = 0.5 + 0.5 * cos(12.0 * angle - 0.48 * t + 0.95 * eddy);
	float shadow = 0.29 + 0.71 * sq(slices);
	float curtain = sq(0.5 + 0.5 * eddy) * (0.34 + 0.61 * density);
	float fade = exp2(-5.1 * x);
	float bounce = exp2(-12.0 * x);
	float cloud_light = fade * (0.14 + 0.65 * curtain + 0.42 * filament) * (0.26 + 1.24 * density);
	float rays = fade * shadow * (0.36 + 0.48 * n);
	float echo = bell(23.0 * (x - wave.w * 1.05)) * (1.0 - smoothstep(0.57, 1.21, r));
	float lift = rest_lift(1.13 * x);
	float quiet = 1.0 - 0.43 * behavior.y + 0.42 * lift;
	float energy = 0.86 + 0.23 * activity.w + 0.23 * exp2(-4.1 * wave.w);
	vec3 deep = mix(vec3(0.082, 0.12, 0.65), primary.rgb, 0.16 + 0.43 * (1.0 - density));
	vec3 tint = mix(deep, primary.rgb, 0.26 + 0.63 * bounce);
	vec3 light = deep * (0.036 + 0.117 * density + 0.046 * exp2(-11.0 * abs(r - 0.93)));
	light += tint * (0.64 * cloud_light + 0.42 * rays + 0.23 * echo) * energy;
	light += (primary.rgb + 0.46 * ICE) * bounce * (0.092 + 0.36 * density + 0.23 * shadow);
	light += tint * lift * fade * (0.33 + 0.52 * filament + 0.31 * eddy);
	vec3 impact = mix(CHAMPAGNE, FAULT, step(optics.z, -0.01));
	light += impact * abs(optics.z) * (0.52 * bounce + 0.29 * echo);
	return light * quiet;
}

void fragment() {
	float radius = length(plane);
	float angle = atan(plane.y, plane.x + 0.00001);
	float r = radius / max(0.0001, smoothstep(0.0, 0.81, deployment));
	float glare = exp2(-171.0 * abs(plane.y) - 3.6 * abs(plane.x));
	float edge = exp2(-10.6 * abs(r - 1.14));
	// Match the quiet area behind the outer rail to the tilted tool disk.
	// The offscreen compositor restores the remaining 4.4% after bloom.
	float silhouette = r * (1.0 + 0.129 * form.z * sq(sin(angle - 0.36)));
	float shade = 0.956 * (1.0 - smoothstep(1.178, 1.379, silhouette));
	float gain = smoothstep(0.0, 0.27, deployment);
	vec3 light = gas(r, angle);
	light += (0.32 + 0.81 * abs(optics.z)) * glare * primary.rgb;
	light += COBALT * (0.047 * edge);
	float mask = gain * (1.0 - smoothstep(1.1, 1.37, silhouette));
	vec3 ground = light_theme ? vec3(0.938, 0.965, 0.993) : NIGHT * 0.47;
	float a = shade * gain;
	vec3 scattered = light_theme ? -light.bgr * vec3(0.44, 0.31, 0.163) : light;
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
