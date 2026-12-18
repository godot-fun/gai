shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "Dust.gdshaderinc"

const vec2 HUB = vec2(600.0,350.0);
const int PETALS = 12;
const float SECTOR = TAU/12.0;

// The weft arrives tangent to the underside of the drum. The same
// angular displacement drives the machining head and the iris gearing.
float turn(float t) {
	return smoothstep(1.83,4.62,t);
}

vec2 winding(float v) {
	float r = 192.0-30.0*v;
	return HUB+r*polar(PI*0.5-3.75*TAU*v);
}

Grain coil(int i, int j, vec4 s, vec4 h) {
	float feed = turn(seconds);
	if (feed<0.00001) { return hidden(); }
	float u = feed*s.x;
	vec2 p = winding(u);
	float hot = bell((feed-u)*39.0);
	float cool = 1.0-smoothstep(3.95,5.11,seconds);
	if (j<52) {
		float dt = s.x*0.48;
		float then = turn(seconds-dt);
		if (then<0.0001) { return hidden(); }
		vec2 point = winding(then);
		vec2 radial = normalize(point-HUB);
		vec2 velocity = (37.0+206.0*s.y)*radial + (321.0+116.0*h.z)*normal_of(radial);
		point += velocity*dt + scatter(h)*dt*103.0 + vec2(0.0,451.0*sq(dt));
		float gain = (1.0-s.x)*sin(feed*PI);
		return grain(point,mix(SCARLET,IVORY,1.0-s.x),gain*0.79,0.81+1.47*s.z);
	}
	if (i==110) { return spark(winding(feed),PEARL,1.47*cool,6.7); }
	float gain = (0.19+0.47*hot)*(0.5+s.w)*smoothstep(0.0,0.19,feed);
	return grain(p+scatter(h)*1.87,mix(GOLD,IVORY,hot),gain*(0.46+0.54*cool),0.78+1.67*s.z);
}

// Slide opposing quarters onto the hub. The teeth on the inside and
// outside of the brass track travel in opposite directions.
Grain barrel(int j, vec4 s, vec4 h) {
	float a = TAU*s.x;
	float sector = floor(a/SECTOR);
	float quarter = floor(a/(0.5*PI));
	float delay = 0.44+0.13*mod(quarter,2.0);
	float fit = smoothstep(delay,delay+1.35,seconds);
	float run = turn(seconds);
	float spin_up = 3.75*TAU*run;
	float shift = (1.0-fit)*331.0;
	vec2 bias = polar((quarter+0.5)*0.5*PI)*shift;
	float depth = s.y;
	float r = mix(194.0,230.0,depth);
	vec3 col = mix(LAPIS,JADE,h.z);
	float power = 0.13;
	if (j<115) {
		float tooth = mod(s.x*96.0,1.0);
		float teeth = smoothstep(0.03,0.21,tooth)*(1.0-smoothstep(0.52,0.68,tooth));
		r = 224.0 + (9.0+13.0*teeth)*s.y;
		a += spin_up*0.221;
		col = s.y>0.77 ? IVORY : GOLD;
		power = 0.34+0.31*teeth;
	} else if (j<166) {
		a -= spin_up*0.19;
		r = 200.0+21.0*floor(s.y*1.999);
		power = 0.53;
		col = h.y>0.44 ? GOLD : IVORY;
	} else if (j<210) {
		float k = sector*SECTOR;
		r = 210.0;
		vec2 axis = polar(k);
		return pearl(HUB+bias+r*axis,vec2(7.0),JADE,s,fit*0.84);
	} else {
		float scallop = cos((a+0.5*spin_up)*72.0);
		r += 3.34*scallop;
		power += 0.19*bell((r-210.0)*0.28);
		col = scallop>0.61 ? ICE : AZURE;
	}
	float glint = 0.59+0.42*sq(sin(2.5*a+0.17*seconds))+0.37*sq(cos(7.0*a));
	vec2 p = HUB+bias+polar(a)*r+scatter(h)*1.08;
	return grain(p,col,glint*power*fit*(0.48+s.w),0.77+1.37*s.z);
}

