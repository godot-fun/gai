#include "res://agent/views/visuals/matrix_rain/MatrixPaper.gdshaderinc"

uniform sampler2D glyph_atlas : filter_linear_mipmap, repeat_disable;
uniform float atlas_grid = 16.0;
uniform float cell_pixels = 64.0;
uniform float elapsed = 0.0;
uniform float reasoning = 0.0;
uniform float answer = 0.0;
uniform float reply_pulse = 0.0;
uniform float exit_phase = 0.0;
uniform float light_mode = 0.0;

float hash21(vec2 p) {
	vec3 p3 = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// Let both bright strokes and the gaps between lines stay readable. The second
// footprint covers a paragraph even when the camera passes a very bright tip.
vec4 composite(vec3 rgb, float alpha, vec2 uv, vec2 pixel) {
	float power = max(rgb.r, max(rgb.g, rgb.b));
	// Overlapping columns must leave the empty lake and the gaps between
	// characters transparent. Reject sub-visible light before reading the screen.
	float brightness = power * alpha;
	if (brightness < 0.006) {
		discard;
	}
	float nearby = dot(textureLod(paper, uv, 5.25).rgb, vec3(0.25, 0.6, 0.15));
	float paragraph = smoothstep(0.012, 0.075, abs(nearby - paper_value(uv)));
	float weight = alpha * smoothstep(0.006, 0.022, brightness) * ink_space(uv, pixel) * (1.0 - 0.84 * paragraph);
	float opacity = min(power * 1.3, 1.0) * weight;
	vec3 neon = rgb * weight;
	vec3 ink = rgb * 0.43 * opacity / max(0.001, power);
	return mix(vec4(neon, opacity * 0.22), vec4(ink, opacity), light_mode);
}
