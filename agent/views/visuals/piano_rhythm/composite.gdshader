shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "water.gdshaderinc"
uniform float safe_edge;
uniform float toolbar;
varying float opacity;

void vertex() {
	opacity = COLOR.a;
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
		float controls = 1.0 - smoothstep(toolbar * 0.82, toolbar * 1.23, UV.y);
		room *= (daylight ? 0.82 : 0.89) * (1.0 - controls * (daylight ? 0.74 : 0.51));
	}
	COLOR = music * room * opacity;
}
