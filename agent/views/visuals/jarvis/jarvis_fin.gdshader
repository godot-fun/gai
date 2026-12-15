shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;

#include "jarvis_sites.gdshaderinc"

// One folded, closed fin grows along the underside of each main nerve.
// Both ends follow its socket even while the arm swings out of plane.
varying vec3 point;
varying vec3 lamp;
varying float sector;
varying float warm;
varying float impulse;
varying float ridge;

vec3 fin(vec3 tip, int id, vec2 uv, float flex, float fan, float current) {
	float v = cos(uv.y * TAU);
	float u = uv.x;
	float bulge = max(0.0, sin(PI * u));
	u += (0.061 * v + 0.055 * sq(v)) * bulge;
	vec3 p = nerve(tip, id, u);
	vec3 axis = safe_unit(nerve(tip, id, u + 0.002) - p);
	vec3 side = safe_unit(cross(axis, vec3(0.0, 0.0, 1.0)));
	vec3 up = cross(side, axis);
	float angle = flex + 0.89 * u - 0.33 + 0.38 * current;
	vec3 span = side * cos(angle) + up * sin(angle);
	vec3 normal = up * cos(angle) - side * sin(angle);
	float sweep = sin(PI * (u * 0.81 + 0.19 * u * u));
	float width = fan * max(0.0, sweep) * (1.24 - 0.54 * u);
	// Fold the leading edge under the iris when the socket dives inward.
	float clearance = length(p.xy) / (1.0 - p.z / camera_distance) - optics.x * 0.71;
	float reach = 0.49 * max(0.0, clearance);
	width *= reach * inversesqrt(max(0.000001, sq(reach) + sq(width)));
	float camber = (0.29 * (1.0 - sq(v)) + 0.066 * sin(uv.y * TAU));
	camber += 0.051 * sin(12.0 * v - 3.0 * u + 0.48 * motion.y) + 0.12 * current;
	p += width * (span * (v + 0.52) + normal * camber);
	p.z -= (0.074 + 0.036 * fan) * bulge;
	return mix(p, clamp_site(p), bulge);
}

void vertex() {
	int id = INSTANCE_ID;
	sector = float(id);
	vec3 tip = anchor(id);
	vec4 port = route(id);
	warm = port.y;
	vec4 outbound = signal_at(id, 0);
	vec4 inbound = signal_at(id, 1);
	float out_light = packet_light(UV.x, outbound);
	float in_light = packet_light(UV.x, inbound);
	lamp = out_light * packet_color(outbound) + in_light * packet_color(inbound);
	impulse = out_light + in_light;
	float t = motion.y;
	float seed = sector * 2.39996;
	float flex = sin(seed + t * 0.86) * 0.46 + 0.31 * form.y - 0.28 * form.x;
	flex = mix(flex, -0.26, form.w);
	float crest = 0.5 + 0.5 * cos(2.1 * motion.w - 3.7 * UV.x - sector * PI / 3.0);
	ridge = sq(sq(crest));
	float primary_fin = 0.5 + 0.5 * cos(sector * PI);
	float leader = float(id % 4 == 3);
	float fan = 0.093 + 0.064 * primary_fin + 0.105 * leader * form.y;
	fan *= 0.87 + 0.13 * sin(t * 1.67 + seed);
	fan *= 0.85 + 0.3 * form.x + 0.29 * form.y - 0.53 * form.z + 0.83 * warm;
	float lift = rest_lift(0.12 + 0.49 * UV.x);
	fan *= smoothstep(0.36, 0.69, deployment) * (1.0 - 0.64 * behavior.y + 1.04 * lift);
	flex += 0.38 * lift * (primary_fin - 0.55);
	ridge = max(ridge, lift * primary_fin);
	float petals = 0.047 + 0.137 * primary_fin;
	fan = mix(fan, petals * smoothstep(0.35, 0.67, deployment), form.w);
	float current = (ridge * 0.49 + impulse * 0.54 + 0.41 * activity.w) * (1.0 - form.w);
	point = fin(tip, id, UV, flex, fan, current);
	vec3 du = fin(tip, id, UV + vec2(0.001, 0.0), flex, fan, current) - point;
	vec3 dv = fin(tip, id, UV + vec2(0.0, 0.001), flex, fan, current) - point;
	NORMAL = safe_unit(cross(du, dv) * 1e6);
	VERTEX = point;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	if (dot(n, VIEW) < 0.0) { n = -n; }
	float v = cos(TAU * UV.y);
	float u = UV.x;
	float d = abs(v);
	float along = 1.0 - smoothstep(0.37, 0.5, abs(u - 0.5));
	float lip = stripe(d - 0.94, 0.042);
	float line = stripe(v - 0.67, 0.038);
	float rib = v * 4.0 + u * 1.8 - 0.48 * sq(u) - 0.46 * motion.w;
	float grain = stripe(sin(PI * rib), 0.34) * detail;
	float barb = stripe(sin(PI * (27.0 * u - v * 5.5)), 0.24) * detail;
	float flash = saturate(0.65 * ridge + 0.74 * impulse + 0.56 * charge(point));
	float rim = 1.0 - saturate(dot(n, VIEW));
	float gold = max(warm, 0.34 * sq(sq(0.5 + 0.5 * cos(sector * PI / 3.0 - 0.66 * motion.y))));
	vec3 tint = mix(COBALT, primary.rgb, 0.26 + 0.53 * sq(d) + 0.21 * flash);
	tint = mix(tint, GOLD, gold);
	vec3 color = metal(n, VIEW, point, 0.083, gold) * (0.46 + 0.22 * v + 0.22 * grain);
	color += tint * (0.065 + 0.22 * d + 0.19 * rim + grain * 0.147) * (0.75 + flash);
	color *= (1.0 - 0.42 * barb * smoothstep(0.61, 0.94, v)) * (0.57 + 0.43 * along);
	color += mix(tint, ICE, 0.37) * (lip * (0.51 + 0.9 * flash) + 0.52 * line) * along;
	color += lamp * (0.24 + 0.51 * lip + 0.12 * grain);
	float tip = stripe(v + 0.48 - u * 0.22, 0.048) + 0.51 * stripe(v + 0.68, 0.024);
	color += mix(tint, CHAMPAGNE, 0.71) * tip * (0.29 + 0.49 * ridge + 0.35 * form.w) * along;
	color += primary.rgb * form.w * (0.61 * lip + 0.29 * grain + 0.21 * d);
	color *= mix(0.43 + 0.57 * depth_light(point), 1.0, warm);
	ALBEDO = aerial(color, point, warm);
}
