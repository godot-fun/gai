shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "res://agent/views/visuals/turing_bloom/Bloom.gdshaderinc"

varying flat vec4 style;
varying flat float width_px;

// Several filaments leave the calyx together, then separate as the tips
// are carried by the current. The last few turn back around the flower.
vec2 tendril(float t, float arm, vec3 dna, vec3 strand, float phase) {
	float sign_x = arm > 2.5 ? -1.0 : 1.0;
	float swing = sin(phase + dna.y * 5.7 - 3.0 * t);
	float stretch = (0.96 + 0.62 * dna.x + 0.4 * strand.y);
	float reach = t * (1.56 - 0.56 * t) * stretch;
	float wrap = (0.64 + 1.38 * dna.z + 0.21 * strand.x) * t;
	float flow = (0.21 + 0.26 * strand.x) * swing * t + 0.08 * sin(2.7 * phase - 7.0 * t);
	float angle = arm * 2.4 + dna.x * 1.46 - 0.57 + sign_x * (wrap + flow) + 0.25 * strand.z;
	reach += 0.065 * t * sin(2.0 * wrap + 5.8 * strand.y - phase);
	return turn(angle) * vec2(reach, 0.0);
}

void vertex() {
	int index = INSTANCE_ID / 36;
	int id = INSTANCE_ID % 36;
	vec4 flower = blooms[index];
	vec4 trait = traits[index];
	float arm = float(id / 6);
	float base = trait.x + 1.82 * arm;
	vec3 dna = variation(base);
	vec3 strand = variation(base + 14.5 * float(id % 6));
	float fade = wither(trait.w);
	float phase = field_time * (0.48 + 0.19 * dna.x) + trait.x;
	float age = smoothstep(-0.42, 1.65, flower.w - 0.4 * strand.x);
	float t = UV.x * (0.32 + age * 0.68) * (1.0 - 0.27 * fade);
	vec2 p = tendril(t, arm, dna, strand, phase);
	vec2 q = tendril(t + 0.003, arm, dna, strand, phase);
	vec2 normal = normalize(vec2(p.y - q.y, q.x - p.x));
	float span = flower.z * (0.0026 + 0.005 * strand.z);
	width_px = max(2.1, span * 2.65);
	float v = trait.x * 0.73;
	vec2 off = normal * (UV.y * 2.0 - 1.0) * width_px;
	VERTEX = project_bloom(vec3(turn(v) * p, 0.0), flower, trait) + turn(v) * off;
	style = vec4(strand.xy, dna.z, age * (1.0 - fade) * (0.35 + 0.54 * strand.z) * (index == 2 ? 1.0 : 0.66));
	if (index == 2 && id < 12) {
		float along = UV.x;
		float offset = 0.49 * (strand.y - 0.5);
		vec2 start = garland(along, offset);
		vec2 axis = garland(along + 0.001, offset) - start;
		vec2 cross_line = normalize(vec2(-axis.y, axis.x));
		width_px *= 1.72;
		VERTEX = start + cross_line * (UV.y * 2.0 - 1.0) * width_px;
		style.w *= smoothstep(0.0, 0.23, age + along - 1.0) * 0.91;
	}
}

void fragment() {
	float t = UV.x;
	float y = (UV.y * 2.0 - 1.0) * width_px;
	float end = smoothstep(0.09, 0.34, t) * (1.0 - smoothstep(0.89, 1.0, t));
	float thin = exp(-1.89 * y * y);
	float haze = exp(-0.23 * y * y);
	float phase = 31.0 * t + 25.0 * style.y - field_time * 1.74;
	float gain = pow(max(0.0, cos(phase)), 7.0) + 0.13;
	float travel = wave(t * 1.68);
	float light = 0.26 + 0.31 * sin(phase * 0.31) + 0.27 * gain + 0.61 * travel;
	float s = max(0.0, light) * (thin * 0.78 + haze * 0.24 + 0.04 * exp(-0.049 * y * y));
	vec3 teal = mix(tissue_color.rgb, vec3(0.22, 0.62, 0.98), style.z);
	vec3 gold = light_mode ? vec3(0.86, 0.38, 0.05) : vec3(1.0, 0.64, 0.18);
	vec3 pigment = mix(teal, gold, smoothstep(0.63, 0.9, style.x));
	if (light_mode) {
		COLOR = vec4(pigment * 0.64, 1.0) * (end * style.w * min(1.0, s) * 0.88);
	} else {
		COLOR = vec4(pigment * 1.32, 0.09) * (end * style.w * s);
	}
}
