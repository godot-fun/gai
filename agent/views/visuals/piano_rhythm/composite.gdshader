shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

// The music is on a transparent stage. Sample the unmodified conversation
// once here so every layer, including the flares, yields to the same type.
uniform sampler2D page : hint_screen_texture, repeat_disable, filter_linear_mipmap;
#include "water.gdshaderinc"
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
	float clearance = 1.0 - smoothstep(safe_edge - 0.052, safe_edge, UV.y);
	float room = toolbar > 0.0 ? clearance : 1.0;
	if (toolbar <= 0.0) {
		// The standalone étude has no input bar. Continue the lake all
		// the way to the bottom while keeping note origins unchanged.
		music *= clearance;
	}
	if (UV.y >= sea_level && room > 0.0) {
		vec3 mirror;
		vec4 reflection = water_light(UV, toolbar > 0.0 ? safe_edge : 1.0, mirror);
		// The water breaks up the bright filaments horizontally. Integrate a
		// little of the vertical footprint to avoid blinking sub-pixel lights.
		vec2 blur = vec2(0.0, 1.16 / span.y);
		vec4 reflected = 0.50 * texture(TEXTURE, mirror.xy);
		reflected += 0.25 * (texture(TEXTURE, mirror.xy - blur) + texture(TEXTURE, mirror.xy + blur));
		reflection += reflected * mirror.z;
		reflection.a = min(1.0, reflection.a);
		music += (1.0 - music.a) * reflection;
	}
	if (toolbar > 0.0 && music.a > 0.001 && room > 0.0) {
		vec3 detail = contrast(SCREEN_UV, 0.0);
		vec3 edge = contrast(SCREEN_UV, 1.22);
		vec3 near = contrast(SCREEN_UV, 3.15);
		vec3 wide = contrast(SCREEN_UV, 4.57);
		vec3 base = contrast(SCREEN_UV, 6.25);
		vec3 luma = vec3(0.26, 0.62, 0.12);
		float text = smoothstep(0.20, 0.47, max(peak(detail), peak(edge)));
		// A softer falloff over the row keeps moving staff lines out of
		// the spaces between letters, while leaving blank margins intact.
		float base_luma = min(0.127, dot(base, luma));
		float row = smoothstep(0.004, 0.055, dot(near, luma) - base_luma);
		float paragraph = smoothstep(0.003, 0.046, dot(wide, luma) - base_luma);
		room *= (1.0 - text) * (1.0 - 0.93 * row) * (1.0 - 0.68 * paragraph);
		float controls = 1.0 - smoothstep(toolbar * 0.82, toolbar * 1.23, UV.y);
		room *= (daylight ? 0.82 : 0.89) * (1.0 - controls * (daylight ? 0.74 : 0.51));
	}
	COLOR = music * room * opacity;
}
