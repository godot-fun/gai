shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "Dust.gdshaderinc"
uniform vec4 ends;
uniform vec2 lead;
uniform float bead_radius;
uniform float progress;

vec2 follow(float u) {
	vec2 p = mix(ends.xy,ends.zw,u);
	if (act==1) {
		p.y = mix(ends.y,ends.w,smoothstep(0.0,1.0,u))-71.0*sin(u*PI)+16.0*sin(u*TAU);
	} else if (act==2) {
		p.y = mix(ends.y,ends.w,smoothstep(0.0,1.0,u))+4.0*sin(PI*u);
	} else if (act==4) {
		p.y = mix(ends.y,ends.w,smoothstep(0.0,1.0,u))-79.0*sq(sin(PI*u));
	} else {
		p.y -= sin(PI*u)*117.0;
	}
	return p;
}

Grain sample_grain(int i, int j, vec4 s, vec4 h) {
	vec2 p = lead;
	float v = progress;
	if (act!=0) { p = follow(v); }
	vec3 col = act==0 ? mix(GOLD,JADE,smoothstep(0.08,0.43,v)) : GOLD;
	if (i==0) { return spark(p,IVORY,1.54,max(2.7,0.12*bead_radius+2.6)); }
	if (act==3 && j<812) {
		float angle = TAU*s.x;
		float span = bead_radius+(s.y-0.5)*12.0;
		vec2 offset = polar(angle)*vec2(span,span*mix(0.46,1.0,v));
		return grain(p+offset,mix(GOLD,IVORY,s.z),0.53,0.91+1.44*h.z);
	}
	if (j<439) {
		if (act==2) { return hidden(); }
		return pearl(p,vec2(bead_radius,bead_radius*(1.0+0.055*sin(8.0*v))),col,s,0.62+0.017*bead_radius);
	}
	if (act==0) {
		vec2 tail = vec2(scatter(h).x*12.0+34.0*s.y,-bead_radius-201.0*sq(s.y));
		return grain(p+tail,col,0.41*(1.0-s.y)*h.z*smoothstep(0.06,0.74,v),0.54+1.25*s.z);
	}
	float u = act==2 ? s.x : s.x*v;
	vec2 path = follow(u);
	vec2 noise = scatter(h)*(act==2 ? vec2(1.0,1.43) : vec2(3.0,3.4+12.0*(1.0-s.x)));
	float fade = smoothstep(0.0,act==2 ? 0.048 : 0.23,v);
	if (act==1 || act==3) { fade *= 1.0-smoothstep(0.69,1.0,v); }
	if (act==4) { noise *= 0.32; }
	vec3 tint = act==2 ? mix(IVORY,ICE,u) : mix(GOLD,IVORY,s.z);
	return grain(path+noise,tint,fade*(0.15+0.71*s.x)*(0.52+s.w),0.73+1.58*s.z);
}
#include "Light.gdshaderinc"
