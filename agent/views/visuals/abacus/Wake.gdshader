shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

#include "res://agent/views/visuals/abacus/Metal.gdshaderinc"

uniform sampler2D spine : filter_linear, repeat_disable;
uniform bool jade;
uniform float phase;
uniform float energy;
uniform vec2 boundary;
varying vec2 location;
uniform float flare;
uniform bool daylight;

// The spine is sampled by length rather than by screen distance. The
// water can bank in front of a few scales, then return behind the tail.
void vertex() {
	float u = UV.x * 1.124;
	float s = (min(1.0, u) * 127.0 + 0.5) / 128.0;
	vec4 sample_point = textureLod(spine, vec2(s, 1.0 / 6.0), 0.0);
	vec3 p = sample_point.xyz;
	float zoom = sample_point.a;
	vec3 tangent = textureLod(spine, vec2(s, 0.5), 0.0).xyz;
	vec2 axis = tangent.xy / max(0.001, length(tangent.xy));
	vec2 normal = vec2(-axis.y, axis.x);
	float f = u * 15.61 - phase * 1.83;
	float t = UV.y * 2.0 - 1.0;
	float w = smoothstep(0.04, 0.34, u);
	float extension = max(0.0, u - 1.0) * 14.0;
	p.xy -= axis * extension * zoom;
	p.xy += normal * zoom * (0.19 * sin(f) * w + t * (1.19 + 0.36 * w) + 0.096 * extension * extension * sin(f));
	p.z += -0.67 + 0.76 * cos(f * 0.65) * w + t * 0.24;
	location = p.xy;
	VERTEX = CAMERA_VISIBLE_LAYERS == 1u ? vec3(0.0) : p;
}

void fragment() {
	float x = UV.x;
	float v = UV.y * 2.0 - 1.0;
	float hand = jade ? -1.0 : 1.0;
	float wind = x * 12.06 - phase * 1.51 + hand;
	float y = v + 0.21 * sin(wind * 1.24) + 0.08 * cos(wind * 1.59);
	vec2 margin = boundary - abs(location);
	float edge = smoothstep(0.0, 0.079, x) * (1.0 - smoothstep(0.77, 1.0, x));
	edge *= 1.0 - smoothstep(0.65, 1.0, abs(v));
	edge *= smoothstep(0.12, 0.76, min(margin.x, margin.y));
	float band = exp(-5.37 * y * y);
	float core = x * 71.0 - 5.14 * phase;
	float roll = sin(wind * 0.77 + 0.41 * sin(wind * 1.75));
	float fold = 0.35 * cos(wind + y * 7.0) + 0.26 * sin(wind * 2.13 - y * 3.0);
	float fibre = 0.5 + 0.5 * cos(93.2 * (y + 0.16 * fold));
	float flow = stone_noise(vec2(x * 26.0 - 4.38 * phase, 6.0 * y + fold * 2.0));
	float paper = band * (0.32 + 0.58 * fold + 0.18 * fibre) * (0.29 + flow);
	float thread = 0.0;
	float light = 0.0;
	float aa = max(0.0006, fwidth(y));
	for (int i = 0; i < 5; i++) {
		float k = float(i) - 2.0;
		float offset = k * 0.168 * roll + (0.28 + 0.066 * k) * sin(wind + 0.58 * k);
		float z = abs(y - offset - 0.073 * cos(1.74 * wind + k * 0.26));
		float beat = 0.5 + 0.5 * cos(2.2 * wind - 0.36 * phase + k * 1.86);
		float strand = 1.0 - smoothstep(0.0, 0.0064 + aa, z);
		thread += strand * (0.12 + 0.66 * pow(beat, 3.0));
		light += exp(-z * 29.0) * beat * 0.16;
	}
	vec2 cell = vec2(core, (y + 0.04 * sin(x * 31.0)) * 11.0);
	vec2 id = floor(cell);
	vec2 point = (fract(cell) - 0.5) * vec2(0.72, 1.0);
	float mote = smoothstep(0.832, 0.969, hash21(id)) * (1.0 - smoothstep(0.012, 0.28, length(point)));
	mote *= 0.64 + 0.43 * cos(wind * 2.0 + 118.3 * hash21(id));
	float echo = exp(-abs(x - (1.0 - flare)) * 10.0) * flare;
	float shine = thread + mote * 1.37;
	vec3 foil = jade ? vec3(0.217, 1.0, 0.892) : vec3(1.0, 0.735, 0.203);
	vec3 base = jade ? vec3(0.001, 0.551, 0.659) : vec3(0.984, 0.236, 0.042);
	vec3 fire = mix(base, foil, clamp(shine + 0.5 * light + echo, 0.0, 1.0));
	if (daylight) { fire = mix(fire, base * 0.72, 0.43); }
	ALBEDO = mix(fire, vec3(1.0, 0.97, 0.78), smoothstep(0.72, 1.73, shine));
	ALPHA = clamp(edge * (energy * (0.58 * paper + 0.38 * light + 0.88 * shine) + 0.41 * band * echo), 0.0, 0.95);
}
