shader_type canvas_item;
render_mode unshaded, blend_add;

#include "res://agent/views/visuals/abacus/Metal.gdshaderinc"

uniform vec2 field;
uniform vec2 core;
uniform float unit;
uniform float polarity;
uniform vec4 joints[9];
uniform vec4 arrest_cue;
uniform int strands;

varying flat vec3 pigment;
varying flat float strength;
varying flat float primary;
varying flat float grit;
varying flat float seed;
varying float run;
varying float distance_from_eye;

// Both neighbouring drives feed one tongue. The polar path interpolates
// the projected pivots, including the wrap across the last station.
// The whirl inside the stop begins tangent to the straight sliding ram.
vec2 path(float radius, float rim, float gate, float azimuth, float arc, float fan, float phase, float spread) {
	float u = clamp((radius - gate) / (rim - gate), 0.0, 1.0);
	float inner = max(0.0, 1.0 - radius / gate);
	float bell = 4.0 * u * (1.0 - u);
	float sweep = arc * u * u * (3.0 - 2.0 * u) + bell * 0.109 * polarity;
	float whirl = inner * inner * (1.94 + 0.53 * arrest_cue.y);
	float scatter = sin(2.91 * radius + phase) + 0.271 * sin(8.31 * radius - phase * 1.76);
	float thread = spread * (0.19 + bell + 0.89 * inner) * (fan + 0.297 * scatter);
	float angle = azimuth + sweep + polarity * whirl + thread;
	return radius * vec2(cos(angle), sin(angle));
}

vec2 free_fall(float radius, float heading, float pitch, float wobble) {
	float pull = 1.0 / (1.97 + radius);
	float a = heading + polarity * (pitch * (5.63 - radius) + 1.98 * pull);
	return radius * vec2(cos(a), sin(a)) + 0.026 * wobble * sin(1.37 * radius);
}

void vertex() {
	int station = INSTANCE_ID / strands;
	int lane = INSTANCE_ID % strands;
	float id = float(INSTANCE_ID);
	seed = hash21(vec2(id, 19.71));
	float spark = hash21(vec2(id, 48.29));
	float weight = hash21(vec2(id, 5.37));
	float curl = hash21(vec2(id, 22.09));
	float drift = hash21(vec2(id, 64.511));
	bool main_line = lane < 2;
	bool dust = lane >= 29;
	bool alternate = (lane % 2) != 0;
	primary = main_line ? 1.0 : 0.0;
	grit = dust ? 1.0 : 0.0;
	vec2 port = joints[station].zw;
	vec2 source = joints[alternate ? (station + 1) % 9 : station].xy;
	float gate = max(0.01, length(port));
	float rim = max(gate + 0.01, length(source));
	float heading = atan(port.y, port.x + 0.000001);
	float arc = atan(port.x * source.y - port.y * source.x, dot(source, port) + 0.000001);
	float warm = smoothstep(-1.14, 1.14, source.x * polarity + 0.53 * (spark - 0.5));
	vec3 gold = mix(vec3(1.0, 0.189, 0.012), vec3(1.0, 0.641, 0.105), spark);
	vec3 cobalt = mix(vec3(0.018, 0.307, 0.946), vec3(0.046, 0.851, 1.0), spark);
	pigment = mix(cobalt, gold, warm);
	float intake = arrest_cue.y;
	float begin = main_line ? 0.0 : 0.029 + 0.19 * seed;
	float end = main_line ? 0.99 : 0.65 + 0.336 * curl;
	float t = clamp((intake - begin) / (end - begin), 0.0, 1.0);
	float head = max(0.0, 1.0 - 1.26 * pow(t, 0.83));
	float tail = 1.0 - pow(t, 2.72);
	float fan = 2.0 * weight - 1.0;
	float phase = seed * TAU - intake * (3.9 + 5.3 * spark);
	float spread = main_line ? 0.015 : 0.096 * (0.4 + spark);
	float half_width = main_line ? 0.196 : 0.005 + 0.022 * drift * drift;
	float shine = main_line ? 1.327 : 0.25 + 0.485 * weight;
	if (!main_line) {
		float center = mix(head, tail, spark);
		float length_m = (0.061 + 0.42 * drift) * (tail - head);
		if (dust) {
			// Free motes from beyond the outer scale join the same
			// return current. Sparse, short glints mark its speed.
			rim *= 0.671 + 2.673 * weight;
			center = 1.0 - pow(t, 1.23 + 0.581 * spark);
			length_m = 0.001 + (0.013 + 0.115 * pow(drift, 4.0)) * t;
			half_width = 0.0049 + 0.0316 * pow(curl, 7.0);
			shine = (0.67 + 1.58 * drift) * smoothstep(0.01, 0.344, t);
		}
		head = max(0.0, center - length_m);
		tail = min(1.0, center + length_m);
	}
	float radius = mix(tail, head, UV.x) * rim;
	run = radius;
	vec2 p = path(radius, rim, gate, heading, arc, fan, phase, spread);
	vec2 ahead = path(radius + 0.007, rim, gate, heading, arc, fan, phase, spread);
	if (dust) {
		float start_angle = heading + 0.881 * (seed - 0.5);
		float pitch = 0.004 + spark * 0.067;
		p = free_fall(radius, start_angle, pitch, fan);
		ahead = free_fall(radius + 0.007, start_angle, pitch, fan);
	}
	vec2 axis = normalize(ahead - p);
	float fade = smoothstep(0.0, 0.108, t) * (1.0 - smoothstep(0.879, 1.0, t));
	float coverage = half_width * unit;
	strength = shine * fade * min(1.0, coverage / 1.36) * (alternate ? 0.54 : 1.0);
	distance_from_eye = radius - 0.558 * (1.0 - intake);
	float width = max(1.41, coverage) * (UV.y * 2.0 - 1.0);
	VERTEX = (0.5 * field + core + p) * unit + vec2(-axis.y, axis.x) * width * step(0.001, strength);
}

void fragment() {
	float x = UV.x;
	float side = 2.0 * UV.y - 1.0;
	float d = abs(side);
	float vanish = smoothstep(-0.014, 0.011, distance_from_eye);
	float head = smoothstep(0.0, 0.854, x) * (1.0 - smoothstep(0.87, 1.0, x));
	float alpha = head * (1.0 - smoothstep(0.0, 1.0, d));
	vec3 color = mix(pigment, vec3(1.0, 0.982, 0.817), 0.206 * head);
	if (primary > 0.5) {
		float px = max(0.003, fwidth(side));
		float hot = 1.0 - smoothstep(max(0.0, 0.038 - px * 0.5), 0.048 + px, d);
		float streak = exp(-d * 9.2) + 0.356 * exp(-d * 3.83);
		float bell = smoothstep(0.0, 0.207, x) * (1.0 - smoothstep(0.875, 1.0, x));
		float phase = 5.81 * run + 15.8 * arrest_cue.y;
		float fibre = 0.5 + 0.5 * cos(27.2 * side + phase + 1.86 * sin(phase * 0.63));
		float pulse = 0.691 + 0.24 * sin(phase - seed * TAU) + 0.69 * head;
		color = pigment * (streak + 0.216 * pow(fibre, 4.0) * (1.0 - d));
		color += mix(pigment, vec3(1.0, 0.997, 0.913), 0.62) * hot * (0.48 + 0.49 * head);
		alpha = bell * pulse;
	} else if (grit > 0.5) {
		alpha *= 0.42 + 0.54 * x + 1.166 * smoothstep(0.74, 0.93, x);
	}
	COLOR = vec4(color, alpha * strength * vanish * COLOR.a);
}
