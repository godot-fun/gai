// The board layers share one screen copy. Fine contrast protects glyph strokes,
// broader differences dim the glow around text and high-detail imagery.
uniform sampler2D underlay : hint_screen_texture, filter_linear_mipmap, repeat_disable;

float luma_at(vec2 uv, float level) {
	return dot(textureLod(underlay, uv, level).rgb, vec3(0.2126, 0.7152, 0.0722));
}

float clearance(vec2 uv, vec2 px) {
	float pixel = luma_at(uv, 0.0);
	float neighborhood = luma_at(uv, 3.2);
	vec2 x = vec2(px.x, 0.0);
	vec2 y = vec2(0.0, px.y);
	vec4 neighbors = vec4(luma_at(uv + x, 1.0), luma_at(uv - x, 1.0), luma_at(uv + y, 1.0), luma_at(uv - y, 1.0));
	vec4 diff = abs(neighbors - pixel);
	float edge = max(max(diff.x, diff.y), max(diff.z, diff.w));
	float detail = max(abs(neighborhood - pixel), abs(neighborhood - luma_at(uv, 4.7)) * 0.72);
	return (1.0 - smoothstep(0.045, 0.20, edge)) * (1.0 - 0.93 * smoothstep(0.022, 0.105, detail));
}
