shader_type canvas_item;
render_mode unshaded, blend_add;
uniform sampler2D radiance : filter_linear, repeat_disable;
uniform sampler2D middle : filter_linear, repeat_disable;
uniform sampler2D wide : filter_linear, repeat_disable;
uniform sampler2D atmosphere : filter_linear, repeat_disable;
uniform float intensity;

vec3 upsample(sampler2D level, vec2 uv) {
	vec2 d = 0.72 / vec2(textureSize(level,0));
	vec2 e = d * vec2(1.0,-1.0);
	return (texture(level,uv+d).rgb + texture(level,uv-d).rgb
		  + texture(level,uv+e).rgb + texture(level,uv-e).rgb) * 0.25;
}

void fragment() {
	vec3 light = 0.32*upsample(radiance,UV) + 0.58*upsample(middle,UV);
	light += 0.56*upsample(wide,UV) + 0.48*upsample(atmosphere,UV);
	COLOR = vec4(light, COLOR.a*intensity);
}
