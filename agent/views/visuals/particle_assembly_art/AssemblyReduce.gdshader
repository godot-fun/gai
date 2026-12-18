shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform sampler2D source : filter_linear, repeat_disable;
uniform sampler2D history : filter_linear, repeat_disable;
uniform vec2 texel;
uniform float decay;

void fragment() {
	vec2 a = texel*vec2(0.86,0.86);
	vec2 b = texel*vec2(-0.86,0.86);
	vec3 c = texture(source,UV).rgb*0.32;
	c += (texture(source,UV+a).rgb + texture(source,UV-a).rgb
		 + texture(source,UV+b).rgb + texture(source,UV-b).rgb)*0.17;
	if (decay > 0.0) {
		vec2 advected = (UV-0.5)*0.998+0.5;
		c = max(c, texture(history,advected).rgb*decay-vec3(0.001));
	}
	COLOR = vec4(c,1.0);
}
