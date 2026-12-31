shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D phosphor : hint_screen_texture, repeat_disable, filter_linear_mipmap;

// Scatter only the accumulated beam, never the lettering on the host canvas.
void fragment() {
	vec3 line = textureLod(phosphor, SCREEN_UV, 0.0).rgb;
	vec3 core = textureLod(phosphor, SCREEN_UV, 1.5).rgb;
	vec3 aura = textureLod(phosphor, SCREEN_UV, 3.0).rgb;
	vec3 spill = textureLod(phosphor, SCREEN_UV, 4.6).rgb;
	vec3 haze = textureLod(phosphor, SCREEN_UV, 6.0).rgb;
	vec3 light = line + 0.42*core + 0.52*aura + 0.60*spill + 0.54*haze;
	COLOR = vec4(light, 1.0);
}
