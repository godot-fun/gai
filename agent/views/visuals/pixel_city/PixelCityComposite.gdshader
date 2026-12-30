shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/visuals/VisualBlend.gdshaderinc"

uniform bool night;
uniform float rain;

void fragment() {
	vec3 city = COLOR.rgb;
	// Rain cools the whole waterfront, not the page under it.
	vec3 haze = night ? vec3(0.16, 0.25, 0.40) : vec3(0.61, 0.72, 0.82);
	city = mix(city, mix(haze, vec3(dot(city, vec3(0.25, 0.64, 0.11))), 0.50), rain * 0.54);
	float visibility = 1.0 - protected_ui(SCREEN_UV).a;
	COLOR = vec4(city, 0.84 * visibility * COLOR.a);
}
