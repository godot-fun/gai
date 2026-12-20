// Leave a little breathing room around existing ink, including on light paper.
// The canvas back buffer is shared by all passes. Only the overlay alpha changes.
uniform sampler2D paper : hint_screen_texture, filter_linear_mipmap, repeat_disable;

float paper_value(vec2 uv) {
	return dot(textureLod(paper, uv, 0.0).rgb, vec3(0.25, 0.60, 0.15));
}

float ink_space(vec2 uv, vec2 pixel) {
	vec2 d = pixel * 1.35;
	vec4 taps = vec4(paper_value(uv + d), paper_value(uv - d),
		paper_value(uv + vec2(d.x, -d.y)), paper_value(uv + vec2(-d.x, d.y)));
	float center = paper_value(uv);
	float hi = max(center, max(max(taps.x, taps.y), max(taps.z, taps.w)));
	float lo = min(center, min(min(taps.x, taps.y), min(taps.z, taps.w)));
	// Dense cascades of small glyphs can still crowd the gaps between lines.
	// Compare with a wider sample of the page to dim the gaps inside a paragraph.
	float nearby = dot(textureLod(paper, uv, 4.35).rgb, vec3(0.25, 0.60, 0.15));
	float paragraph = smoothstep(0.018, 0.13, abs(nearby - center));
	return (1.0 - 0.97 * smoothstep(0.045, 0.30, hi - lo)) * (1.0 - 0.85 * paragraph);
}
