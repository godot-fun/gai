shader_type canvas_item;
render_mode unshaded, blend_disabled;

// Two small targets carry premultiplied highlight colour and independently
// filtered coverage. Never sample the chat or the text moving over it.
uniform bool extract;

vec4 highlights(vec4 color) {
	float luminance = dot(color.rgb, vec3(0.23, 0.66, 0.11));
	return vec4(color.rgb * smoothstep(0.42, 0.96, luminance), color.a);
}

void fragment() {
	vec4 light = vec4(0.0);
	if (extract) {
		// Nine bilinear reads integrate a 6-by-6 source footprint.
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec2 tap = UV + TEXTURE_PIXEL_SIZE * 2.0 * vec2(float(x), float(y));
				light += highlights(texture(TEXTURE, tap));
			}
		}
		COLOR = light / 9.0;
	} else {
		// A wider Gaussian also carries the silhouette for the soft shadow.
		float total = 0.0;
		for (int y = -2; y <= 2; y++) {
			for (int x = -2; x <= 2; x++) {
				vec2 offset = vec2(float(x), float(y));
				float weight = exp2(-0.52 * dot(offset, offset));
				light += texture(TEXTURE, UV + TEXTURE_PIXEL_SIZE * 1.87 * offset) * weight;
				total += weight;
			}
		}
		COLOR = light / total;
	}
}
