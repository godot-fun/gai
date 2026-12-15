shader_type spatial;
render_mode unshaded, depth_draw_opaque, cull_back;

#include "jarvis_sites.gdshaderinc"

varying vec3 center;
varying vec3 lamp;
varying vec3 ceramic;
varying float activation;
varying float rank;
varying float seed;
varying float tool;
varying float cover;
varying vec3 local;

void vertex() {
	int id = INSTANCE_ID;
	bool primary_site = id < HUBS;
	bool micro = id >= ANCHORS;
	int parent = micro ? int(INSTANCE_CUSTOM.x) : id;
	int hub = parent % HUBS;
	seed = INSTANCE_CUSTOM.z;
	vec4 port = route(hub);
	vec4 source = read_site(parent);
	vec4 bond = micro ? wiring(int(INSTANCE_CUSTOM.w)) : vec4(0.0);
	center = micro ? bud(parent, bond, seed) : anchor(id);
	float depth = depth_light(center);
	float start = micro ? size_at(bond.w) : (primary_site ? 1.0 : size_at(route(id).w));
	float near_light = charge(center);
	activation = 0.66 * near_light + source.w + 0.17 * sq(sin(motion.y * 1.14 + seed * 25.0));
	activation += 2.2 * start * (1.0 - start);
	rank = primary_site ? 1.0 : (micro ? 0.0 : 0.5);
	tool = primary_site ? port.y : 0.0;
	float r = primary_site ? hub_radius(id, tool) : mix(0.014, 0.030, seed);
	if (micro) {
		r = mix(0.0058, 0.015, seed);
	}
	if (!primary_site) {
		r *= (1.0 + 0.16 * activation * (1.0 - rank)) * (1.0 + (1.0 - detail) * 0.21);
	}
	r *= start * aperture_clearance(center);
	r *= smoothstep(0.33, 0.64, deployment - 0.15 * (1.0 - rank));
	if (micro) { r *= 1.0 - smoothstep(0.32, 0.82, form.w); }
	local = primary_site ? transpose(port_basis(id, center)) * VERTEX : VERTEX;
	VERTEX = center + VERTEX * r;
	cover = 0.39 + 0.61 * depth;
	lamp = illumination(center, hub);
	lamp += illumination(center, (hub + 1) % HUBS) * 0.77;
	float copper = 0.66 * step(0.94, seed) * (1.0 - rank);
	ceramic = mix(COBALT, primary.rgb, 0.34 + 0.19 * seed + 0.25 * depth + 0.13 * activation);
	ceramic = mix(ceramic, GOLD, max(copper, tool));
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 r = reflect(-VIEW, n);
	float ndv = saturate(dot(n, VIEW));
	float key = saturate(dot(n, normalize(vec3(-0.42, 0.71, 0.55))));
	float accent = pow(saturate(dot(r, normalize(vec3(-0.47, 0.72, 0.52)))), 12.0);
	float lip = pow(saturate(dot(r, normalize(vec3(0.57, -0.74, -0.53)))), 5.0);
	vec3 paint = metal(n, VIEW, center, 0.19, tool * 0.73);
	vec3 highlight = mix(ICE, CHAMPAGNE, tool);
	float lit = 0.071 + 0.54 * key + 0.26 * lip;
	vec3 color = paint * (0.83 - rank * 0.16) + ceramic * (lit + 0.21 * activation) * (1.0 - rank * 0.77);
	color += highlight * (1.07 * accent + lip * 0.19);
	color += lamp * (0.09 + 0.39 * sq(1.0 - ndv) + 0.32 * accent);
	if (rank > 0.9) {
		// A second, miniature optic lives behind the split shell of each hub.
		float t = motion.y * (0.72 + seed * 0.36);
		vec2 xy = turn(t + seed * TAU) * local.xy;
		float d = length(xy);
		float a = atan(xy.y, xy.x + 0.00001);
		float open = 0.32 + 0.05 * activation + 0.15 * tool;
		float rim = stripe(d - open, 0.037);
		float curl = cos(4.0 * a - 5.0 * d + t);
		float pupil = bell(d / (0.103 + 0.054 * tool));
		float orbit = stripe(d - 0.58 - 0.029 * curl, 0.017);
		float face = smoothstep(0.32, 0.74, local.z);
		rim *= face;
		pupil *= face;
		orbit *= face;
		color *= 1.0 - 0.78 * face * (1.0 - smoothstep(open, open + 0.12, d));
		color += ceramic * face * (0.17 * (0.5 + 0.5 * curl) + rim * 0.72 + 0.49 * orbit);
		color += highlight * (0.42 * rim + 1.65 * pupil + 0.29 * face * bell(d / 0.31));
		color += ceramic * (0.55 * activation + 0.49 * tool) * bell((d - open) * 5.1);
	}
	ALBEDO = aerial(color * mix(cover, 1.0, tool), center, tool);
}
