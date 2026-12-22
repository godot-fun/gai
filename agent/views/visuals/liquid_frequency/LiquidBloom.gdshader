shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform bool u_extract = true;

// Four bilinear taps cover a 4x4 footprint, including single-pixel glints.
// Keep the result encoded so faint tails survive the 8-bit intermediate.
vec3 highlight(vec3 c) {
	return c * smoothstep(0.19, 0.69, max(c.r, max(c.g, c.b)));
}

void fragment() {
	vec2 p = TEXTURE_PIXEL_SIZE;
	vec3 light = vec3(0.0);
	if (u_extract) {
		light = (highlight(texture(TEXTURE, UV + p).rgb) + highlight(texture(TEXTURE, UV - p).rgb)
			+ highlight(texture(TEXTURE, UV + vec2(p.x, -p.y)).rgb)
			+ highlight(texture(TEXTURE, UV + vec2(-p.x, p.y)).rgb)) * 0.25;
	} else {
		// Binomial weights, spaced to cover ten input texels.
		for (int y = -2; y <= 2; y++) {
			float wy = abs(y) == 2 ? 1.0 : (y == 0 ? 6.0 : 4.0);
			for (int x = -2; x <= 2; x++) {
				float wx = abs(x) == 2 ? 1.0 : (x == 0 ? 6.0 : 4.0);
				light += texture(TEXTURE, UV + vec2(float(x), float(y)) * p * 2.0).rgb * (wx * wy / 256.0);
			}
		}
	}
	COLOR = vec4(light, 1.0);
}
