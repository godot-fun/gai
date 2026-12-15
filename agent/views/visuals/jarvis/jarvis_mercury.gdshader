shader_type spatial;
render_mode unshaded, depth_draw_opaque, cull_disabled;

#include "jarvis_sites.gdshaderinc"

// A moving cross section of two smoothly joined fields. Above the pinch the
// front becomes a separate droplet. The reverse operation absorbs a response.
varying vec3 point;
varying float warm;
varying float head;
varying float heat;
varying float age;

float union_field(float a, float b, float smoothing) {
	float h = saturate(0.5 + 0.5 * (b - a) / smoothing);
	return mix(b, a, h) - smoothing * h * (1.0 - h);
}

float section(float u, float v, float t, float throat, float drop, float front) {
	float film = 0.057 + 0.012 * cos(v * 3.0 + t + u * 11.0) + 0.008 * sin(7.0 * u - 3.0 * t + v * 2.0);
	float contact = sq((u - 0.136) / throat) - 1.0;
	float lobe = sq((u - front) / 0.118) + 1.0 - drop * 2.0;
	float level = -union_field(contact, lobe, 0.68);
	return film * sqrt(max(0.0, level));
}

void vertex() {
	int hub = INSTANCE_ID;
	vec3 tip = anchor(hub);
	vec4 outbound = signal_at(hub, 0);
	vec4 inbound = signal_at(hub, 1);
	vec4 packet = inbound.w > 0.0 ? inbound : outbound;
	vec4 port = route(hub);
	age = motion.y * 1.12 + float(hub) * 2.39996;
	float v = TAU * UV.y;
	float u = 0.89 * UV.x;
	float s = smoothstep(0.024, 0.54, packet.x) * (1.0 - smoothstep(0.43, 0.79, packet.x));
	float throat = 0.183 + 0.047 * sin(age) + 0.092 * port.y + 0.061 * s;
	float drop = packet.w * smoothstep(0.16, 0.39, packet.x) * (1.0 - smoothstep(0.59, 0.78, packet.x));
	float gate = smoothstep(0.31, 0.63, deployment) * (1.0 - form.w);
	float radius = section(u, v, age, throat, drop, packet.x) * gate;
	float ahead = section(u + 0.001, v, age, throat, drop, packet.x) * gate;
	float behind = section(u - 0.001, v, age, throat, drop, packet.x) * gate;
	point = nerve(tip, hub, u);
	vec3 step_u = nerve(tip, hub, u + 0.002) - point;
	vec3 axis = safe_unit(step_u);
	vec3 side = safe_unit(cross(axis, vec3(0.0, 0.0, 1.0)));
	vec3 radial = side * cos(v) + cross(axis, side) * sin(v);
	float slope = (ahead - behind) / max(length(step_u), 0.0001);
	NORMAL = safe_unit(radial - axis * slope);
	VERTEX = point + radial * radius;
	warm = port.y;
	head = packet_light(u, packet);
	heat = smoothstep(0.32, 0.51, packet.x) * drop * bell((packet.x - u) * 9.0);
}

void fragment() {
	vec3 n = normalize(NORMAL);
	if (dot(n, VIEW) < 0.0) { n = -n; }
	vec3 r = reflect(-VIEW, n);
	vec3 chrome = metal(n, VIEW, point, 0.032, warm * 0.78);
	vec3 tint = mix(mix(COBALT, primary.rgb, 0.75), GOLD, warm);
	float flow = dot(r.xy, polar(0.49 * age)) + 0.11 * sin(47.0 * UV.x + 0.36 * age);
	float vein = stripe(flow - 0.49, 0.063) + 0.47 * stripe(flow - 0.29, 0.026);
	vec3 liquid = chrome * 0.61 + tint * (0.075 + 0.29 * vein + 0.44 * head);
	liquid += mix(ICE, CHAMPAGNE, warm) * (0.29 * vein + 0.23 * heat) * (0.81 + head);
	ALBEDO = aerial(liquid * (0.54 + 0.46 * depth_light(point)), point, warm);
}
