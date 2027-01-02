shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "res://agent/views/visuals/turing_bloom/Bloom.gdshaderinc"

varying flat vec4 tone;
varying flat float sharpness;

void vertex() {
	int index = INSTANCE_ID / 392;
	int id = INSTANCE_ID % 392;
	vec4 flower = blooms[index];
	vec4 trait = traits[index];
	float seed = float(id) + trait.x * 137.0;
	vec3 dna = variation(seed);
	vec3 shape = variation(seed + 155.7);
	float fade = wither(trait.w);
	float scale = flower.z;
	float age = smoothstep(0.0, 1.34, flower.w);
	vec2 origin = project_bloom(vec3(0.0), flower, trait);
	float phase = field_time * 0.51 + dna.z * TAU;
	float angle = shape.x * TAU + 0.25 * cos(phase);
	float width;
	float gain;
	vec2 center;
	vec3 cool = mix(tissue_color.rgb, vec3(0.28, 0.37, 1.0), shape.y);
	vec3 gold = light_mode ? vec3(0.98, 0.48, 0.04) : vec3(1.0, 0.61, 0.205);
	vec3 pigment = mix(cool, gold, smoothstep(0.42 - 0.2 * pattern_mix, 0.83, dna.x));
	sharpness = 0.0;
	if (id < 8) {
		// Soft reflected light on the calyx and in the folds near the heart.
		bool heart = id <= 1;
		float radius = 0.69 * age;
		center = heart ? project_bloom(pose(vec3(0, 0, 0.21), trait), flower, trait)
			: origin + scale * turn(angle) * vec2(radius, 0);
		width = scale * (heart ? (id == 0 ? 0.60 : 0.29) : 1.37);
		gain = (heart ? 0.19 : 0.065) * (1.0 + drive * 0.59) * (1.0 - fade);
		pigment = heart ? mix(gold, vec3(1.0, 0.19, 0.08), float(id == 0)) : cool;
	} else {
		bool burst = id >= 304;
		float progress = fract(dna.z + field_time * (0.068 + 0.076 * shape.z));
		float flight = burst ? clamp(max(dissolve, abs(trait.w)) * 1.13 - 0.15 * shape.z, 0.0, 1.0) : progress;
		float near = smoothstep(0.9, 1.0, shape.y);
		float radial = burst ? (1.0 - pow(1.0 - flight, 2.0)) * (0.72 + dna.x * 1.53) : (0.27 + 1.62 * dna.y + 0.44 * progress) * age;
		vec2 p = turn(angle + 0.36 * flight) * vec2(radial, 0.0);
		p += vec2(0.12 * sin(5.0 * flight + phase) * flight, -0.54 * flight * flight);
		center = origin + scale * p;
		float flicker = 0.55 + 0.45 * cos(phase * 4.1 + 23.5 * shape.y);
		float size = 0.35 + pow(dna.x, 3.0);
		width = max(3.2, scale * (0.034 * size + 0.106 * near)) * (0.93 + 0.24 * flicker);
		gain = (0.24 + shape.z * 0.76) * (0.28 + 0.81 * flicker) * (1.0 + drive * 0.5);
		gain *= smoothstep(0.0, 0.23, flight) * (1.0 - smoothstep(0.6, 1.0, flight));
		gain *= burst ? 1.96 : 1.0 - fade;
		if (burst) pigment = mix(pigment, gold, 0.72);
		sharpness = 1.0 - near;
		if (index == 2 && id < 186) {
			center = garland(flight, (shape.y - 0.5) * 0.63);
			center += vec2(sin(phase), cos(phase + 1.4)) * scale * 0.17 * shape.x;
			pigment = mix(cool, gold, smoothstep(0.24, 0.69, shape.z));
			gain *= smoothstep(0.08, 0.76, age) * 1.42;
			width *= 0.92;
		}
		if (breeze.w > 0.002) {
			vec2 delta = center - breeze.xy;
			float gust = breeze.w * exp(-2.35 * dot(delta, delta) / (breeze.z * breeze.z));
			center += (0.94 * delta + 0.45 * vec2(-delta.y, delta.x)) * gust;
			gain *= 1.0 + 3.0 * gust;
			pigment = mix(pigment, gold, gust);
		}
	}
	VERTEX = center + (UV - 0.5) * width;
	tone = vec4(pigment, gain * age);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = dot(p, p);
	float halo = exp(-4.7 * d) * (1.0 - smoothstep(0.85, 1.0, d));
	float core = exp(-42.0 * d);
	float intensity = mix(halo, core * 1.38 + halo * 0.24, sharpness) * tone.a;
	if (light_mode) {
		COLOR = vec4(tone.rgb * 0.73, 1.0) * min(0.78, intensity * (0.34 + 0.64 * sharpness));
	} else {
		COLOR = vec4(tone.rgb * intensity + vec3(0.37 * core * sharpness * intensity), 0.0);
	}
}
