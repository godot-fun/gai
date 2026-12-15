shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque;

#include "jarvis_sites.gdshaderinc"

// Accelerate into a port on an inward stream, or leave it along the last
// tangent on output. A return pulse entrains the fines in its own lane.
varying vec3 paint;
varying float intensity;

void vertex() {
	int hub = INSTANCE_ID % HUBS;
	vec4 seed = INSTANCE_CUSTOM;
	vec3 tip = anchor(hub);
	vec4 request = signal_at(hub, 0);
	vec4 response = signal_at(hub, 1);
	vec4 port = route(hub);
	float travel = motion.w * (0.4 + 0.36 * seed.z) + seed.x;
	float u = fract(travel);
	float scatter = (0.012 + 0.13 * seed.w) * sin(PI * u);
	float start = smoothstep(0.47, 0.74, deployment);
	float phase = TAU * seed.y + u * 14.0 + motion.y;
	float v = u * (1.0 + (0.25 + 0.26 * seed.z) * form.y);
	float end = min(v, 1.0);
	vec3 p = nerve(tip, hub, end);
	vec3 tangent = safe_unit(nerve(tip, hub, end + 0.005) - p);
	vec3 side = safe_unit(cross(tangent, vec3(0.0, 0.0, 1.0)));
	vec3 normal = cross(tangent, side);
	p += tangent * (v - end) * 0.78;
	p += (side * cos(phase) + normal * sin(phase)) * scatter * (1.0 + form.y * end);
	p = clamp_site(p);
	float heat = packet_light(v, request) + packet_light(v, response);
	float light = (0.29 + 0.52 * motion.z + activity.w * 0.41) * (1.0 - 0.88 * behavior.y);
	light += port.x * 0.56;
	float pixel = 2.0 * camera_distance / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	float scale = max(0.8, min(VIEWPORT_SIZE.x, VIEWPORT_SIZE.y) / 975.0);
	float r = pixel * scale * (0.42 + 0.91 * sq(seed.z) + 0.42 * heat);
	r *= start * smoothstep(0.0, 0.12, min(u, 1.0 - u)) * (1.0 - form.w);
	r *= (0.43 + light * 0.63) * aperture_clearance(p);
	float trail = 0.28 + 1.56 * heat + 1.14 * form.y;
	VERTEX = p + (VERTEX + tangent * trail * dot(tangent, VERTEX)) * r;
	float gold = max(smoothstep(0.83, 0.99, seed.w) * 0.91, port.y);
	paint = mix(mix(COBALT, primary.rgb, seed.z), GOLD, gold);
	paint = mix(paint, packet_color(response), response.w * saturate(heat));
	intensity = (0.37 + 0.63 * depth_light(p)) * (0.36 + light * 0.74 + heat * 0.74);
}

void fragment() {
	float facing = saturate(dot(normalize(NORMAL), VIEW));
	vec3 flare = paint * (0.63 + 0.59 * facing) + vec3(0.37 * sq(facing));
	ALBEDO = light_theme ? paint * 0.65 : finish_light(flare * intensity);
}
