// 9-tap tent upsample of one mip, added to the already-accumulated lower mips.
shader_type canvas_item;
render_mode blend_disabled, unshaded;

uniform sampler2D src_tex : filter_linear, repeat_disable;
uniform sampler2D low_tex : filter_linear, repeat_disable;
uniform vec2 u_texel = vec2(0.001);
uniform float u_weight = 0.9;

void fragment() {
	vec2 t = u_texel;
	vec2 uv = UV;
	vec3 col = texture(src_tex, uv).rgb * 4.0;
	col += (texture(src_tex, uv + vec2(-t.x, 0.0)).rgb + texture(src_tex, uv + vec2(t.x, 0.0)).rgb
		+ texture(src_tex, uv + vec2(0.0, -t.y)).rgb + texture(src_tex, uv + vec2(0.0, t.y)).rgb) * 2.0;
	col += texture(src_tex, uv + vec2(-t.x, -t.y)).rgb + texture(src_tex, uv + vec2(t.x, -t.y)).rgb
		+ texture(src_tex, uv + vec2(-t.x, t.y)).rgb + texture(src_tex, uv + vec2(t.x, t.y)).rgb;
	col = col / 16.0 * u_weight;
	col += texture(low_tex, uv).rgb;
	COLOR = vec4(col, 1.0);
}
