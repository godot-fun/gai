shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;

#include "jarvis_current.gdshaderinc"

varying vec3 hue;
varying float intensity;
varying float width;
varying float extent;

void vertex() {
	int id = int(INSTANCE_CUSTOM.x);
	vec2 seed = INSTANCE_CUSTOM.yz;
	float a = UV.x * TAU;
	vec2 lane = wake(id, a, seed);
	// Go around twice to close a single strand on the Möbius track.
	if (id == 0) {
		a *= 2.0;
		lane = wake(id, a, seed);
	}
	vec3 p = path(id, a, lane);
	vec3 ahead = path(id, a + 0.003, wake(id, a + 0.003, seed));
	vec4 clip = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
	vec4 delta = PROJECTION_MATRIX * VIEW_MATRIX * vec4(ahead - p, 0.0);
	vec2 tangent = (delta.xy * clip.w - clip.xy * delta.w) * VIEWPORT_SIZE;
	vec2 normal = vec2(tangent.y, -tangent.x) / max(0.00001, length(tangent));
	float scale = max(0.8, min(VIEWPORT_SIZE.x, VIEWPORT_SIZE.y) / 925.0);
	extent = scale * 2.42;
	clip.xy += normal * (UV.y * 2.0 - 1.0) * extent * 2.0 / VIEWPORT_SIZE * clip.w;
	POSITION = clip;
	float head = crest(id, a + seed.x * 0.57);
	float drift = 0.5 + 0.5 * cos(a * 3.0 - motion.y + seed.y * TAU);
	width = (0.24 + 0.16 * seed.x + 0.11 * head) * scale;
	hue = mix(track_color(id, a), GOLD, smoothstep(0.89, 0.98, INSTANCE_CUSTOM.w) * 0.93);
	hue = mix(hue, ICE, 0.31 * head);
	intensity = (0.11 + 0.24 * drift + 0.55 * head) * (0.34 + 0.66 * depth_light(p));
	intensity *= smoothstep(0.29, 0.85, assemble(id)) * (1.0 - 0.77 * form.w);
}

void fragment() {
	float x = abs(2.0 * UV.y - 1.0) * extent;
	float line = 1.0 - smoothstep(max(0.0, width - 0.54), width + 0.54, x);
	float halo = exp2(-x * 1.6);
	ALBEDO = light_theme ? hue * 0.55 : hue;
	ALPHA = saturate(intensity * (line + 0.23 * halo) * (light_theme ? 1.32 : 1.0));
}
