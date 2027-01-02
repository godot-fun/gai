shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "res://agent/views/visuals/turing_bloom/Bloom.gdshaderinc"

varying flat vec4 grain;
varying flat float strength;

vec3 stamen(float t, float a, float radius, float h, float age) {
	float r = (0.24 * t + 0.76 * t * t) * radius;
	vec2 p = turn(a + (1.0 - t) * 0.67) * vec2(r, 0.0);
	return vec3(p, h * sin(t * 1.62) * (0.4 + 0.6 * age));
}

void vertex() {
	int index = INSTANCE_ID / 164;
	int id = INSTANCE_ID % 82;
	bool cap = INSTANCE_ID % 164 >= 82;
	vec4 flower = blooms[index];
	vec4 trait = traits[index];
	float i = float(id);
	vec3 dna = variation(i + trait.x);
	float rank = sqrt((0.5 + i) / 82.0);
	float fade = wither(trait.w);
	float opening = smoothstep(0.0, 1.41, flower.w) * (1.0 - fade);
	float a = i * 2.39996 + 0.2 * sin(field_time * 1.2 + dna.z * 4.0);
	float r = rank * (0.125 + 0.155 * dna.y + 0.048 * drive);
	r *= 0.12 + 0.88 * smoothstep(0.01, 0.76, opening);
	float height = (0.16 + 0.13 * dna.x + 0.14 * (1.0 - rank));
	float t = cap ? 1.0 : UV.x;
	vec3 p = pose(stamen(t, a, r, height, opening), trait);
	vec2 pos = project_bloom(p, flower, trait);
	float radius = max(0.68, flower.z * (0.0037 + 0.008 * dna.x)) * (0.61 + 0.39 * opening);
	if (cap) {
		pos += (UV - 0.5) * 6.0 * radius;
	} else {
		vec3 q = pose(stamen(t + 0.01, a, r, height, opening), trait);
		vec2 v = project_bloom(q, flower, trait) - pos;
		pos += normalize(vec2(-v.y, v.x) + vec2(0.000001)) * (UV.y - 0.5) * 2.8;
	}
	VERTEX = pos;
	grain = vec4(dna, float(cap));
	strength = smoothstep(0.09, 0.69, flower.w - 0.22 * dna.y) * (1.0 - fade);
}

void fragment() {
	vec3 gold = light_mode ? vec3(0.82, 0.38, 0.055) : vec3(1.0, 0.55, 0.15);
	float amount;
	vec3 color;
	if (grain.a > 0.5) {
		vec2 p = (UV - 0.5) * 6.0;
		float d = length(p);
		float bead = 1.0 - smoothstep(0.55, 1.05, d);
		float gleam = exp(-3.0 * dot(p + 0.31, p + 0.31));
		float glow = exp(-0.57 * d * d);
		amount = bead * 0.98 + glow * 0.02;
		color = gold * (0.68 + 0.32 * grain.x) * bead + gleam * vec3(1.0, 0.93, 0.45);
		if (!light_mode) color += gold * glow * 0.32;
	} else {
		amount = (1.0 - smoothstep(0.0, 0.5, abs(UV.y - 0.5))) * (0.18 + 0.53 * UV.x);
		color = mix(gold, vec3(1.0, 0.97, 0.79), 0.45) * amount;
	}
	COLOR = vec4(color, amount) * strength;
}
