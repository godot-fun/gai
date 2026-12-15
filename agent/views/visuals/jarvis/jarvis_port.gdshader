shader_type spatial;
render_mode unshaded, depth_draw_opaque, cull_disabled;

#include "jarvis_sites.gdshaderinc"

varying vec3 center;
varying float arm;
varying float material_id;
varying float active;
varying float pulse;
varying float hot;
varying vec3 lamp;

vec3 surface(vec2 uv, float t, float plate, float span, float open) {
	float u = uv.x;
	float v = uv.y;
	if (plate < 3.0) {
		float a = plate * TAU / 3.0 + v * span + 0.61 * u + t;
		float b = (u - 0.5) * (2.06 - 0.25 * open);
		float edge = 1.0 - 0.027 * bell(19.0 * min(v, 1.0 - v));
		float r = (1.067 + 0.12 * open) * cos(b) * edge;
		return vec3(polar(a) * r, sin(b) * 1.036);
	}
	float a = TAU * u + t;
	float r = 1.24 + 0.36 * open + 0.046 * cos(TAU * v);
	float tilt = 0.42 + 0.61 * cos(t * 0.41);
	vec3 p = vec3(polar(a) * r, 0.074 * sin(TAU * v));
	if (plate > 3.5) {
		p.xy *= 1.14;
		tilt -= 1.5;
	}
	p.yz = turn(tilt) * p.yz;
	p.xy = turn(-t * 0.39) * p.xy;
	return p;
}

void vertex() {
	int id = int(INSTANCE_CUSTOM.x);
	float plate = INSTANCE_CUSTOM.y;
	material_id = plate;
	center = anchor(id);
	vec4 port = route(id);
	hot = read_site(id).w + charge(center) * 0.67;
	arm = port.y;
	active = port.x;
	float open = 0.13 * hot + arm;
	float t = motion.y * (0.41 + 0.18 * INSTANCE_CUSTOM.z) + float(id) * 2.39;
	float span = (1.0 - 0.21 * open) * 1.968;
	float r = hub_radius(id, arm);
	r *= aperture_clearance(center) * smoothstep(0.33, 0.64, deployment);
	if (plate > 2.5) {
		r *= smoothstep(0.02, 0.61, arm);
	}
	vec3 p = surface(UV, t, plate, span, open);
	vec3 du = surface(UV + vec2(0.001, 0.0), t, plate, span, open) - p;
	vec3 dv = surface(UV + vec2(0.0, 0.001), t, plate, span, open) - p;
	mat3 pose = port_basis(id, center);
	NORMAL = pose * safe_unit(cross(du, dv) * 10000.0);
	VERTEX = center + pose * p * r;
	lamp = illumination(center, id);
	pulse = 0.5 + 0.5 * sin(port.w * 3.8 + float(id) * 0.71);
}

void fragment() {
	vec3 n = normalize(NORMAL);
	if (dot(VIEW, n) < 0.0) { n = -n; }
	float u = UV.x;
	float v = UV.y;
	float e = min(u, 1.0 - u);
	float edge = min(v, 1.0 - v);
	float inlay = stripe(e - 0.057, 0.024);
	float seam = stripe(edge - 0.073, 0.018);
	float crevice = stripe(e - 0.134, 0.041);
	vec3 tint = mix(primary.rgb, GOLD, arm);
	vec3 pin = mix(ICE, CHAMPAGNE, arm);
	vec3 color = metal(n, VIEW, center, 0.1, max(0.77 * arm, inlay));
	if (material_id < 2.5) {
		color *= 0.68 + 0.31 * arm + 0.39 * seam - 0.48 * crevice;
		color += tint * (inlay * 0.87 + 0.49 * seam + arm * 0.21);
		color += lamp * 0.17 + pin * inlay * (0.22 + 0.65 * hot);
	} else {
		float pulse_arc = pow(0.5 + 0.5 * cos(TAU * u * 3.0), 7.0);
		color += GOLD * (0.32 + 0.32 * pulse + 0.26 * stripe(sin(24.0 * PI * u), 0.23));
		color += CHAMPAGNE * (0.19 + 0.95 * pulse_arc + 0.23 * active);
	}
	ALBEDO = aerial(color * mix(0.39 + 0.61 * depth_light(center), 1.0, arm), center, arm);
}
