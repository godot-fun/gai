shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

// The music is on a transparent stage. Sample the unmodified conversation
// once here so every layer, including the flares, yields to the same type.
uniform sampler2D page : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform bool daylight;
uniform float safe_edge;
uniform float toolbar;
varying float opacity;

void vertex() {
	opacity = COLOR.a;
}

vec3 contrast(vec2 uv, float level) {
	vec4 base = textureLod(page, uv, level);
	return daylight ? vec3(base.a) - base.rgb : base.rgb;
}

float peak(vec3 color) {
	return max(max(color.x, color.y), color.z);
}

void fragment() {
	vec4 music = texture(TEXTURE, UV);
	float room = 1.0 - smoothstep(safe_edge - 0.052, safe_edge, UV.y);
	if (music.a > 0.001 && room > 0.0) {
		vec3 detail = contrast(SCREEN_UV, 0.0);
		vec3 edge = contrast(SCREEN_UV, 1.22);
		vec3 near = contrast(SCREEN_UV, 3.15);
		vec3 base = contrast(SCREEN_UV, 5.65);
		vec3 luma = vec3(0.26, 0.62, 0.12);
		float text = smoothstep(0.20, 0.47, max(peak(detail), peak(edge)));
		// A softer falloff over the row keeps moving staff lines out of
		// the spaces between letters, while leaving blank margins intact.
		float row = dot(near, luma) - min(0.126, dot(base, luma));
		float quiet = smoothstep(0.003, 0.075, row);
		room *= (1.0 - 0.98 * text) * (1.0 - 0.86 * quiet);
		if (toolbar > 0.0) {
			float controls = 1.0 - smoothstep(toolbar * 0.82, toolbar * 1.23, UV.y);
			room *= 1.0 - controls * (daylight ? 0.71 : 0.48);
		}
	}
	COLOR = music * room * opacity;
}
