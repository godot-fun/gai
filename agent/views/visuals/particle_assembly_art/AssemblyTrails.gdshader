shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
uniform sampler2D history : filter_nearest, repeat_disable;
uniform int segments;
uniform float scale_px;
uniform vec4 tint : source_color;
uniform vec4 edge : source_color;
uniform float strength;
uniform float orthographic;
uniform bool dark;
varying vec4 ink;

vec2 sample_pair(int id,int row) {
	vec4 bytes = floor(texelFetch(history,ivec2(id,row),0)*255.0+0.5);
	return (bytes.xy*256.0 + bytes.zw-32768.0)*(3.0/32767.0);
}

vec2 past(int id,int age) {
	vec2 xy = sample_pair(id, age==0 ? 0 : age+3);
	float z = sample_pair(id, age==0 ? 2 : age+3+segments).x;
	return xy*vec2(1.0,-1.0)*scale_px/max(0.6,1.0-z*0.16*(1.0-orthographic));
}

void vertex() {
	int id = (INSTANCE_ID / segments)*4;
	int age = INSTANCE_ID % segments;
	vec2 a = past(id,age);
	vec2 b = past(id,age+1);
	vec2 delta = b-a;
	float len = length(delta);
	vec2 normal = vec2(-delta.y,delta.x)/max(len,0.001);
	float seed = fract(float(id)*0.618034);
	float life = (float(age)+UV.x) / float(segments);
	float alpha = exp(-life*(seed>0.94 ? 2.5 : 5.6))*(1.0-smoothstep(0.78,1.0,life)) * (1.0-smoothstep(0.14,0.48,len/scale_px));
	alpha *= smoothstep(0.1,1.8,len)*(seed>0.94 ? 0.48 : 0.17);
	vec3 color = mix(tint.rgb,edge.rgb,clamp(life+seed*0.48,0.0,1.0));
	ink = vec4(color,alpha*strength*COLOR.a);
	float width = (1.0-0.67*life)*clamp(scale_px*0.014,1.8,6.0);
	VERTEX = mix(a,b,UV.x) + normal*(UV.y-0.5)*width;
}

void fragment() {
	float d = (UV.y-0.5)*2.0;
	float alpha = ink.a*exp(-d*d*4.8);
	COLOR = vec4(ink.rgb*alpha,dark ? alpha*0.32 : alpha);
}
