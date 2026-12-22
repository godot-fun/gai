shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled, shadows_disabled;

// A shallow-focus lens for the inspection reel only. Filter colour with
// the depth at each tap to protect sharp teeth against a distant backing.
uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D depth_map : hint_depth_texture, repeat_disable, filter_nearest;
uniform float focus_distance;
uniform float aperture;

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
	float depth = eye_distance(raw, INV_PROJECTION_MATRIX);
	float blur = min(6.8, aperture * abs(1.0 - focus_distance / depth) * VIEWPORT_SIZE.y);
	if (raw < 0.00001 || blur < 0.63) {
		discard;
	}
	vec3 center = textureLod(scene, SCREEN_UV, 0.0).rgb;
	vec3 total = center * center;
	float weight = 1.0;
	vec2 axis = vec2(0.0, 1.0);
	mat2 step_angle = mat2(vec2(-0.73737, 0.67549), vec2(-0.67549, -0.73737));
	for (int i = 0; i < 28; i++) {
		vec2 uv = SCREEN_UV + axis * sqrt((float(i) + 0.5) / 28.0) * blur / VIEWPORT_SIZE;
		float distance = eye_distance(textureLod(depth_map, uv, 0.0).r, INV_PROJECTION_MATRIX);
		float keep = smoothstep(-0.16, -0.015, distance - depth);
		vec3 tap = textureLod(scene, uv, 0.0).rgb;
		total += keep * tap * tap;
		weight += keep;
		axis = step_angle * axis;
	}
	ALBEDO = sqrt(total / weight);
	ALPHA = smoothstep(0.63, 1.7, blur);
}
