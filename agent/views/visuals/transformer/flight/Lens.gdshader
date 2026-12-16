shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform vec4 frame; // vanishing point uv, speed, velocity of rush
uniform vec2 subject;
uniform float motion;
uniform float dissolve;

vec3 source(vec2 uv,float lod) {
	return textureLod(scene,uv,lod).rgb;
}

void fragment() {
	vec2 p = SCREEN_UV - 0.5;
	vec2 radial = SCREEN_UV - frame.xy;
	float r = dot(p,p);
	float width = clamp(0.013*frame.z+0.54*frame.w,0.0,1.0);
	vec2 step = radial*(0.0016+0.039*width*r);
	vec2 uv = SCREEN_UV;
	vec3 base = source(uv,0.0);
	vec3 c = vec3(source(uv+step*0.173,0.0).r,base.g,source(uv-step*0.153,0.0).b);
	vec3 trail = 0.36*source(uv-step*0.69,0.0) + 0.32*source(uv-step*1.51,0.5)
		+ 0.18*source(uv-step*2.58,1.0)+0.14*source(uv-step*3.84,1.0);
	float edge = smoothstep(0.0,0.44,r);
	vec3 rec = mix(c,trail,edge*width*0.72);
	vec3 soft = source(uv,1.81);
	vec3 mid = source(uv,3.93);
	vec3 atmosphere = source(uv,5.89);
	vec3 glare = max(soft-0.16,vec3(0))*0.48+mid*0.26+atmosphere*0.27;
	// Anamorphic bleed around hot lines, not a full-frame wash.
	for (int i=0;i<4;i++) {
		float x = 0.004*exp2(float(i));
		vec2 dx = vec2(x,0.0);
		glare += (max(source(uv-dx,2.5)-0.35,vec3(0))+max(source(uv+dx,2.5)-0.35,vec3(0)))*0.043;
	}
	vec3 color = rec + glare*(1.0-rec*0.86);
	float Y = dot(color,vec3(0.23,0.64,0.13));
	color = mix(vec3(Y),color,1.14);
	color *= 1.0 - 0.34*edge;
	float grain = fract(52.982*fract(dot(FRAGCOORD.xy,vec2(0.06711056,0.00583715))+motion*0.036));
	color += (grain-0.5)*(0.016+0.029*Y);
	float eclipse = length((uv-subject)*vec2(SCREEN_PIXEL_SIZE.y/SCREEN_PIXEL_SIZE.x,1.0));
	color += dissolve*vec3(1.0,0.71,0.34)*exp(-dot(radial,radial)*6.0)*smoothstep(0.03,0.33,eclipse);
	COLOR = vec4(max(color,vec3(0.0)),1.0);
}
