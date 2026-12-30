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

vec4 composite(vec3 rgb, float alpha) {
	float power = max(rgb.r, max(rgb.g, rgb.b));
	// Overlapping columns must leave the empty lake and the gaps between
	// characters transparent.
	float brightness = power * alpha;
	if (brightness < 0.006) {
		discard;
	}
	float weight = alpha * smoothstep(0.006, 0.022, brightness);
	float opacity = min(power * 1.3, 1.0) * weight;
	vec3 neon = rgb * weight;
	vec3 ink = rgb * 0.43 * opacity / max(0.001, power);
	return mix(vec4(neon, opacity * 0.22), vec4(ink, opacity), light_mode);
}
