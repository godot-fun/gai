shader_type canvas_item;
render_mode unshaded;

uniform float phase;
uniform vec2 view_size;
uniform bool daylight;
varying float depth;
varying float shimmer;

#include "res://agent/views/visuals/go_board/Silk.gdshaderinc"

// A fan folds at its stem, flashes in the light, then turns edge-on.
void vertex() {
	float id = float(INSTANCE_ID);
	vec2 seed = vec2(id,7.31);
	float a = hash21(seed);
	float b = hash21(seed+2.78);
	depth = pow(hash21(seed+11.37),1.95);
	float t = phase*(0.047+0.049*depth) + a;
	float y = fract(t)*1.30-0.15;
	float drift = sin(phase*0.79+10.0*b);
	float flutter = cos(phase*(1.35+a)+id*3.7);
	float margin = 0.005+0.253*b+0.048*drift;
	vec2 pos = vec2(mod(id,2.0)<0.5 ? margin : 1.0-margin,y);
	pos.y += 0.023*sin(phase*1.6+id);
	float angle = id*4.0+0.72*drift+phase*(0.39-b*0.73);
	vec2 axis = vec2(cos(angle),sin(angle));
	vec2 side = vec2(-axis.y,axis.x);
	float size = min(view_size.x*0.8,view_size.y)*(0.012+0.034*depth);
	VERTEX = pos*view_size+size*(VERTEX.x*axis*(0.58+0.36*flutter)+VERTEX.y*side);
	shimmer = 0.5+0.5*sin(phase*2.14+id);
}

void fragment() {
	vec2 p = (UV-vec2(0.5,0.65))*2.0;
	p.y -= 0.31*p.x*p.x;
	float angle = atan(p.x,-p.y);
	float len = length(p);
	float notch = 0.22*exp(-abs(angle)*16.0);
	float tip = 0.805-0.22*pow(abs(angle),1.6)-notch+0.026*cos(angle*19.0);
	float aa = max(fwidth(len)*0.75,0.01)+0.09*depth*depth;
	float fan = (1.0-smoothstep(tip-aa,tip+aa,len))*(1.0-smoothstep(1.13,1.4,abs(angle)));
	float stem = (1.0-smoothstep(0.013,0.035+aa,abs(p.x-0.47*p.y*p.y)))*(1.0-smoothstep(0.47,0.59,p.y))*step(0.0,p.y);
	float vein = 0.5+0.5*cos(angle*28.0);
	vec3 gold = mix(vec3(0.73,0.26,0.04),vec3(1.0,0.84,0.32),0.3+0.51*len+vein*0.16);
	gold += vec3(0.19,0.17,0.14)*shimmer;
	if (daylight) { gold *= vec3(0.83,0.74,0.60); }
	COLOR = vec4(gold,max(fan,stem)*COLOR.a*(0.38+0.41*depth)*(0.74+0.26*shimmer));
}
