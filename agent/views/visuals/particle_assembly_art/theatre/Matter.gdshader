shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "Dust.gdshaderinc"
uniform bool linked;
uniform vec2 arrow;
#include "Pigment.gdshaderinc"

// The puncture travels around a sphere. Once the skin has rolled back,
// unsupported liquid retains its volume briefly before individual parcels fall.
Grain balloon(int j, vec4 s, vec4 h) {
	float dt = seconds-1.14;
	float roll = smoothstep(0.0,0.77,dt);
	float release = max(0.0,dt-0.62);
	vec2 center = vec2(581.0,289.0+5.0*sin(3.0*seconds));
	float angle = TAU*s.y;
	float yaw = acos(2.0*s.x-1.0);
	vec2 axis = polar(angle);
	if (j<371) {
		float front = PI*roll;
		float curl = max(0.0,front-yaw);
		float wave = 0.07*sin(15.0*angle+dt*9.0)+0.029*cos(angle*31.0);
		float phase = max(yaw,front+wave*sin(front));
		float rim = 1.0-smoothstep(0.0,0.087,abs(yaw-front));
		float radius = 186.0+13.0*sin(23.0*curl)*sin(front) + 7.0*rim;
		vec2 p = vec2(radius*cos(phase),radius*1.15*sin(phase)*axis.y);
		p.x -= max(0.0,dt-0.68)*381.0;
		p += scatter(h)*(0.81+10.0*roll*roll);
		float alpha = (1.0-smoothstep(0.71,1.21,dt))*(1.0-0.88*roll*smoothstep(0.0,0.73,curl));
		float sheen = bell(axis.x*5.0) + 0.32*bell((phase-0.81)*9.0);
		float brightness = 0.15+0.42*sheen+0.22*rim+0.16*sat(7.0*curl);
		return grain(center+p,mix(SCARLET,IVORY,0.25*sheen+0.35*rim),alpha*brightness,0.91+1.12*s.z);
	}
	if (j<834) {
		float radius = 174.0*(0.41+0.59*pow(s.z,0.24));
		vec3 volume = radius*vec3(cos(yaw),sin(yaw)*axis.y,sin(yaw)*axis.x);
		float edge = bell(volume.z/39.0)*smoothstep(150.0,174.0,radius);
		float fall = max(0.0,release-0.26*h.z-0.12*axis.y);
		float wobble = 15.0*sin(yaw*9.0+seconds*4.5)*smoothstep(0.0,0.44,release);
		vec2 p = volume.xy*vec2(1.0,1.15) + scatter(h)*(0.73+fall*41.0);
		p.x += wobble+fall*(0.55*volume.x+37.0*sin(8.0*angle));
		p.y += 331.0*sq(fall)+fall*53.0*sin(8.0*yaw);
		float hit = max(0.0,p.y+center.y-565.0);
		p.x += sign(volume.x)*hit*(0.52+0.33*h.z);
		p.y -= hit+91.0*(1.0-exp(-hit*0.013))*h.w*exp(-hit*0.002);
		float fade = 0.29+0.71*smoothstep(-0.19,0.65,dt);
		float light = 0.21+0.31*sq(s.z)+0.52*edge;
		vec3 color = mix(AZURE,JADE,0.5+volume.y/350.0);
		return grain(center+p,mix(color,ICE,0.39*edge),light*fade,0.75+1.62*s.w);
	}
	if (j<883) {
		vec2 point = center+vec2(186.0+733.0*max(0.0,-dt)+261.0*max(0.0,dt),0.0);
		if (j<875) { return filament(point,point+vec2(185.0,0.0),3.5,IVORY,0.38,s); }
		return pearl(point+vec2(180.0,0.0),vec2(10.0),GOLD,s,0.59);
	}
	if (j<912) {
		vec2 tie = center+vec2(0.0,212.0);
		float strength = 1.0-smoothstep(0.24,0.49,dt);
		vec2 p = tie+vec2(21.0*sin(5.2*s.x+seconds)*s.x+scatter(h).x*1.8,213.0*s.x);
		if (s.x<0.08) { p.x += (s.y-0.5)*s.x*357.0; }
		return grain(p,ROSE,0.36*strength,0.79+s.z);
	}
	vec4 group = dice(j+189);
	float d = max(0.0,dt-0.32*group.y);
	vec2 p = polar(group.x*TAU)*vec2(183.0,203.0)*(1.0+d*(0.38+group.z));
	p.y += 102.0*sq(d);
	p.x -= 103.0*d;
	float fade = smoothstep(0.0,0.32,d)*(1.0-smoothstep(1.09,1.93,d));
	return pearl(center+p,vec2(1.4+sq(group.w)*5.3),j%3==0 ? ROSE : ICE,s,fade*0.84);
}

