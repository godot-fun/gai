// Bloom prefilter: 13-tap downsample of the HDR world + the lensed glow layer,
// with a soft knee and a firefly clamp.
shader_type canvas_item;
render_mode blend_disabled, unshaded;

uniform sampler2D world_tex : filter_linear, repeat_disable;
uniform sampler2D trail_tex : filter_linear, repeat_disable;
uniform sampler2D glow_front_tex : filter_linear, repeat_disable;
uniform vec2 u_texel = vec2(0.001);
uniform float u_trail_gain = 1.0;
uniform float u_threshold = 0.85;
uniform vec2 u_bh_uv = vec2(0.5);
uniform float u_aspect = 1.777;
uniform float u_lens = 0.0;
uniform float u_einstein = 0.1;
uniform float u_shadow_r = 0.1;
uniform float u_mask_on = 0.0;

vec2 lens_uv(vec2 uv, out float mask) {
	vec2 d = (uv - u_bh_uv) * vec2(u_aspect, 1.0);
	float r2 = max(dot(d, d), 1e-6);
	float th2 = u_einstein * u_einstein * u_lens;
	vec2 src = d - th2 * d / r2;
	float r = sqrt(r2);
	mask = mix(1.0, smoothstep(u_shadow_r * 0.9, u_shadow_r * 1.06, r), u_mask_on);
	return u_bh_uv + src / vec2(u_aspect, 1.0);
}

void fragment() {
	vec2 t = u_texel;
	vec2 uv = UV;
	vec3 a = texture(world_tex, uv + t * vec2(-2.0, -2.0)).rgb;
	vec3 b = texture(world_tex, uv + t * vec2(0.0, -2.0)).rgb;
	vec3 c = texture(world_tex, uv + t * vec2(2.0, -2.0)).rgb;
	vec3 d = texture(world_tex, uv + t * vec2(-1.0, -1.0)).rgb;
	vec3 e = texture(world_tex, uv + t * vec2(1.0, -1.0)).rgb;
	vec3 f = texture(world_tex, uv + t * vec2(-2.0, 0.0)).rgb;
	vec3 g = texture(world_tex, uv).rgb;
	vec3 h = texture(world_tex, uv + t * vec2(2.0, 0.0)).rgb;
	vec3 i = texture(world_tex, uv + t * vec2(-1.0, 1.0)).rgb;
	vec3 j = texture(world_tex, uv + t * vec2(1.0, 1.0)).rgb;
	vec3 k = texture(world_tex, uv + t * vec2(-2.0, 2.0)).rgb;
	vec3 l = texture(world_tex, uv + t * vec2(0.0, 2.0)).rgb;
	vec3 m = texture(world_tex, uv + t * vec2(2.0, 2.0)).rgb;
	vec3 col = (d + e + i + j) * 0.125 + (a + b + f + g) * 0.03125 + (b + c + g + h) * 0.03125
		+ (f + g + k + l) * 0.03125 + (g + h + l + m) * 0.03125;
	float msk;
	vec2 luv = lens_uv(uv, msk);
	float fg_a = texture(world_tex, uv).a;
	col += texture(trail_tex, luv).rgb * msk * (1.0 - fg_a) * u_trail_gain;
	col += texture(glow_front_tex, uv).rgb * u_trail_gain;
	float lum = max(col.r, max(col.g, col.b));
	float knee = 0.6;
	float soft = clamp(lum - u_threshold + knee, 0.0, 2.0 * knee);
	soft = soft * soft / (4.0 * knee + 1e-4);
	float w = max(soft, lum - u_threshold) / max(lum, 1e-4);
	col *= w;
	col = min(col, vec3(40.0));
	COLOR = vec4(col, 1.0);
}
