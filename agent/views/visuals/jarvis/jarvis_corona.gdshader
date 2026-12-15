shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

#include "jarvis_field.gdshaderinc"

varying vec3 tint;
varying float strength;
varying float hub;
varying float phase;

// Place the glow at the center depth. The solid surface in front masks it.
void vertex() {
	vec3 site = MODEL_MATRIX[3].xyz;
	vec3 p = site_position(site);
	float seed = INSTANCE_CUSTOM.y;
	float rank = INSTANCE_CUSTOM.x;
	tint = neuron_tint(p, seed, rank);
	hub = step(0.9, rank) * (1.0 - INSTANCE_CUSTOM.w) * clearance(p);
	phase = 6.28 * seed + motion.y * (1.0 + seed);
	strength = (0.38 + rank * 0.5 + charge(p) * 0.55) * (0.38 + depth_light(p) * 0.62);
	float radius = length(MODEL_MATRIX[0].xyz) * (3.0 + rank * 2.0);
	radius *= growth_scale(INSTANCE_CUSTOM.z) * clearance(p);
	vec4 center = VIEW_MATRIX * vec4(p, 1.0);
	center.xy += VERTEX.xy * radius * 2.0;
	POSITION = PROJECTION_MATRIX * center;
}

void fragment() {
	vec2 disc = vec2(UV.x, 1.0 - UV.y) * 2.0 - 1.0;
	float r = length(disc);
	float spill = exp2(-7.4 * r) * (light_theme ? 0.40 : 1.0) * (1.0 - smoothstep(0.79, 1.0, r));
	// Larger routing hubs have three fine rotating contact arcs.
	float aa = max(0.006, fwidth(r) * 0.55);
	float rim = 1.0 - smoothstep(0.0, 0.013 + aa, abs(r - 0.31));
	float contact = smoothstep(-0.34, 0.1, cos(atan(disc.y, disc.x + 0.00001) * 3.0 + phase));
	float socket = rim * contact * hub;
	ALBEDO = mix(tint, vec3(1.0), (light_theme ? 0.0 : 0.46) * socket);
	ALPHA = min(1.0, strength * (spill + socket * 0.96));
}
