// Glow persistence: last frame's light is decayed, dragged around the hole in the
// disk's rotation sense and pulled inward — trails curl into the abyss.
shader_type canvas_item;
render_mode blend_disabled, unshaded;

uniform sampler2D prev_tex : filter_linear, repeat_disable;
uniform sampler2D glow_tex : filter_linear, repeat_disable;
uniform vec2 u_center = vec2(0.5);
uniform float u_aspect = 1.777;
uniform float u_decay = 0.9;
uniform float u_spin = 0.0;
uniform float u_inflow = 0.0;

void fragment() {
	vec2 d = (UV - u_center) * vec2(u_aspect, 1.0);
	float r = length(d);
	float a = u_spin / (r * 4.0 + 0.35);
	mat2 rot = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
	vec2 q = rot * d * (1.0 + u_inflow / (r * 3.0 + 0.4));
	vec2 puv = u_center + q / vec2(u_aspect, 1.0);
	vec3 prev = texture(prev_tex, puv).rgb * u_decay;
	vec3 glow = texture(glow_tex, UV).rgb;
	COLOR = vec4(min(prev + glow, vec3(60.0)), 1.0);
}