// The pivots stay fixed with respect to the inner rotor. Opening the
// diaphragm rotates every curved leaf about its own jewel bearing.
Grain leaf(int j, vec4 s, vec4 h) {
	float id = float(j%PETALS);
	float seat = 1.37+id*0.094;
	float fit = smoothstep(seat,seat+0.94,seconds);
	float open = smoothstep(4.51,5.96,seconds);
	float drive = turn(seconds);
	float a = id*SECTOR-0.35-1.21*drive-0.63*open;
	float t = s.x;
	float half_width = 41.0*(1.0-sq(t))*0.97+1.0;
	float edge = s.y*2.0-1.0;
	vec2 hinge = vec2(146.0,0.0);
	vec2 v = vec2(8.0-151.0*t,28.0*sin(PI*t)-7.0*t+half_width*edge);
	float angle = -1.22*open+0.13*sin(PI*drive)+0.47*(1.0-fit);
	vec2 pos = hinge+spin(v,angle);
	float r = length(pos);
	if (r>160.0) { return hidden(); }
	vec2 bias = polar(a+0.37)*(1.0-fit)*320.0;
	vec2 p = HUB+bias+spin(pos,a);
	float gleam = bell((edge-0.49)*5.0);
	vec3 col = mix(LAPIS,JADE,0.21+0.79*gleam);
	float power = 0.12+0.15*t+0.23*gleam;
	if (abs(edge)>0.91) {
		col = edge<0.0 ? GOLD : ICE;
		power = 0.68;
	}
	if (t<0.14 && abs(edge)<0.54) {
		float ring = abs(length(v)-6.1);
		col = ring<2.0 ? IVORY : SCARLET;
		power += 0.83*bell(ring*0.55);
	}
	float light = 0.81+0.24*cos(4.2*seconds+a*3.0);
	return grain(p+scatter(h)*0.79,col,light*fit*power*(0.51+h.z),0.85+1.35*s.z);
}

Grain light_source(int i, int j, vec4 s, vec4 h) {
	float open = smoothstep(4.51,5.96,seconds);
	float heat = smoothstep(4.45,5.3,seconds);
	float release = smoothstep(6.16,7.92,seconds);
	float breath = 0.5+0.5*sin(seconds*4.17);
	float r = (10.0+66.0*open+3.4*breath)*(1.0-0.68*release);
	float a = TAU*s.y;
	if (i==998) { return spark(HUB,IVORY,heat*2.21,7.3+11.0*open); }
	if (j<75) {
		Grain fire = pearl(HUB,vec2(r),mix(GOLD,IVORY,s.y),s,0.76*heat);
		fire.pos += scatter(h)*3.6;
		return fire;
	}
	if (j<127) {
		float ray = floor(s.x*24.0);
		float k = ray*TAU/24.0+0.57*seconds;
		float stride = (mod(ray,3.0)==0.0 ? 138.0 : 72.0)*s.z;
		vec2 p = HUB+polar(k)*open*(r+stride*(1.0+release));
		float glow = open*sq(1.0-s.z)*(0.72+0.27*sin(6.0*k+seconds*3.0));
		return grain(p+scatter(h)*2.48,IVORY,glow*0.53,0.81+1.19*s.w);
	}
	// A constellation of seeds peels away from the filament after release.
	float age = max(0.0,seconds-5.32-1.31*s.z);
	float dist = 2.0+r+age*(64.0+170.0*h.x);
	float roll = 0.49*age+0.28*sqrt(age)*sin(7.0*a);
	vec2 p = HUB+polar(a+roll)*dist;
	float gain = smoothstep(0.0,0.17,age)*(1.0-smoothstep(0.43,2.26,age));
	if (h.w<0.054) { return spark(p,IVORY,0.94*gain,2.15); }
	return grain(p,mix(GOLD,ICE,s.z),0.44*gain,0.61+1.47*s.w);
}

Grain sample_grain(int i, int j, vec4 s, vec4 h) {
	if (j>=790) { return light_source(i,j-790,s,h); }
	Grain p;
	if (j<175) { p = coil(i,j,s,h); }
	else if (j<443) { p = barrel(j-175,s,h); }
	else { p = leaf(j-443,s,h); }
	float fly = smoothstep(6.08+0.43*s.w,7.69,seconds);
	if (fly>0.0) {
		vec2 d = p.pos-HUB;
		p.pos = HUB+spin(d,fly*(0.72+h.y))*(1.0+fly*(0.53+1.4*s.z));
		p.power *= sq(1.0-fly);
	}
	return p;
}
#include "Light.gdshaderinc"
