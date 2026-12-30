shader_type canvas_item;
render_mode blend_premul_alpha, unshaded;

uniform sampler2D light_field : filter_linear, repeat_disable;
uniform sampler2D diffusion : filter_linear, repeat_disable;
uniform sampler2D bloom : filter_linear, repeat_disable;
uniform bool night;
varying float fade;

void vertex() {
	fade = COLOR.a;
}

float peak(vec3 v) {
	return max(v.r, max(v.g, v.b));
}

void fragment() {
	vec3 core = texture(light_field, UV).rgb;
	vec3 veil = texture(diffusion, UV).rgb;
	vec3 wide = texture(bloom, UV).rgb;
	vec3 light = core + (veil * 0.18 + wide * 0.17) * (night ? 1.0 : 0.13);
	float value = max(peak(light), 0.001);
	vec3 ink = night ? light * (1.16 / (1.0 + 0.30 * value)) : light;
	ink = clamp(ink, vec3(0.0), vec3(1.0));
	float coverage = peak(ink);
	// A percentage alone leaves a bright cut at the side of a narrow panel.
	vec2 feather = max(vec2(0.034, 0.076), 22.0 * fwidth(UV));
	vec2 edges = smoothstep(vec2(0.0), feather, min(UV, 1.0 - UV));
	float a = fade * edges.x * edges.y;
	COLOR = vec4(night ? ink : (vec3(coverage) - ink), coverage) * a;
}
