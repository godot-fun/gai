shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "Dust.gdshaderinc"
const int WIRE = 0;
const int SWORD = 1;
const int BOW = 2;
const int DRIFT = 3;
const int PUPPET = 4;
uniform vec4 pose[11];
uniform vec4 arc[17];
uniform bool linked;
uniform bool crossing;
uniform float loom_glint = -1.0;
#include "Costume.gdshaderinc"

Grain tightrope(int i, int j, vec4 s, vec4 h) {
	float q = pose[9].x;
	float t = q*5.2;
	vec2 anchor = pose[8].xy;
	float weight = pose[8].z;
	float x = 1224.0*s.x-12.0;
	float d = abs(x-anchor.x);
	float down = anchor.y-531.0;
	float y = 531.0 + down * max(0.0,1.0-d/764.0) + 0.63*sin(0.03*x+TAU*q);
	float front = d-537.0*t;
	y += 11.3*sin(front*0.076)*bell(front/86.0)*exp(-0.72*t);
	float dt = t-2.496;
	if (dt > 0.0) {
		float wave = d-407.0*dt;
		y += 6.8*sin(0.048*wave)*bell(wave/85.0)*exp(-0.72*dt);
		y -= 7.1*sin(8.0*dt)*exp(-1.62*dt)*bell(d/206.0);
	} else {
		y = mix(anchor.y,y,smoothstep(0.01,7.0,d));
	}
	if (j<121) {
		float shine = weight*bell(d/93.0)+bell((d-524.0*t)/40.0);
		if (loom_glint>=0.0) {
			float light = bell((x-anchor.x*loom_glint)/37.0);
			shine += 3.2*light*(1.0-smoothstep(0.89,1.0,loom_glint));
		}
		y += 1.11*sin((x+600.0-anchor.x)*0.23+s.z*3.4)+scatter(h).y*(j<104 ? 0.84 : 4.2);
		vec3 col = shine>0.38 ? GOLD : (s.y>0.37 ? ICE : AZURE);
		return grain(vec2(x,y),col,0.106+0.24*sq(s.y)+0.21*shine,0.71+0.94*s.w);
	}
	if (j<149) {
		bool push = j<131;
		float age = mod((push ? dt : t) - s.y*0.16,5.2);
		vec2 p = vec2(anchor.x+scatter(h).x*(push ? 107.0 : 146.0)*age,531.0+(push ? 0.0 : 18.0)+age*(124.0*age-87.0*s.x-51.0));
		if (age>1.72) { return hidden(); }
		float fade = sat(age*10.0)*(1.0-smoothstep(0.25,1.72,age));
		return grain(p,push ? AZURE : GOLD,fade*(0.17+0.74*h.z),0.57+s.w*1.35);
	}
	if (i==999) { return spark(anchor,IVORY,weight*1.83,4.4); }
	return grain(anchor+scatter(s)*vec2(18.0,4.0),GOLD,0.31*weight,1.08+s.w);
}

Grain blade(int j, vec4 s, vec4 h) {
	vec4 prop = pose[10];
	vec2 axis = polar(prop.x);
	vec2 normal = normal_of(axis);
	vec2 grip = pose[7].zw;
	vec2 tip = grip+axis*212.0;
	if (j<29) {
		vec2 back = pose[7].xy;
		return filament(back-vec2(188.0,-136.0),back,12.0,s.y<0.26 ? GOLD : SCARLET,0.34,s);
	}
	if (j<38) {
		vec2 guard = grip+axis*17.0;
		return filament(guard-normal*23.0,guard+normal*23.0,6.0,GOLD,0.71,s);
	}
	if (j<46) { return filament(grip-axis*35.0,grip+axis*18.0,8.5,BRASS,0.67,s); }
	if (j<83) {
		float width = mix(5.9,3.5,s.x)*(1.0-smoothstep(0.88,1.0,s.x));
		vec2 p = mix(grip+axis*17.0,tip,s.x)+normal*((s.y*2.0-1.0)*width-9.0*sin(PI*s.x));
		return grain(p,s.y<0.31 ? JADE : PEARL,0.47*prop.y*(0.4+h.x),0.78+0.83*s.z);
	}
	if (j<89) {
		if (h.z<0.009) { return spark(tip,IVORY,1.17*prop.y,3.6); }
		return grain(tip+scatter(h)*7.0,GOLD,0.27*prop.y,0.67+s.z);
	}
	float f = 15.99*s.y;
	int idx = int(f);
	vec4 line = mix(arc[idx],arc[idx+1],fract(f));
	float r = j<117 ? (1.0-0.007*h.w) : sqrt(s.x);
	vec2 p = mix(line.xy,line.zw,r)+scatter(h)*s.y*(j<117 ? 3.0 : 14.0);
	float age = smoothstep(1.34,1.86,seconds)*(1.0-smoothstep(2.59,3.44,seconds));
	vec3 col = j<117 ? IVORY : mix(LAPIS,JADE,r);
	float gain = (j<117 ? 0.54 : 0.24)*age*sq(r)*(1.0-s.y);
	return grain(p,col,gain*(0.45+s.w),0.80+1.1*s.z);
}

