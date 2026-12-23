shader_type canvas_item;
render_mode unshaded;

uniform sampler2D desktop : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform bool night;
uniform float rain;
uniform bool in_app;
uniform vec4 paper : source_color;
uniform vec4 composer;
uniform float composer_radius;
varying float fade;

void vertex() {
	fade = COLOR.a;
}

// Read the original desktop only here. Its mip levels act as progressively
// wider footprints, from one glyph to the space between lines of a paragraph.
vec3 content(vec2 uv, float level) {
	vec3 rgb = textureLod(desktop, uv, level).rgb;
	return night ? rgb : 1.0 - rgb;
}

float luma(vec3 c) {
	return dot(c, vec3(0.25, 0.64, 0.11));
}

void fragment() {
	vec3 city = texture(TEXTURE, UV).rgb;
	vec3 ink = content(SCREEN_UV, 0.0);
	vec3 fine = max(ink, content(SCREEN_UV, 1.6));
	float value = luma(ink);
	float glyph = max(fine.r, max(fine.g, fine.b));
	float broad = luma(content(SCREEN_UV, 5.9));
	float line = luma(content(SCREEN_UV, 3.55));
	vec2 dx = vec2(14.0 * SCREEN_PIXEL_SIZE.x, 0.0);
	float adjacent = luma(max(content(SCREEN_UV - dx, 4.1), content(SCREEN_UV + dx, 4.1)));
	float letters = smoothstep(0.185, 0.32, glyph);
	float words = smoothstep(0.002, 0.089, max(line, adjacent) - value);
	float block = smoothstep(0.002, 0.084, broad - value);
	float density = smoothstep(night ? 0.095 : 0.025, night ? 0.24 : 0.18, value);
	float quiet = min(1.0, 0.90 * block + 0.84 * words);
	float opacity = 0.97 - 0.64 * density;
	// Preserve the color of the local scenery, limiting only the parts which
	// compete with the writing. Dark roofs and clear sky need little correction.
	float strength = night ? luma(city) : 1.0 - luma(city);
	float exposure = min(1.0, 0.21 / max(0.01, strength));
	opacity *= mix(1.0, exposure * 0.85, quiet);

	if (in_app) {
		vec3 page = night ? ink : 1.0 - ink;
		float distance_to_page = length(page - paper.rgb);
		float card = smoothstep(0.006, 0.022, distance_to_page);
		float coverage = mix(0.84, night ? 0.38 : 0.34, card);
		opacity = min(opacity, coverage * (1.0 - 0.59 * quiet));
		// Back off over saturated content such as code and selection colors.
		opacity *= 1.0 - smoothstep(0.14, 0.24, distance_to_page);
		// Match the input's animated rounded outline in render-target pixels.
		float radius = composer_radius / TEXTURE_PIXEL_SIZE.y;
		vec2 delta = max(composer.xy - UV, UV - composer.zw) / TEXTURE_PIXEL_SIZE;
		float distance_to_input = length(max(vec2(0.), delta + radius)) - radius;
		opacity *= smoothstep(0.0, 0.012 / TEXTURE_PIXEL_SIZE.y, distance_to_input);
	}

	// Rain cools the whole waterfront, not the page under it.
	vec3 haze = night ? vec3(0.16, 0.25, 0.40) : vec3(0.61, 0.72, 0.82);
	city = mix(city, mix(haze, vec3(luma(city)), 0.50), rain * 0.54);
	COLOR = vec4(city, opacity * (1.0 - letters) * fade);
}
