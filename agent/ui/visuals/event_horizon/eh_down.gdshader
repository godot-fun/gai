// 13-tap downsample (Jimenez 2014).
shader_type canvas_item;
render_mode blend_disabled, unshaded;

uniform sampler2D src_tex : filter_linear, repeat_disable;
uniform vec2 u_texel = vec2(0.001);

void fragment() {
	vec2 t = u_texel;
	vec2 uv = UV;
	vec3 a = texture(src_tex, uv + t * vec2(-2.0, -2.0)).rgb;
	vec3 b = texture(src_tex, uv + t * vec2(0.0, -2.0)).rgb;
	vec3 c = texture(src_tex, uv + t * vec2(2.0, -2.0)).rgb;
	vec3 d = texture(src_tex, uv + t * vec2(-1.0, -1.0)).rgb;
	vec3 e = texture(src_tex, uv + t * vec2(1.0, -1.0)).rgb;
	vec3 f = texture(src_tex, uv + t * vec2(-2.0, 0.0)).rgb;
	vec3 g = texture(src_tex, uv).rgb;
	vec3 h = texture(src_tex, uv + t * vec2(2.0, 0.0)).rgb;
	vec3 i = texture(src_tex, uv + t * vec2(-1.0, 1.0)).rgb;
	vec3 j = texture(src_tex, uv + t * vec2(1.0, 1.0)).rgb;
	vec3 k = texture(src_tex, uv + t * vec2(-2.0, 2.0)).rgb;
	vec3 l = texture(src_tex, uv + t * vec2(0.0, 2.0)).rgb;
	vec3 m = texture(src_tex, uv + t * vec2(2.0, 2.0)).rgb;
	vec3 col = (d + e + i + j) * 0.125 + (a + b + f + g) * 0.03125 + (b + c + g + h) * 0.03125
		+ (f + g + k + l) * 0.03125 + (g + h + l + m) * 0.03125;
	COLOR = vec4(col, 1.0);
}
