shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

#include "LatticeWeave.gdshaderinc"

uniform sampler2D transmitted : hint_default_black, filter_linear, repeat_disable;

// Resolve the optical thickness before filtering. A single bright
// thread should not wash out a whole stack of fabric behind it.
vec3 inner_light(vec2 uv) {
	vec4 layer = textureLod(transmitted, uv, 0.0);
	float depth = layer.a / (LAYER_SCALE * LAYER_SCALE);
	return layer.rgb / (LAYER_SCALE * (0.86 + 0.71 * depth));
}

// Some light travels straight through the gaps in the weave. Scatter
// the rest across the fibres. Keep a small central footprint even for
// the closest folds, so the half-resolution backing cannot shimmer.
vec3 transmitted_light(vec2 uv, float separation, float opacity) {
	vec2 size = vec2(textureSize(transmitted, 0));
	float scale = clamp(min(size.x, size.y) / 480.0, 0.52, 1.28);
	vec2 tangent = warp.xy / max(0.0001, length(warp.xy));
	vec2 lateral = vec2(-tangent.y, tangent.x);
	float path = scale * separation * (0.71 + 0.64 * opacity);
	float spread = 0.57 + 1.42 * path;
	float blur = mix(0.69, 0.34, separation);
	float clear = (1.0 - opacity) * (1.0 - 0.77 * separation);
	vec3 light = vec3(0.0);
	float total = 0.0;
	for (int j = -2; j <= 2; j++) {
		for (int i = -2; i <= 2; i++) {
			vec2 offset = 0.76 * float(i) * tangent + 1.19 * float(j) * lateral;
			float r2 = float(i * i + j * j);
			// Concentrate the inner taps on the sharp image of a gold
			// thread. Outer taps pick up its broad, coloured penumbra.
			float radius = spread * (0.66 + 0.112 * min(5.0, r2));
			float weight = exp(-blur * r2) * (1.0 + clear * exp(-1.26 * r2));
			light += inner_light(uv + offset * radius / size) * weight;
			total += weight;
		}
	}
	return light / total;
}

void fragment() {
	float coverage = cloth_coverage(UV.x);
	if (coverage < 0.01) {
		discard;
	}
	SilkLight silk = shade_silk(UV.x, SCREEN_UV, coverage, false);
	vec3 lower = transmitted_light(SCREEN_UV, silk.diffusion, silk.opacity);
	ALBEDO = silk.color + lower * silk.filter_color * (1.0 - silk.opacity);
}
