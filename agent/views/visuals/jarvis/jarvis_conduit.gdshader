shader_type spatial;
render_mode unshaded, depth_draw_opaque, cull_disabled;

#include "jarvis_sites.gdshaderinc"

uniform bool secondary;
varying vec3 point;
varying vec3 source_light;
varying float depth;
varying float work;
varying float firing;
varying float strand;
varying float station;
varying float seed;

vec3 branch(vec3 a, vec3 b, float t, float phase) {
	vec3 normal = safe_unit(cross(b - a, a + vec3(0.0, 0.0, 0.14)));
	vec3 curl = normal * sin(phase + 1.43 * t) + safe_unit(a + b) * 0.35;
	float length_ab = length(b - a);
	float bow = sin(PI * t) * length_ab;
	vec3 arc = safe_unit(a + b) * (0.21 * smoothstep(0.44, 1.2, length_ab));
	vec3 p = mix(a, b, t) + (curl * 0.27 + arc) * bow;
	return mix(p, clamp_site(p), sin(PI * t));
}

void vertex() {
	int root = int(INSTANCE_CUSTOM.x);
	int tip = int(INSTANCE_CUSTOM.y);
	int hub = root % HUBS;
	seed = INSTANCE_CUSTOM.w;
	strand = INSTANCE_CUSTOM.z;
	float u = UV.x;
	vec3 a = anchor(root);
	vec3 b = anchor(tip);
	vec4 port = route(hub);
	vec4 outflow = signal_at(hub, 0);
	vec4 back = signal_at(hub, 1);
	float phase = TAU * seed + 0.57 * motion.y;
	if (secondary) {
		point = branch(a, b, u, phase);
	} else {
		point = nerve(a, root, u);
	}
	vec3 ahead = secondary ? branch(a, b, u + 0.002, phase) : nerve(a, root, u + 0.002);
	vec3 axis = safe_unit(ahead - point);
	vec3 radial = safe_unit(vec3(point.xy, 0.0));
	vec3 side = safe_unit(cross(axis, secondary ? vec3(0.0, 0.0, 1.0) : vec3(radial.xy * 0.08, 1.0)));
	vec3 up = cross(axis, side);
	float helix = motion.y * 0.88 + u * 16.0 + strand * TAU * 0.25 + 0.33 * sin(7.1 * u + phase);
	float sleeve = sin(PI * u);
	float taper = 0.79 + 0.49 * (1.0 - u);
	float r = secondary ? (0.0029 + 0.0043 * seed) : (0.0174 + 0.0043 * cos(phase)) * taper;
	work = port.y;
	if (strand > 0.5) {
		vec3 direction = side * cos(helix) + up * sin(helix);
		float width = r + (0.013 + 0.015 * seed + 0.012 * work) * sleeve;
		point += direction * width * smoothstep(0.0, 0.075, min(u, 1.0 - u));
		r *= (0.246 + 0.095 * seed) * (1.0 - smoothstep(0.4, 0.94, form.w));
	}
	r *= (1.0 + 0.21 * work + 0.14 * activity.w) * (1.0 + 0.13 * (1.0 - detail));
	r *= smoothstep(0.26, 0.53, deployment - (secondary ? 0.11 : 0.0));
	if (secondary) {
		r *= aperture_clearance(point) * size_at(route(tip).w);
		r *= 1.0 - 0.87 * smoothstep(0.41, 0.93, length(b - a));
		r *= 1.0 - smoothstep(0.31, 0.89, form.w);
		if (root >= HUBS) { r *= size_at(route(root).w); }
	} else {
		// Taper the unseen segment inside the mantle.
		r *= smoothstep(optics.x * 0.48, optics.x * 0.89, length(point));
	}
	float collar = secondary ? 0.0 : (bell((u - 0.82) * 38.0) + bell((u - 0.19) * 33.0));
	r *= 1.0 + 0.32 * collar;
	NORMAL = safe_unit(side * cos(TAU * UV.y) + up * sin(TAU * UV.y));
	VERTEX = point + NORMAL * r;
	depth = 0.27 + 0.73 * depth_light(point);
	if (secondary) {
		float s = sin(phase - 2.1 * motion.w + 3.2 * u);
		firing = 0.09 * smoothstep(0.36, 0.99, s);
		firing += read_site(tip).w * u + (1.0 - u) * read_site(root).w;
		source_light = illumination(point, hub) * 0.63;
	} else {
		float outgoing = packet_light(u, outflow);
		float incoming = packet_light(u, back);
		firing = outgoing + incoming;
		source_light = packet_color(outflow) * outgoing + packet_color(back) * incoming;
	}
	station = collar;
}

void fragment() {
	float u = UV.x;
	float v = UV.y;
	float t = motion.w;
	vec3 n = normalize(NORMAL);
	if (dot(n, VIEW) < 0.0) { n = -n; }
	float helix = sin(TAU * (v + 2.27 * u - 0.27 * t) * 2.0 + seed * 4.7);
	float core = stripe(helix, 0.19);
	float rib = stripe(sin(94.25 * u - TAU * v), 0.38);
	float curl = 0.5 + 0.5 * cos(TAU * (u * 1.67 - t * 0.77) + seed * 14.0);
	float sparkle = sq(sq(curl));
	vec3 tint = mix(COBALT, primary.rgb, 0.45 + 0.48 * seed);
	tint = mix(tint, GOLD, work);
	float brass = max(station, 0.67 * work);
	vec3 color = metal(n, VIEW, point, 0.18, brass);
	if (secondary) {
		color = color * 0.62 + tint * (0.11 + 0.17 * sparkle + 0.49 * firing);
		color += tint * (0.14 + 0.16 * firing) * core;
	} else if (strand > 0.5) {
		float trace = smoothstep(0.18, 1.0, strand * 0.25);
		color *= 0.72;
		color += tint * (0.095 + trace * 0.24 + sparkle * (0.21 + 0.11 * motion.z));
		color += mix(tint, ICE, 0.41) * (0.21 + sparkle * 0.31) * core;
	} else {
		color *= (0.83 - 0.27 * rib * detail) * (0.62 + 0.38 * smoothstep(0.12, 0.3, u));
		color += tint * (0.10 + 0.69 * core + 0.11 * sparkle);
		color += CHAMPAGNE * station * (0.27 + 0.28 * rib);
		color += tint * core * (0.37 * sparkle + 0.83 * work + 0.33 * motion.z);
	}
	float ret = bell((u - (1.0 - 1.46 * form.w)) * 8.0) * smoothstep(0.0, 0.14, form.w);
	color += (ICE + primary.rgb) * ret * 0.84;
	float seal = form.w * form.w;
	if (!secondary) {
		color += primary.rgb * seal * (0.28 + 0.57 * core);
	}
	float ao = smoothstep(0.006, 0.114, min(1.0 - u, u));
	color *= (0.53 + 0.47 * ao) * mix(depth, 1.0, work);
	color += source_light * (0.24 + 0.27 * core) + vec3(0.051 * firing * firing);
	ALBEDO = aerial(color, point, work);
}
