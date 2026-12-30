shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/visuals/abacus/Metal.gdshaderinc"

uniform float phase;
uniform float swing;
uniform vec2 extent;

float ring(float d, float width, float px) {
	return 1.0 - smoothstep(width - px * 0.5, width + px * 0.5, abs(d));
}

vec3 metal(float x, float y) {
	float shine = 0.5 + 0.5 * sin(x * 22.0 + y * 6.4);
	return mix(vec3(0.38, 0.13, 0.034),vec3(1.0, 0.87, 0.49), shine);
}

void fragment() {
	vec2 p = UV * extent - vec2(1.83, 0.17);
	float px = fwidth(p.x);
	vec2 loop = (p - vec2(-0.34, 0.045)) * vec2(0.32, 1.0);
	float link = (length(loop) - 0.103) / max(0.32, length(normalize(loop + 0.00001) * vec2(0.32, 1.0)));
	float alpha = ring(link, 0.021, px);
	vec3 rgb = metal(p.x, p.y) * (0.76 + 0.34 * cos(link * 108.0 + 0.43));
	rgb += vec3(0.44, 0.4, 0.24) * exp(-abs(link + 0.008) * 166.0);
	vec2 q = p + vec2(0.66, -0.095);
	q = mat2(vec2(cos(swing), -sin(swing)), vec2(sin(swing), cos(swing))) * q;
	float cord = ring(q.x, 0.033, px) * step(0.0, q.y) * step(q.y, 1.19);
	rgb = mix(rgb, vec3(0.79, 0.11, 0.045) * (0.9 + 0.23 * sin(q.y * 103.0)), cord);
	alpha = max(alpha, cord);
	vec2 charm = q - vec2(0.0, 0.54);
	float d = length(charm);
	float disc = 1.0 - smoothstep(0.306 - px, 0.306, d);
	vec3 edge = metal(charm.x, charm.y);
	vec3 enamel = mix(vec3(0.32, 0.015, 0.008), vec3(0.89, 0.105, 0.046), 0.67 + 0.83 * charm.y);
	enamel += 0.33 * exp(-length(charm + vec2(0.10, 0.17)) * 13.0);
	vec3 face = mix(enamel, edge, max(smoothstep(0.255, 0.27, d), ring(d - 0.224, 0.005, px)));
	rgb = mix(rgb, face, disc);
	alpha = max(alpha, disc);
	for (int i = 0; i < 2; i++) {
		vec2 stone = q - vec2(0.0, i == 0 ? 0.12 : 0.964);
		float r = length(stone);
		float bead = 1.0 - smoothstep(0.102 - px, 0.102, r);
		vec3 jade = vec3(0.012, 0.41, 0.32) * (0.7 + 3.0 * stone.y + 0.62 * smoothstep(0.067, 0.097, r));
		jade += 0.92 * exp(-length(stone + vec2(0.04, 0.035)) * 43.0);
		rgb = mix(rgb, jade, bead);
		alpha = max(alpha, bead);
	}
	// The lowest strands lag the head. Vary their lengths and cross sections
	// independently, so the silhouette frays as the red silk swings.
	float h = (q.y - 1.085) / 1.78;
	if (h > 0.0 && h < 1.15) {
		float bend = h * h * (0.26 * sin(phase * 1.9 - 2.9 * h) - swing * 1.45);
		float radius = 0.066 + 0.092 * h + 0.044 * h * h;
		float u = (q.x - bend) / radius;
		float warp = u + 0.068 * h * sin(11.4 * u - 5.0 * h + phase * 2.3);
		float strand = stone_noise(vec2(warp * 11.0, 1.1));
		float fiber = (0.5 + 0.5 * cos(warp * 29.5)) * (1.0 - smoothstep(0.035, 0.14, px / radius));
		float hairs = ring(u, 0.84 + 0.24 * strand, px / radius);
		hairs *= 1.0 - smoothstep(0.83 + strand * 0.21, 0.88 + strand * 0.21, h);
		vec3 silk = mix(vec3(0.31, 0.014, 0.018), vec3(1.0, 0.18, 0.072), 0.27 + 0.34 * cos(3.7 * warp + 0.8) + 0.37 * strand + 0.23 * fiber);
		silk += vec3(0.78, 0.46, 0.17) * pow(strand, 8.0);
		rgb = mix(rgb, silk, hairs);
		alpha = max(alpha, hairs);
		float cap = ring(q.x, 0.094, px) * (1.0 - smoothstep(0.105, 0.12, h));
		rgb = mix(rgb, metal(q.x, h) * (0.88 + 0.17 * cos(h * 170.0)), cap);
		alpha = max(alpha, cap);
	}
	COLOR = vec4(rgb, alpha * COLOR.a);
}
