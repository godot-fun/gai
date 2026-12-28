shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "res://agent/views/visuals/murmuration/MurmurationPaper.gdshaderinc"

uniform vec2 aperture;
uniform vec3 height_above_toolbar = vec3(0.0, 0.0, 1.0);
uniform bool ink;
varying float opacity;

void vertex() {
	opacity = COLOR.a;
}

void fragment() {
	vec4 bird = texture(TEXTURE, UV);
	// A short exposure along the direction of travel limits wing shimmer.
	vec2 step_uv = vec2(aperture.x * 0.36, 0.0);
	bird = bird * 0.52 + 0.24 * (texture(TEXTURE, UV + step_uv) + texture(TEXTURE, UV - step_uv));
	if (!ink && aperture.y > 0.19) {
		vec4 scatter = vec4(0.0);
		for (int i = 0; i < 10; i++) {
			float angle = float(i) * 2.3999632;
			vec2 delta = vec2(cos(angle), sin(angle)) * sqrt(float(i) + 0.5) * 0.008;
			scatter += texture(TEXTURE, UV + delta);
		}
		bird += scatter * (0.029 * aperture.y * (1.0 - bird.a));
	}
	float margin = dot(vec3(UV - 0.5, 1.0), height_above_toolbar);
	COLOR = bird * (opacity * smoothstep(0.0, 1.0, margin) * clearance(SCREEN_UV));
}
