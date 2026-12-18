shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;

uniform vec4 pulse : source_color;
uniform float intensity;

void fragment() {
	float edge = abs(UV.y * 2.0 - 1.0);
	float core = 1.0 - smoothstep(0.0, 0.22, edge);
	float skin = exp(-3.8 * edge);
	ALBEDO = pulse.rgb + vec3(core * 0.82);
	ALPHA = (skin + core * 0.66) * (1.0 - smoothstep(0.0, 1.0, UV.x)) * intensity;
}
