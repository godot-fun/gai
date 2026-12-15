shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

#include "jarvis_field.gdshaderinc"

varying vec3 tint;
varying float strength;
varying float hub;
varying float phase;
varying float routed;

// Place the glow at the center depth. The solid surface in front masks it.
void vertex() {
	vec3 site = MODEL_MATRIX[3].xyz;
	vec3 p = site_position(site);
	float seed = INSTANCE_CUSTOM.y;
	float rank = INSTANCE_CUSTOM.x;
	routed = hub_light(INSTANCE_ID);
	tint = mix(neuron_tint(p, seed, rank), signal_color.rgb, routed);
	hub = step(0.9, rank) * (1.0 - INSTANCE_CUSTOM.w) * clearance(p);
	phase = 6.28 * seed + motion.y * (1.0 + seed);
	strength = (0.38 + rank * 0.5 + charge(p) * 0.55 + arrival(seed, rank, INSTANCE_CUSTOM.w)) * (0.38 + depth_light(p) * 0.62);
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
	float angle = atan(disc.y, disc.x + 0.00001);
	float contact = smoothstep(-0.34, 0.1, cos(angle * 3.0 + phase));
	float socket = rim * contact * hub;
	float lock = 0.0;
	if (routed > 0.0) {
		float outer = 1.0 - smoothstep(0.008, 0.031 + aa, abs(r - 0.57));
		float tabs = 1.0 - smoothstep(0.046, 0.074 + aa, abs(r - 0.68));
		float sweep = max(0.0, cos(angle * 3.0 - phase * 2.0));
		lock = (outer * (0.38 + sweep) + tabs * smoothstep(0.88, 0.98, sweep)) * routed;
	}
	ALBEDO = mix(tint, vec3(1.0), (light_theme ? 0.0 : 0.46) * socket);
	ALPHA = min(1.0, (strength + 1.7 * routed) * (spill + socket * 0.96) + lock);
}