Grain archery(int j, vec4 s, vec4 h) {
	vec2 grip = pose[7].zw;
	vec4 prop = pose[10];
	vec2 nock = pose[8].xy;
	float side = s.z<0.5 ? -1.0 : 1.0;
	float pull = sat((grip.x-prop.x-68.0)/110.0);
	vec2 end = grip+vec2(-64.0-33.0*pull,side*(182.0-14.0*pull));
	if (j<47) {
		vec2 point = mix(grip,end,sq(s.x)) + vec2(14.0*sin(TAU*s.x),side*(182.0-14.0*pull)*s.x*(1.0-s.x));
		point.x += (s.w+s.y-1.0)*(12.0-8.0*s.x);
		return grain(point,s.x>0.92 || s.x<0.12 || h.z<0.22 ? GOLD : JADE,0.45*(0.49+h.x),0.73+0.87*h.w);
	}
	if (j<71) { return filament(end,vec2(prop.x,grip.y),1.94,IVORY,0.34,s); }
	if (linked && (j>=129 || seconds>=2.28)) { return hidden(); }
	float angle = atan(70.0*prop.y-16.0,693.0)*smoothstep(0.0,0.18,prop.y);
	vec2 axis = polar(angle);
	vec2 head = nock + axis*213.0;
	if (j<94) { return filament(nock,head,3.7,GOLD,0.66,s); }
	if (j<103) {
		return filament(head,head-31.0*axis+normal_of(axis)*side*11.0,5.6,ICE,0.85,s);
	}
	if (j<113) {
		return filament(nock+axis*(42.0*s.y),nock+axis*(42.0*s.y-15.0)+normal_of(axis)*side*9.0,3.6,ROSE,0.37,s);
	}
	if (j<129) {
		vec2 p = head + vec2(-310.0*s.x,0.0)+scatter(h)*vec2(9.0,26.0)*s.x;
		return grain(p,IVORY,0.57*sat(prop.y*4.0)*(1.0-s.x),1.52*s.z+0.53);
	}
	float a = max(0.0,prop.y-0.365);
	float q = sat(a*1.67);
	float z = s.x*TAU+q*(h.w-0.5);
	float radius = (126.0+28.0*sin(z*8.0)+24.0*cos(5.0*z))*(0.63+0.35*s.y);
	vec2 p = vec2(915.0,309.0)+polar(z)*radius*vec2(0.32,1.0)+scatter(h)*vec2(9.0,4.0);
	p += vec2(271.0*q*sq(s.y),a*(84.0*a-101.0*h.z))+polar(z)*77.0*q;
	return grain(p,h.x>0.71 ? GOLD : AZURE,(0.28+0.27*q)*(1.0-smoothstep(0.54,1.59,a)),0.78+1.44*s.w);
}

