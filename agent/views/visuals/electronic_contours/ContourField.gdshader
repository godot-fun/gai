shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_nearest;
uniform int stride_px;

// A seed sits at the common corner of four pixels. Color range catches equal-luma
// boundaries, including the subtle change between the chat panel and background.
vec3 seed(vec2 uv, vec2 texel) {
	vec3 a = textureLod(scene, uv, 0.0).rgb;
	vec3 b = textureLod(scene, uv + vec2(texel.x, 0.0), 0.0).rgb;
	vec3 c = textureLod(scene, uv + vec2(0.0, texel.y), 0.0).rgb;
	vec3 d = textureLod(scene, uv + texel, 0.0).rgb;
	vec3 diff = max(max(a, b), max(c, d)) - min(min(a, b), min(c, d));
	float contrast = max(diff.x, max(diff.y, diff.z));
	// The dark sidebar differs from the chat by just three 8-bit levels.
	float strength = step(2.5 / 255.0, contrast) * min(0.11 + contrast * 2.5, 1.0);
	return vec3(128.0 / 255.0, 128.0 / 255.0, strength);
}

// Jump flooding. RG are signed offsets to the closest seed in half-cell units.
// B marks occupied cells and carries the original contrast through every jump.
vec3 propagate(vec2 uv, vec2 texel) {
	vec3 best = vec3(0.0);
	float minimum = 63.0 * 63.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 delta = vec2(float(i), float(j)) * float(stride_px);
			vec2 point = uv + delta * texel;
			vec3 last = textureLod(scene, point, 0.0).rgb;
			vec2 span = (last.xy * 255.0 - 128.0) * 0.5 + delta;
			float distance_sq = dot(span, span);
			bool inside = max(abs(point.x - 0.5), abs(point.y - 0.5)) < 0.5;
			if (inside && last.z > 0.0 && distance_sq < minimum) {
				minimum = distance_sq;
				best = vec3(span, last.z);
			}
		}
	}
	if (stride_px == 1) {
		// Store scalar distance for hardware interpolation across colliding fronts.
		return vec3(sqrt(minimum) * (4.0 / 255.0), best.z, 0.0);
	}
	return vec3((best.xy * 2.0 + 128.0) / 255.0, best.z);
}

void fragment() {
	vec3 result = (stride_px == 0) ? seed(SCREEN_UV, SCREEN_PIXEL_SIZE) : propagate(SCREEN_UV, SCREEN_PIXEL_SIZE);
	COLOR = vec4(result, 1.0);
}
