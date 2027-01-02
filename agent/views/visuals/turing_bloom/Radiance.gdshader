shader_type canvas_item;
render_mode unshaded, blend_disabled;

// Only flowers are in this viewport. Spread light over several distances
// without filtering the text or blowing out the highlights on the petals.
uniform sampler2D light_buffer : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform bool light_mode;

void fragment() {
	vec4 art = textureLod(light_buffer, SCREEN_UV, 0.0);
	vec4 soft = textureLod(light_buffer, SCREEN_UV, 1.3);
	vec4 halo = textureLod(light_buffer, SCREEN_UV, 3.4);
	vec4 air = textureLod(light_buffer, SCREEN_UV, 5.15);
	vec4 result = mix(art, soft, 0.12);
	if (light_mode) {
		result = mix(result, halo, 0.075) + air * (1.0 - result.a) * 0.13;
	} else {
		vec3 glow = soft.rgb * soft.rgb * 0.28 + 0.24 * halo.rgb + 0.34 * air.rgb;
		result.rgb += glow * (1.0 - 0.87 * result.rgb) * (1.0 - 0.55 * result.a);
	}
	COLOR = result;
}
