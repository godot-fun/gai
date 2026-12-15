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
	float routed = hub_light(INSTANCE_ID);
	energy = charge(p) + 0.25 * sq(sin(motion.y * 1.65 + 30.0 * seed));
	energy += 2.4 * sprout * (1.0 - sprout);
	energy += 0.84 * arrival(seed, rank, INSTANCE_CUSTOM.w);
	depth_gain = depth_light(p);
	from_core = -normalize(p);
	tint = mix(neuron_tint(p, seed, rank), signal_color.rgb, routed);
	float size = sprout * (1.0 + 0.22 * energy + 0.27 * routed);
	size *= clearance(p);
	VERTEX = p + (VERTEX - site) * size;
}

void fragment() {
	// The two studio lights and core reflection follow the view vector.
	// Keep the lower hemisphere solid even on a small, backlit sphere.
	vec3 n = normalize(NORMAL);
	vec3 refl = reflect(-VIEW, n);
	vec3 lamp = normalize(vec3(-0.55, 0.74, 0.43));
	float facing = clamp(dot(n, VIEW), 0.0, 1.0);
	float diffuse = smoothstep(-0.7, 0.87, dot(n, lamp));
	float sky = smoothstep(-0.32, 0.94, refl.y + 0.18 * refl.x);
	float softbox = pow(max(0.0, dot(refl, lamp)), 3.2);
	float glint = pow(max(0.0, dot(refl, lamp)), 25.0);
	float edge = sq(1.0 - facing);
	float lip = pow(max(0.0, dot(refl, normalize(vec3(0.26, -0.84, -0.62)))), 5.0);
	float bounce = pow(max(0.0, dot(refl, from_core)), 9.0);
	vec3 body = tint * (0.21 + 0.58 * diffuse + 0.21 * facing + 0.12 * sky + 0.2 * energy);
	body += tint * (0.18 * softbox + 0.46 * edge + 0.38 * lip);
	body += mix(tint, vec3(1.0), 0.42) * (0.10 * sky + 0.15 * lip);
	body += mix(primary.rgb, vec3(1.0), 0.51) * bounce * (0.56 + 0.21 * motion.z);
	body += vec3(0.17 * softbox + 1.25 * glint + 0.18 * edge + 0.2 * energy);
	ALBEDO = body * mix(0.58, 1.0, depth_gain);
}
