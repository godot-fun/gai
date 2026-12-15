shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

#include "jarvis_sites.gdshaderinc"

// Billboards carry only scattered light. Their centers are placed inside
// the opaque meshes, so the depth test protects every near-facing surface.
varying vec3 tint;
varying vec2 local;
varying float energy;
varying float ray;
varying vec2 aperture;

void vertex() {
	int id = INSTANCE_ID % HUBS;
	int layer = INSTANCE_ID / HUBS;
	vec3 tip = anchor(id);
	vec4 port = route(id);
	vec4 back = signal_at(id, 1);
	vec4 packet = layer == 2 ? back : signal_at(id, 0);
	vec3 origin = tip;
	float spread;
	if (layer == 0) {
		float excited = read_site(id).w + attention(tip);
		tint = mix(primary.rgb, GOLD, port.y);
		energy = 0.19 + 0.32 * excited + 0.54 * port.x;
		energy += back.w * bell((1.0 - back.x) * 8.0);
		ray = 0.15 * excited + port.x * (0.41 + 0.28 * sin(port.w * 3.54));
		spread = (0.21 + 0.011 * cos(float(id) * PI)) * (1.0 + 0.34 * port.y);
	} else {
		origin = nerve(tip, id, packet.x);
		tint = packet_color(packet);
		float returning = float(layer == 2);
		energy = packet.w * (0.38 + 0.57 * returning);
		ray = packet.w * (0.16 + 0.69 * returning);
		spread = (0.14 + 0.092 * returning) * packet.w;
	}
	energy *= (0.57 + 0.43 * depth_light(origin)) * smoothstep(0.46, 0.75, deployment);
	local = VERTEX.xy * 2.0;
	VERTEX = origin + vec3(local * spread, 0.0);
	aperture = VERTEX.xy / (1.0 - VERTEX.z / camera_distance);
}

void fragment() {
	float r = length(local);
	float envelope = exp2(-3.1 * r * r) * (1.0 - smoothstep(0.52, 1.0, r));
	float core = exp2(-6.2 * r);
	float beam = stripe(local.y, 0.011) * ray * (1.0 - smoothstep(0.09, 0.984, r));
	float glow = energy * (0.21 * envelope + 0.48 * core + 0.93 * beam);
	float radius = length(aperture);
	float limit = smoothstep(optics.x * 0.71, optics.x, radius) * (1.0 - smoothstep(1.21, 1.376, radius));
	ALBEDO = light_theme ? tint * 0.51 : mix(tint, vec3(1.0), 0.61 * beam);
	ALPHA = saturate(glow * limit * (light_theme ? 0.58 : 1.0));
}
