shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, alpha_to_coverage;

#include "Watercourse.gdshaderinc"

const float FALL_TIME = 1.24;
varying float channel;
varying float depth;

void vertex() {
	channel = (UV.x-0.5)*0.38;
	vec2 lip = brink(channel);
	depth = water_depth(lip);
	VERTEX = streamline(lip,channel,UV.y*FALL_TIME);
}

void fragment() {
	float t = UV.y*FALL_TIME;
	float travel = t-current();
	float breakup = smoothstep(0.23,1.10,t);
	float bend = grain(vec2(channel*31.0,travel*3.4));
	float x = channel+0.008*breakup*(bend-0.5)+0.0015*sin(t*8.0+elapsed*2.0+channel*58.0);
	float fold = grain(vec2(x*54.0,travel*1.8));
	float jet = grain(vec2(x*204.0,(travel+t*0.14)*5.4));
	float spray = grain(vec2(x*415.0,travel*21.0));
	float lace = 0.47*fold + 0.34*jet + 0.19*spray;
	float edge = grain(vec2(channel*19.0,travel*6.0));
	float fray = (edge-0.66)*0.030+(fold-0.57)*0.021+(jet-0.50)*0.011;
	float stream = smoothstep(0.0,0.016,depth+min(0.0,fray)*smoothstep(0.03,0.94,t));
	float shallows = 1.0-smoothstep(0.0,0.054,depth);
	float foam = smoothstep(0.41,0.82,lace+0.14*breakup+0.13*shallows);
	vec3 water = mix(vec3(0.01,0.24,0.34),vec3(0.20,0.74,0.80),lace);
	water = mix(water,vec3(0.83,0.97,1.0),foam);
	water += vec3(0.52,0.76,0.73)*exp(-t*10.0)*(0.34+spray);
	water += vec3(0.36,0.21,0.07)*pow(jet,4.0)*(0.6+channel*2.7);
	ALBEDO = water + vec3(0.22,0.12,0.045)*activity.y*jet;
	// The water writes depth. The cloud volume, including its moving
	// surface, determines how much of each strand can be seen.
	ALPHA = stream;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
