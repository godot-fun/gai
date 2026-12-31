shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D phosphor : hint_screen_texture, repeat_disable, filter_linear_mipmap;

// Diffusion in the phosphor and the thick faceplate. No part of the chat
// enters this viewport, so its lettering never bleeds into the glass.
void fragment() {
	vec3 line = textureLod(phosphor, SCREEN_UV, 0.0).rgb;
	vec3 core = textureLod(phosphor, SCREEN_UV, 1.6).rgb;
	vec3 aura = textureLod(phosphor, SCREEN_UV, 3.0).rgb;
	vec3 spill = textureLod(phosphor, SCREEN_UV, 4.6).rgb;
	vec3 haze = textureLod(phosphor, SCREEN_UV, 6.0).rgb;
	vec3 light = line + 0.63*core + 0.94*aura + 1.23*spill + 1.18*haze;
	COLOR = vec4(light, 1.0);
}
