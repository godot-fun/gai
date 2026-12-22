// Both the wash and the fine brush strokes read the same, unpainted desktop.
uniform sampler2D page : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform bool night = false;
uniform vec3 paper_colour : source_color;

float grain(vec2 pixel) {
	vec3 p = fract(pixel.xyx * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

// The light reply and dark user bubble both differ from the canvas by as
// few as five 8-bit levels. Allow one level for framebuffer rounding.
float paper_coverage(vec3 pixel) {
	vec3 change = abs(pixel - paper_colour);
	return smoothstep(0.005, 0.018, max(change.r, max(change.g, change.b)));
}

// Give the gaps within glyphs and between lines some of the same protection
// as the strokes. The picture can retain the full ink range on empty paper.
float clear_paper(vec2 uv) {
	vec3 pixel = textureLod(page, uv, 0.0).rgb;
	vec3 glyph = textureLod(page, uv, 2.25).rgb;
	vec3 line = textureLod(page, uv, 4.3).rgb;
	vec3 base = textureLod(page, uv, 6.0).rgb;
	vec3 weights = vec3(0.24, 0.64, 0.12);
	vec3 ink = night ? pixel : 1.0 - pixel;
	float detail = max(max(ink.r, ink.g), ink.b);
	float edge = abs(dot(pixel - glyph, weights));
	float text = max(smoothstep(0.18, 0.40, detail), smoothstep(0.018, 0.11, edge));
	float band = abs(dot(line - pixel, weights));
	float region = abs(dot(base - pixel, weights));
	float panel = paper_coverage(pixel);
	return (1.0 - 0.835 * panel) * (1.0 - text) * (1.0 - 0.80 * smoothstep(0.009, 0.075, band))
		* (1.0 - 0.56 * smoothstep(0.010, 0.074, region));
}
