shader_type canvas_item;
render_mode unshaded, blend_add;
#include "Field.gdshaderinc"
#include "Imprint.gdshaderinc"

uniform int block_size;

varying vec3 ink;
varying vec2 glow;

// First condense into a legible word, then let it fall into its own position
// in the next context. The broad tail follows the same Bézier as its core.
void vertex() {
	int id = INSTANCE_ID*block_size + int(VERTEX.x);
	vec4 s = seed4(id + 341);
	vec4 f = seed4(id + 1940851);
	float delay = 0.055*(f.y + s.x) + 0.018*f.x;
	float phase = flight.x;
	float lock = smoothstep(0.006,0.185,phase-delay);
	float travel = feedback_time();
	float tail = smoothstep(0.52+0.16*pow(s.w,4.0),1.0,phase);
	float orbit = s.z*TAU + 0.24*stamps.z;
	float depth = 2.0*f.z-1.0;
	float scatter = (1.0-lock);
	float breadth = sin(PI*tail);
	float flare = 0.0;
	vec3 stamp = cast_type(word,s.xy);
	float scale = min(212.0/max(1.0,word.w),353.0/max(1.0,word.z));
	vec2 offset = stamp.xy*scale;
	vec2 ray = polar(orbit - 1.73*lock + 0.37*depth);
	float free = pow(f.w,8.0);
	vec2 at = feedback(tail);
	at += ray*scatter*(78.0+234.0*f.x)*vec2(1.4,0.81);
	at += rot(offset,scatter*1.57 - breadth*depth*0.15)*mix(1.0,0.143,smoothstep(0.0,0.89,travel));
	at += polar(orbit + stamps.x + f.y*2.0)*(1.0+206.0*breadth*pow(f.x,7.0)+free*(8.0 + 41.0*s.w));
	float area = clamp(word.z*word.w*scale*scale/34000.0,0.18,1.34);
	float light = (0.17+0.95*sq(f.x))*stamp.z*area;
	light *= smoothstep(0.0,0.13,phase)*(1.0-smoothstep(0.86,1.0,phase));
	light *= (0.82+0.18*sin(f.z*TAU+stamps.z*5.3))*(1.0-0.78*travel);
	light *= 0.34 + 0.19*lock;
	float scan = bell((stamp.y*scale*0.0032 + 0.83-phase*2.27)*6.0);
	float radius = 1.01 + 1.06*f.y + 0.12*scan - 0.56*travel;
	vec3 color = mix(GOLD, PEARL, 0.09+0.68*f.z+0.16*scan);
	color = mix(color, CYAN,0.46*breadth);
	if (s.z > 0.99917) {
		flare = 1.0;
		radius = 12.0 + scan*35.0 + 14.0*f.z;
		light *= 0.45 + 0.74*scan;
	}
	ink = color*light;
	glow = vec2(flare,scan);
	VERTEX = light > 0.0 ? at + (UV*2.0-1.0)*max(radius,1.05/px) : vec2(0.0);
}

void fragment() {
	vec2 p = UV*2.0-1.0;
	float d = dot(p,p);
	float light = exp(-4.9*d);
	if (glow.x > 0.5) {
		light = 0.117*light + 0.52*exp(-56.0*d) + 1.32*exp(-396.0*d);
		light += bell(56.0*p.y)*bell(2.74*p.x)*(0.32+glow.y);
	}
	COLOR = vec4(ink*light,1.0);
}
