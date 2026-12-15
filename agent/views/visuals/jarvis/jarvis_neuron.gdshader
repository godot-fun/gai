shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque, world_vertex_coords;

#include "jarvis_field.gdshaderinc"

varying vec3 tint;
varying float energy;
varying float depth_gain;
varying vec3 from_core;

void vertex() {
	vec3 site = MODEL_MATRIX[3].xyz;
	float seed = INSTANCE_CUSTOM.y;
	float rank = INSTANCE_CUSTOM.x;
	vec3 p = site_position(site);
	float sprout = growth_scale(INSTANCE_CUSTOM.z);
	energy = charge(p) + 0.25 * sq(sin(motion.y * 1.65 + 30.0 * seed));
	energy += 2.4 * sprout * (1.0 - sprout);
	depth_gain = depth_light(p);
	from_core = -normalize(p);
	tint = neuron_tint(p, seed, rank);
	float size = sprout * (1.0 + 0.22 * energy);
	size *= clearance(p);
	VERTEX = p + (VERTEX - site) * size;
}

void fragment() {
	// Opaque polished spheres. A broad key, a tight catchlight and a lower
	// reflected strip keep even small far-side beads visibly three-dimensional.
	vec3 n = normalize(NORMAL);
	float facing = clamp(dot(n, VIEW), 0.0, 1.0);
	float key = dot(n, normalize(vec3(-0.43, 0.68, 0.6)));
	float diffuse = smoothstep(-0.32, 0.91, key);
	float glint = pow(max(0.0, dot(n, normalize(vec3(-0.34, 0.46, 0.82)))), 50.0);
	float edge = pow(1.0 - facing, 2.0);
	float caustic = exp2(-82.0 * sq(n.y + 0.58 + n.x * 0.24));
	float bounce = pow(max(0.0, dot(n, from_core)), 5.0);
	float glow = smoothstep(0.67, 1.0, facing);
	vec3 body = tint * (0.12 + 0.78 * diffuse + 0.43 * caustic + 0.16 * glow + 0.24 * energy);
	body += (vec3(0.16) + tint * 0.97) * edge;
	body += mix(primary.rgb, vec3(1.0), 0.55) * bounce * (0.41 + 0.13 * motion.z);
	body += vec3(1.0) * (1.24 * glint + 0.065 * glow + 0.24 * energy + 0.15 * caustic);
	body *= mix(0.52, 1.0, depth_gain);
	ALBEDO = body;
}