Grain syrup(int j, vec4 s, vec4 h) {
	float lift = smoothstep(0.21,2.68,seconds);
	float dt = seconds-2.93;
	vec2 tool = vec2(503.0+179.0*lift+13.0*sin(2.9*seconds),425.0-275.0*lift);
	if (j<323) {
		float a = s.x*TAU;
		float y = -92.0+172.0*s.y;
		float rib = 0.5+0.5*cos(0.202*y+0.74);
		float radius = sqrt(max(0.0,1.0-sq((y+6.0)/93.0)))*(51.0+22.0*pow(rib,0.34));
		vec3 color = mix(BRASS,GOLD,rib);
		if (j<64) {
			y = -65.0-s.y*612.0;
			radius = 15.0;
			color = IVORY;
		}
		vec2 q = vec2(radius*cos(a),y+radius*0.21*sin(a));
		float lum = 0.14+0.46*bell((cos(a)+0.58)*8.0)+0.25*sq(rib);
		return grain(tool+spin(q,0.99),color,lum*(0.47+h.w),0.74+1.07*s.z);
	}
	if (j<688) {
		float strand = float(j%5)-2.0;
		float gap = smoothstep(0.0,0.59,dt+0.17*abs(strand));
		vec2 left = tool+vec2(-25.0+33.0*strand,52.0-6.0*strand*strand);
		vec2 right = vec2(475.0+61.0*lift+58.0*strand,546.0);
		float cut = 0.64+0.08*sin(strand*19.0);
		bool above = s.x<cut;
		float u = above ? s.x*(1.0-0.78*gap) : 1.0-(1.0-s.x)*(1.0-gap);
		float neck = 1.0-0.91*bell((u-cut)*5.0)*smoothstep(1.8,2.96,seconds);
		float width = (5.7+28.0*exp(-u*11.0)+27.0*exp(-(1.0-u)*15.0))*neck;
		width *= 0.58+0.92*bell(strand);
		float angle = s.y*TAU;
		vec2 p = mix(left,right,u);
		p.x += sin(u*PI)*(-39.0*lift+9.0*sin(seconds*4.0+u*4.0))+cos(angle)*width;
		p.y += 0.17*width*sin(angle);
		float fade = (above ? 1.0-0.58*gap : 1.0-gap)*(0.48+0.52*bell(strand));
		float light = 0.19+0.46*bell((cos(angle)+0.83)*7.0)+0.20*sin(angle+u*9.0+seconds);
		return grain(p,mix(GOLD,IVORY,0.35+0.35*sin(angle)),fade*light,0.67+0.96*s.z);
	}
	if (j<795) {
		int family = j%9;
		vec4 pick = dice(family+105);
		float age = dt+0.58*pick.z;
		float fall = max(0.0,age);
		vec2 pos = vec2(539.0+223.0*(pick.x-0.5)+27.0*fall,320.0+76.0*pick.y+287.0*sq(fall));
		float fade = smoothstep(0.0,0.18,age)*(1.0-smoothstep(507.0,562.0,pos.y));
		float size = 7.0+8.0*pick.z;
		return pearl(pos,vec2(size,size*1.26),GOLD,s,fade*0.68);
	}
	float angle = TAU*s.x;
	float r = sqrt(s.y)*393.0;
	float waves = 0.5+0.5*cos(0.15*r-9.0*seconds);
	float y = 547.0+r*0.18*sin(angle)-12.0*waves*exp(-r/219.0)-27.0*exp(-r/75.0);
	vec2 p = vec2(523.0+r*cos(angle),y);
	float shine = smoothstep(0.8,1.0,waves);
	return grain(p,shine>0.86 ? IVORY : GOLD,(0.16+0.29*shine)*(1.0-smoothstep(141.0,406.0,r)),0.8+1.1*s.z);
}

Grain sample_grain(int i, int j, vec4 s, vec4 h) {
	if (act==0) { return pigment(j,s,h); }
	if (act==1) { return balloon(j,s,h); }
	if (act==2) { return powder(j,s,h); }
	return syrup(j,s,h);
}
#include "Light.gdshaderinc"