Grain spacewalk(int j, vec4 s, vec4 h) {
	vec2 hip = pose[0].xy;
	vec2 shoulder = pose[0].zw;
	if (j<41) {
		vec2 p = mix(hip,vec2(-41.0,659.0),s.x);
		p += vec2(133.0,85.0)*sin(PI*s.x*2.0)*sin(PI*s.x);
		p.y += 52.0*sin(s.x*8.0-seconds)*s.x+scatter(h).y*1.47;
		return grain(p,s.y>0.6 ? IVORY : JADE,0.29,0.84+s.z);
	}
	if (j<113) {
		vec2 p = mix(hip,shoulder,s.x)+spin(vec2(-39.0+23.0*(s.y-0.5),-7.0),radians(pose[1].w));
		bool border = s.y<0.09 || s.y>0.91 || s.x<0.06 || s.x>0.94;
		return grain(p,border ? IVORY : LAPIS,border ? 0.53 : 0.18,0.73+s.z);
	}
	vec4 prop = pose[10];
	vec2 center = prop.xy;
	float yaw = prop.z;
	vec3 x = vec3(cos(yaw),0.0,sin(yaw));
	vec3 y = vec3(0.0,1.0,0.0);
	vec3 z = cross(x,y);
	vec3 local = vec3(1.0);
	local[j%3] = s.x*2.0-1.0;
	local[(j+1)%3] = s.y>0.5 ? -1.0 : 1.0;
	local[(j+2)%3] = s.z>0.5 ? -1.0 : 1.0;
	if (j>218) { local[(j+1)%3] = 2.0*s.y-1.0; }
	vec3 v = (x*local.x+y*local.y+z*local.z)*60.0;
	v.yz = spin(v.yz,0.31+0.51*prop.z);
	vec2 p = center+spin(v.xy,yaw*0.38)+scatter(h)*1.38;
	float light = 0.62+0.38*sin(v.y*0.069+seconds*2.0);
	return grain(p,j>218 ? AZURE : IVORY,(j>218 ? 0.13 : 0.31)*(1.0+v.z*0.009)*light,0.72+s.w);
}

Grain strings(int j, vec4 s, vec4 h) {
	vec4 control = pose[10];
	float which = floor(s.z*5.0);
	vec2 lower = pose[1].xy;
	if (which==0.0) { lower = pose[5].zw; }
	if (which==1.0) { lower = pose[2].xy; }
	if (which==3.0) { lower = pose[3].xy; }
	if (which==4.0) { lower = pose[6].zw; }
	vec2 top = vec2(584.0+131.0*(which-2.0),74.0+24.0*sin(2.1*seconds)*(which-2.0));
	vec2 p = mix(top,lower,s.x);
	float broken = control.x*(1.0-control.y);
	if (which==4.0) {
		float curl = broken*(0.57+0.43*sin(control.z*6.0));
		p.y -= broken*159.0*sq(s.x);
		p.x += curl*52.0*sin(s.x*7.7+control.z*4.0)*s.x;
	}
	p += scatter(h)*0.94;
	if (j<178) {
		float lamp = bell((s.x-fract(seconds*0.78-which*0.09))*13.0);
		return grain(p,which==4.0 ? mix(ICE,SCARLET,broken) : GOLD,0.11+lamp*0.52,0.64+0.88*s.w);
	}
	if (j<221) {
		return filament(vec2(270.0,74.0-57.5*sin(seconds*2.1)),vec2(898.0,74.0+57.5*sin(seconds*2.1)),11.0,BRASS,0.25,s);
	}
	if (j<247) { return pearl(lower,vec2(8.5),JADE,s,0.47); }
	if (j>=269) { return hidden(); }
	vec2 offset = polar(TAU*s.y)*s.w*(21.0+118.0*control.z);
	offset.y += control.z*(control.z*158.0-91.0*h.z);
	return grain(pose[6].zw+offset,ROSE,0.39*broken*(1.0-smoothstep(0.36,1.2,control.z)),0.67+1.0*s.z);
}

Grain sample_grain(int i, int j, vec4 s, vec4 h) {
	if (j<160) { return leg(j/80,j%80,s,h); }
	if (j<250) { return arm((j-160)/45,(j-160)%45,s,h); }
	if (j<354) { return jacket(j-250,s,h); }
	if (j<414) { return portrait(j-354,s,h); }
	if (act==DRIFT) {
		if (j>780) { return hidden(); }
		return spacewalk(j-414,s,h);
	}
	if (act==PUPPET) { return strings(j-414,s,h); }
	if (j<488) { return skirt(s,h); }
	if (j<850) { return train(j<701,s,h); }
	if (act==SWORD) { return blade(j-850,s,h); }
	if (act==BOW) { return archery(j-850,s,h); }
	if (crossing) { return hidden(); }
	return tightrope(i,j-850,s,h);
}

#include "Light.gdshaderinc"
