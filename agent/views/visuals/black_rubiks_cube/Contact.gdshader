shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled, shadows_disabled;

// Only the isolated studio's depth is sampled. Empty overlay pixels never
// receive a shadow, even beside the thin spans of the extended rails.
uniform sampler2D depth_map : hint_depth_texture, repeat_disable, filter_nearest;
uniform float strength;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float eye_distance(float depth, mat4 inverse) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	depth = depth * 2.0 - 1.0;
#endif
	return -(inverse[2].z * depth + inverse[3].z) / (inverse[2].w * depth + inverse[3].w);
}

void fragment() {
	float raw = textureLod(depth_map, SCREEN_UV, 0.0).r;
	if (raw < 0.00001) {
		discard;
	}
	float center = eye_distance(raw, INV_PROJECTION_MATRIX);
	vec2 scale = abs(vec2(PROJECTION_MATRIX[0].x, PROJECTION_MATRIX[1].y)) * (0.5 / center);
	// Subtract the local surface slope. Clamp gradients across silhouettes
	// so an occluder cannot suppress its own contact patch.
	vec2 slope = vec2(dFdx(center), dFdy(center)) * VIEWPORT_SIZE * scale;
	slope = clamp(slope, vec2(-1.0), vec2(1.0));
	// The sample radii are in camera space so the contact stays put when
	// the lens pulls back. The outer samples paint the shadow of the rod.
	float noise = fract(52.982 * fract(dot(FRAGCOORD.xy, vec2(0.06711, 0.00584))));
	vec2 axis = vec2(cos(TAU * noise), sin(TAU * noise));
	mat2 step_angle = mat2(vec2(-0.73737, 0.67549), vec2(-0.67549, -0.73737));
	float shade = 0.0;
	for (int i = 0; i < 24; i++) {
		float f = (float(i) + 0.5) / 24.0;
		float distance = 0.009 + 0.18 * f * f;
		vec2 offset = distance * (axis + vec2(-0.14, 0.18));
		vec2 sample_uv = SCREEN_UV + scale * offset;
		float depth = textureLod(depth_map, sample_uv, 0.0).r;
		float delta = center - eye_distance(depth, INV_PROJECTION_MATRIX);
		float contact = smoothstep(0.006, 0.037 + 0.48 * distance, delta + dot(slope, offset) - 0.26 * distance);
		shade += contact * (1.0 - smoothstep(0.29, 0.74, delta));
		axis = step_angle * axis;
	}
	ALBEDO = vec3(0.012, 0.018, 0.028);
	ALPHA = strength * min(shade * 0.053, 0.68);
}
