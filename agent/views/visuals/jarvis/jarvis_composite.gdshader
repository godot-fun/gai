shader_type canvas_item;
render_mode blend_premul_alpha, unshaded;

uniform sampler2D near_glow : filter_linear, repeat_disable;
uniform sampler2D far_glow : filter_linear, repeat_disable;
uniform bool light_theme;
uniform float exposure = 0.78;

void vertex() {
	COLOR.rgb *= COLOR.a;
}

void fragment() {
	vec2 pixels = 1.0 / TEXTURE_PIXEL_SIZE;
	vec2 p = (UV - 0.5) * pixels / min(pixels.x, pixels.y);
	float weight = 1.0 - smoothstep(0.445, 0.499, length(p));
	if (weight > 0.0) {
		vec3 near_light = texture(near_glow, p + 0.5).rgb;
		vec3 wide_light = texture(far_glow, p + 0.5).rgb;
		vec3 halo = (0.55 * near_light + 1.02 * wide_light) * (exposure * weight);
		float brightness = max(halo.r, max(halo.g, halo.b));
		// Use a colored penumbra on light backgrounds. Retain surface contrast
		// and true opaque coverage on bodies that are already fully lit.
		if (light_theme) {
			float a = min(0.26, 0.32 * brightness) * (1.0 - COLOR.a);
			COLOR.rgb += halo * (a * 0.54 / max(brightness, 0.0001));
			COLOR.a += a;
		} else {
			float surface = smoothstep(0.96, 1.0, COLOR.a);
			vec3 light = min(halo, vec3(0.78)) * (1.0 - 0.89 * surface);
			COLOR.rgb += light * (1.0 - COLOR.rgb);
			COLOR.a = max(COLOR.a, max(COLOR.r, max(COLOR.g, COLOR.b)));
		}
	}
}
