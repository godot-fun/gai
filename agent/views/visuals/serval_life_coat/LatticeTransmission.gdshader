shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, blend_add, depth_draw_never, depth_test_disabled;

#include "LatticeWeave.gdshaderinc"

void fragment() {
	// Peel the nearest fold using the matching camera tile. Every
	// remaining fold contributes, independent of triangle draw order.
	// The depth map is RGBA8. Allow for one full step of quantization.
	const float BIAS = 1.1 / (255.0 * DEPTH_SCALE);
	vec3 top = read_fold(SCREEN_UV, 1.0);
	float separation = top.x - point.z;
	float coverage = cloth_coverage(UV.x);
	if (coverage < 0.01 || top.y < 0.01 || separation < BIAS) {
		discard;
	}
	coverage *= smoothstep(BIAS, 4.0 * BIAS, separation);
	SilkLight silk = shade_silk(UV.x, SCREEN_UV, coverage, true);
	// RGB accumulates the depth-weighted light. Alpha accumulates
	// optical thickness so a stack of folds does not glow white.
	float weight = 1.22 - 0.46 * smoothstep(0.08, 0.76, separation);
	float density = sqrt(max(0.001, silk.opacity));
	ALBEDO = silk.color * (weight / density);
	ALPHA = LAYER_SCALE * density;
}
