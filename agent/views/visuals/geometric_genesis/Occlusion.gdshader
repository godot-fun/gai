shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled, shadows_disabled;
uniform sampler2D relief : hint_depth_texture, repeat_disable, filter_nearest;
uniform float strength : hint_range(0.0, 1.0) = 1.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	// Orthographic reverse-Z is linear. A higher sample is a fold in
	// front of this point. Empty pixels have zero depth and cast no shade.
	float depth = textureLod(relief, SCREEN_UV, 0.0).r;
	float occlusion = 0.0;
	if (depth > 0.001 && depth < 0.999) {
		// Rotate a golden-angle spiral per pixel to avoid visible rings.
		// The pattern stays fixed across frames so it doesn't flicker.
		float noise = fract(52.982 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		vec2 ray = vec2(cos(noise*TAU), sin(noise*TAU));
		mat2 rotate = mat2(vec2(-0.73737, -0.67549), vec2(0.67549, -0.73737));
		for (int i = 0; i < 16; i++) {
			float f = (float(i) + 0.5) / 16.0;
			vec2 offset = f * (ray*0.046 + vec2(-0.009, -0.012));
			float z = textureLod(relief, SCREEN_UV + offset, 0.0).r;
			float delta = z - depth;
			float shade = smoothstep(0.006 + 0.04*f, 0.031 + 0.076*f, delta);
			occlusion += shade * (1.35 - 0.7*f);
			ray = rotate * ray;
		}
	}
	ALBEDO = vec3(0.013, 0.012, 0.061);
	ALPHA = min(0.78, occlusion * 0.091) * strength;
}
