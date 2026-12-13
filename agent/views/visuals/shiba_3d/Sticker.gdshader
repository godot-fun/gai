shader_type canvas_item;
render_mode blend_premul_alpha;

// Grow only the opaque dog silhouette, leaving the translucent ground shadow soft.
varying vec4 tint;
void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 texel = texture(TEXTURE, UV);
	float edge = 0.0;
	float radius = clamp(1.0 / (96.0 * TEXTURE_PIXEL_SIZE.x), 2.7, 12.0);
	if (texel.a < 1.0) {
		float core = 0.0;
		float feather = 0.0;
		for (int i = 0; i < 12; i++) {
			float a = float(i) * TAU / 12.0;
			float b = a + TAU / 24.0;
			vec2 inner = vec2(cos(a), sin(a)) * TEXTURE_PIXEL_SIZE * radius * 0.82;
			vec2 outer = vec2(cos(b), sin(b)) * TEXTURE_PIXEL_SIZE * radius * 1.08;
			core = max(core, texture(TEXTURE, UV + inner).a);
			feather = max(feather, texture(TEXTURE, UV + outer).a);
		}
		edge = mix(core,feather,0.45);
	}
	float border = smoothstep(0.29, 0.98, edge) * (1.0 - texel.a);
	COLOR.rgb = tint.rgb * tint.a * (texel.rgb + vec3(1.0,0.984,0.938)*border);
	COLOR.a = (texel.a + border) * tint.a;
}
