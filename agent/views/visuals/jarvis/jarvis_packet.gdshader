shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque;

#include "jarvis_sites.gdshaderinc"

varying vec3 tint;
varying float power;

void vertex() {
	int id = INSTANCE_ID % HUBS;
	int lane = INSTANCE_ID / HUBS;
	vec4 packet = signal_at(id, lane);
	vec3 tip = anchor(id);
	vec3 p = nerve(tip, id, packet.x);
	vec3 axis = safe_unit(nerve(tip, id, packet.x + 0.004) - p);
	float size = lane == 1 ? 0.049 : 0.025;
	size *= packet.w * smoothstep(0.39, 0.72, deployment);
	size *= 0.58 + 0.42 * smoothstep(0.0, 0.10, min(packet.x, 1.0 - packet.x));
	VERTEX = p + (VERTEX + axis * (0.49 * dot(axis, VERTEX))) * size;
	tint = packet_color(packet);
	power = packet.w * (lane == 1 ? 1.5 : 1.0);
}

void fragment() {
	float spot = saturate(dot(VIEW, normalize(NORMAL)));
	ALBEDO = finish_light(tint * (1.27 + power) + vec3(1.23 * spot * spot));
}
