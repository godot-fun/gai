shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

#include "jarvis_field.gdshaderinc"

varying vec3 tint;
varying vec4 link;
varying float strength;
varying float half_width;
varying float extent;
varying vec3 location;

void vertex() {
	vec3 a = site_position(MODEL_MATRIX[3].xyz);
	vec3 b = site_position(MODEL_MATRIX[3].xyz + MODEL_MATRIX[0].xyz);
	float sprout = growth_scale(INSTANCE_CUSTOM.z);
	b = mix(a, b, min(1.0, sprout * 1.25));
	vec4 begin = PROJECTION_MATRIX * VIEW_MATRIX * vec4(a, 1.0);
	vec4 end = PROJECTION_MATRIX * VIEW_MATRIX * vec4(b, 1.0);
	vec2 dir = (end.xy / end.w - begin.xy / begin.w) * VIEWPORT_SIZE;
	vec2 side = vec2(-dir.y, dir.x) / max(0.0001, length(dir));
	vec3 p = mix(a, b, UV.x);
	location = p;
	float front = depth_light(p);
	float child = step(0.0001, INSTANCE_CUSTOM.z);
	float inner = 1.0 - smoothstep(0.49, 0.8, length(p));
	float radial = INSTANCE_CUSTOM.w;
	float seed = INSTANCE_CUSTOM.y;
	float live = charge(p);
	float scale_px = max(0.75, min(VIEWPORT_SIZE.x, VIEWPORT_SIZE.y) / 850.0);
	half_width = scale_px * (0.42 + 0.22 * seed + 0.27 * live + 0.19 * radial - 0.14 * child);
	extent = half_width + 1.8 * scale_px;
	vec4 clip = mix(begin, end, UV.x);
	clip.xy += side * (UV.y * 2.0 - 1.0) * extent * 2.0 / VIEWPORT_SIZE * clip.w;
	POSITION = clip;

	strength = mix(0.14, 0.61, front) * mix(0.54, 1.03, seed) + live * 0.35 + inner * 0.09;
	strength *= 1.0 - child * 0.54;
	tint = site_tint(p, seed);
	link = vec4(INSTANCE_CUSTOM.x, seed, radial, sprout);
}

void fragment() {
	float dist = abs(UV.y * 2.0 - 1.0) * extent;
	float phase = fract(motion.y * (0.065 + link.y * 0.065 + 0.16 * link.z) + link.x);
	float travel = phase * mix(6.0, 2.8, link.z) - 0.22;
	float t = link.x < 0.5 ? UV.x : 1.0 - UV.x;
	float head = exp2(-510.0 * sq(t - travel));
	float tail = exp2(-9.0 * abs(t - travel)) * step(t, travel);
	float pulse = head + tail * 0.64;
	float band = 1.0 - smoothstep(max(0.0, half_width - 0.48), half_width + 0.58 + 0.64 * pulse, dist);
	float halo = exp2(-1.5 * sq(dist / max(half_width, 0.1)));
	vec3 flash = link.y > 0.84 ? signal_color.rgb : mix(primary.rgb, vec3(1.0), 0.7);
	ALBEDO = mix(tint, flash, min(1.0, pulse));
	float opacity = min(1.0, (strength + pulse * 0.78) * band + halo * 0.06);
	ALPHA = opacity * clearance(location) * link.w * (1.0 - 0.79 * link.z);
}
