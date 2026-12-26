shader_type canvas_item;
render_mode blend_premul_alpha, unshaded;

uniform sampler2D light_field : filter_linear, repeat_disable;
uniform sampler2D diffusion : filter_linear, repeat_disable;
uniform sampler2D bloom : filter_linear, repeat_disable;
uniform sampler2D desktop : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform bool night;
uniform vec3 paper : source_color;
varying float fade;

void vertex() {
	fade = COLOR.a;
}

float peak(vec3 v) {
	return max(v.r, max(v.g, v.b));
}

// Preserve glyphs, their counters and the gaps between the words. Reading the
// original screen at multiple scales also catches icons and coloured code.
float room(vec2 uv) {
	vec3 pixel = textureLod(desktop, uv, 0.0).rgb;
	vec3 small = textureLod(desktop, uv, 1.9).rgb;
	vec3 line = textureLod(desktop, uv, 4.0).rgb;
	vec3 block = textureLod(desktop, uv, 5.8).rgb;
	float contrast = peak(abs(pixel - paper));
	float letters = smoothstep(0.082, 0.20, contrast);
	float features = smoothstep(0.009, 0.090, peak(abs(small - pixel)));
	float gap = smoothstep(0.009, 0.076, peak(abs(line - pixel)));
	float density = smoothstep(0.012, 0.074, peak(abs(block - pixel)));
	float panel = smoothstep(0.006, night ? 0.038 : 0.023, contrast);
	return (1.0 - letters) * (1.0 - features * 0.91) * (1.0 - gap * 0.86) *
		(1.0 - density * 0.78) * (1.0 - panel * 0.69);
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
	float a = fade * room(SCREEN_UV) * edges.x * edges.y;
	COLOR = vec4(night ? ink : (vec3(coverage) - ink), coverage) * a;
}
