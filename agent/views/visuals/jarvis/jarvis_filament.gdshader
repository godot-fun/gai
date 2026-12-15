shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

#include "jarvis_sites.gdshaderinc"

varying float power;
varying vec3 tint;
varying float extent;
varying float thickness;
varying float head;

void vertex() {
	int first = int(INSTANCE_CUSTOM.x);
	vec4 bond = wiring(int(INSTANCE_CUSTOM.w));
	float seed = INSTANCE_CUSTOM.z;
	vec3 p = bud(first, bond, seed);
	float attached = reconnect(bond);
	bool fixed_end = INSTANCE_ID % 2 == 0;
	int second = int(attached < 0.5 ? bond.x : bond.y);
	int id = fixed_end ? first : second;
	float reach = fixed_end ? 1.0 : smoothstep(0.11, 0.5, abs(attached - 0.5));
	vec3 tip = anchor(id);
	// A distant partner releases its end instead of drawing a chord
	// through the neighboring plume. Its permanent tether stays intact.
	if (!fixed_end) {
		reach *= 1.0 - smoothstep(0.42, 0.79, length(tip - p));
	}
	vec3 a = mix(p, tip, reach);
	float sprout = size_at(bond.w);
	float u = UV.x * sprout;
	vec3 bend = safe_unit(a + p) * sin(seed * TAU + motion.x * 0.54) * length(p - a) * 0.226;
	vec3 position = mix(a, p, u) + bend * sin(PI * u);
	vec3 tangent = p - a + bend * PI * cos(PI * u);
	vec4 clip = PROJECTION_MATRIX * VIEW_MATRIX * vec4(position, 1.0);
	vec4 delta = PROJECTION_MATRIX * VIEW_MATRIX * vec4(tangent, 0.0);
	vec2 direction = (delta.xy * clip.w - clip.xy * delta.w) * VIEWPORT_SIZE;
	vec2 across = vec2(direction.y, -direction.x) / max(0.0001, length(direction));
	float beat = cos(seed * 53.0 + motion.w * 2.4 - 2.9 * u);
	float firing = 0.84 * read_site(id).w + 0.56 * charge(position);
	head = smoothstep(0.86, 1.0, beat) + firing;
	float scale = max(0.73, min(VIEWPORT_SIZE.x, VIEWPORT_SIZE.y) / 896.0);
	extent = 1.84 * scale;
	thickness = (0.29 + 0.12 * seed + head * 0.13) * scale;
	clip.xy += across * (2.0 * UV.y - 1.0) * extent * 2.0 / VIEWPORT_SIZE * clip.w;
	POSITION = clip;
	tint = mix(COBALT, primary.rgb, 0.52 + 0.41 * seed);
	tint = mix(tint, GOLD, 0.67 * route(id % HUBS).y);
	float awake = smoothstep(-0.48, 0.78, cos(motion.x * 0.67 + seed * 47.0));
	float depth = 0.15 + 0.77 * depth_light(position);
	power = (0.092 + 0.165 * awake + 0.23 * head + 0.17 * firing) * depth;
	power *= aperture_clearance(position) * smoothstep(0.43, 0.81, deployment) * sprout * reach;
	power *= (1.0 - smoothstep(0.34, 0.81, form.w)) * (light_theme ? 1.27 : 1.0);
}

void fragment() {
	float d = abs(UV.y * 2.0 - 1.0) * extent;
	float ink = 1.0 - smoothstep(max(0.0, thickness - 0.49), thickness + 0.49, d);
	ALBEDO = light_theme ? tint * 0.53 : mix(tint, ICE, 0.21 + 0.39 * saturate(head));
	ALPHA = saturate(ink * power);
}
