shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;

#include "jarvis_current.gdshaderinc"

uniform float history[64];
uniform float history_head;

varying vec3 point;
varying vec3 color;
varying float glint;
varying float segment;
varying float band;
varying float response;
varying float progress;

float stream(float u) {
	float index = mod(64.0 + history_head - fract(u) * 63.0, 64.0);
	int j = int(floor(index));
	return mix(history[j % 64], history[(j + 1) % 64], fract(index));
}

vec3 sweep(int id, float a, float v, float scale) {
	float width = id == 0 ? 0.035 : (id == 1 ? 0.013 : 0.019);
	float thickness = id == 0 ? 0.006 : 0.009;
	vec2 section = vec2(width, thickness) * polar(v * TAU);
	return path(id, a, section * scale);
}

void vertex() {
	int id = INSTANCE_ID;
	float u = UV.x;
	float angle = TAU * u;
	float t = motion.y;
	float run = u + ((id == 1 ? -0.023 : 0.019) * t);
	float joint = fract(run * (id == 1 ? 3.0 : 12.0));
	float end = min(joint, 1.0 - joint);
	float open = id == 1 ? (0.073 + 0.045 * behavior.y) : (0.079 + 0.097 * form.z);
	float cap = id == 0 ? 1.0 : smoothstep(open, open + 0.058, end);
	float fault = smoothstep(0.21, 0.89, form.w) * max(0.0, -behavior.z);
	float crack = abs(sin(angle * 1.5 + 0.47 * float(id)));
	cap *= 1.0 - smoothstep(0.21, 0.86, fault) * (1.0 - smoothstep(0.09, 0.29, crack));
	cap = mix(cap, 1.0, smoothstep(0.37, 1.0, form.w) * max(0.0, behavior.z));
	float scale = cap * (1.0 - (id == 0 ? 0.3 * form.z : 0.0)) * (0.86 + 0.26 * detail) * smoothstep(0.07, 0.67, assemble(id));
	float echo = stream(u - t * 0.026);
	float slice = id == 1 ? 1.0 + 0.74 * echo : 1.0;
	point = sweep(id, angle, UV.y, scale * slice);
	vec3 du = sweep(id, angle + 0.001, UV.y, scale * slice) - point;
	vec3 dv = sweep(id, angle, UV.y + 0.001, scale * slice) - point;
	NORMAL = safe_unit(cross(du, dv) * 1e6);
	VERTEX = point;
	glint = crest(id, angle);
	color = track_color(id, angle);
	segment = id == 0 ? u : run;
	band = float(id);
	response = echo + attention(point) + 0.57 * rest_lift(1.0) * glint;
	progress = cap;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	if (dot(n, VIEW) < 0.0) { n = -n; }
	float u = segment;
	float v = UV.y;
	float side = stripe(sin(TAU * v), 0.28);
	float inlay = stripe(cos(TAU * v), 0.22);
	float filament = stripe(abs(sin(TAU * v)) - 0.61, 0.127);
	float lock = 1.0 - smoothstep(0.46, 0.89, progress);
	float ticks = stripe(sin(156.0 * PI * u), 0.24) * detail;
	float trim = stripe(sin(12.0 * PI * u), 0.31);
	float near_side = depth_light(point);
	vec3 paint = metal(n, VIEW, point, 0.26, max(lock, 0.32 * trim));
	vec3 beam;
	if (band < 0.5) {
		paint *= 0.39 + 0.11 * ticks + 0.1 * inlay;
		beam = color * (0.036 + 0.46 * side + 0.25 * filament + 0.12 * inlay);
		beam += glint * mix(color, ICE, 0.51) * (0.099 + 0.46 * side + 0.24 * filament);
	} else {
		paint *= 0.61 + 0.34 * trim;
		beam = color * (side * 0.58 + inlay * 0.49 + glint * 0.43 + 0.13 * ticks);
		beam += CHAMPAGNE * lock * 0.52 + ICE * glint * side * 0.72;
	}
	beam += response * (color * 0.57 + ICE * 0.36) * (0.19 + 0.86 * inlay);
	float fault = smoothstep(0.27, 0.84, form.w) * max(0.0, -behavior.z);
	beam += color * form.w * (0.19 + 0.63 * inlay + side * 0.5);
	beam = mix(beam, FAULT * (0.44 + 0.64 * side + 0.71 * inlay) + CHAMPAGNE * lock * 1.52, fault);
	ALBEDO = aerial((paint + beam) * (0.32 + 0.68 * near_side), point, max(form.z * step(1.5, band), form.w));
}
