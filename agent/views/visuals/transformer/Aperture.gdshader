shader_type canvas_item;
render_mode unshaded, blend_add;
#include "Field.gdshaderinc"

// Look back down the six openings we flew through. A layer has one thin
// translucent face, a pair of bevels, engraved tracks and a corona. All of
// them share one axis and the same perspective as the surrounding dust.
varying vec3 dye;
varying vec4 optics;
varying vec2 facet;
varying flat int kind;

vec3 gate(int i, float a, float lane, float depth, float spread) {
	vec4 state = layers[i];
	float t = stamps.x;
	float d = float(i)*0.2;
	float h = 1.0-d;
	float l = landing_age();
	float impact = bell((l-0.11-0.50*d)*6.9);
	float breath = 0.5 + 0.5*cos(0.94*t - 3.1*d + state.y);
	float radius = (119.0 + d*164.0 + 13.0*state.x + 8.0*breath + 15.0*impact);
	radius += lane * (12.0+5.0*d) + spread;
	radius *= 1.0+0.16*h*contraction()+0.07*pulse.z;
	float z = (d-0.51)*323.0 + depth + 23.0*state.w;
	vec3 p = vec3(polar(a)*radius,z);
	float hinge = smoothstep(0.22,1.0,cycle.y);
	float tilt = 0.19 + 0.61*sin(t*0.44+1.6*context.z) + 0.17*eye.x;
	float yaw = 0.33*cos(t*0.52+context.y) - 0.21 + 0.14*eye.y;
	float unwind = (1.0-hinge)*(d-0.5)*2.63;
	p.xz = rot(p.xz,tilt + 0.097*state.z + unwind);
	p.yz = rot(p.yz,yaw + 0.14*state.x - unwind*0.7);
	p.xy = rot(p.xy,0.36*sin(t*0.38) + 0.14*context.x);
	p.x *= 1.07;
	return project(p);
}

vec3 glass(float d) {
	vec3 hot = mix(vec3(1.0,0.44,0.13),vec3(0.96,0.24,0.48),smoothstep(0.04,0.45,d));
	vec3 ice = mix(vec3(0.33,0.26,1.0),vec3(0.12,0.89,1.0),smoothstep(0.42,0.94,d));
	return mix(hot,ice,smoothstep(0.21,0.63,d));
}

void vertex() {
	int id = INSTANCE_ID;
	int i = id / 48;
	int part = id % 48;
	float d = float(i)/5.0;
	float direction = (i%2==0) ? -1.0 : 1.0;
	vec4 s = seed4(id+353);
	vec4 state = layers[i];
	float spin = stamps.z * direction * (0.31+0.054*float(i)) + state.x*1.12;
	float phase = UV.x * TAU;
	float a = phase + spin;
	float lane = s.z*2.0-1.0;
	float depth = 0.0;
	float scatter = 0.0;
	float radius = 1.31;
	float strength = 1.0;
	kind = 0;
	if (part == 0) {
		// A ruled band with a thin bevel across each sector.
		kind = 1;
		lane = UV.y*2.0-1.0;
	} else if (part <= 4) {
		lane = (part%2==0 ? 1.0 : -1.0) * (part<=2 ? 1.0 : 0.81);
		radius = part<=2 ? 1.69 : 1.12;
		strength = part<=2 ? 0.71 : 0.33;
	} else if (part <= 12) {
		kind = 2;
		a += 0.05*spin*lane;
		depth = 4.0*sin(phase*4.0+s.w*6.0);
		strength = 0.22+0.37*s.x;
	} else {
		kind = 3;
		a = s.x*TAU + spin*(0.45+0.67*s.y) + (UV.x-0.5)*(1.27+2.36*s.z);
		float ripple = cos(a*3.0+stamps.z*0.83+s.w*3.53) + 0.43*sin(a*7.0+s.x*5.48);
		depth = 62.0*lane+20.0*ripple;
		scatter = ripple*(5.8+20.0*s.y) + (s.z-0.5)*21.0;
		radius = 1.0 + s.w;
		strength = (0.23+0.79*s.z)*s.x;
	}
	// Short sectors close successively as the first light reaches them.
	float progress = cycle.x - 0.48 - 0.084*float(i);
	float active = smoothstep(-0.06,0.37,progress - 0.35*abs(sin(a*0.5)));
	float flash = bell((progress-0.43)*5.5);
	vec3 p = gate(i,a,lane,depth,scatter);
	vec3 q = gate(i,a+0.002,lane,depth,scatter);
	vec2 across = normal_to(q.xy-p.xy);
	float spec = pow(0.5+0.5*sin(3.0*a-1.42*stamps.z + state.z*2.9),7.0);
	float light = 0.35 + 0.75*spec + 0.4*sq(sin(a+stamps.x*0.82));
	float glint = pow(0.5+0.5*cos(a*2.0 + 0.91*stamps.z + 0.82*d),25.0);
	vec3 hue = mix(glass(d),PEARL,0.08+0.44*glint+0.13*spec+0.24*flash);
	float energy = (0.47+0.83*smoothstep(-290.0,194.0,p.z))*(light+0.93*glint+flash*0.65);
	energy *= strength*active*cycle.y*(1.0-revisit)*(1.0-closing());
	energy *= (0.84+0.34*pulse.x+0.24*pulse.y+0.58*pulse.w);
	dye = hue*energy*clearance(p.xy);
	optics = vec4(phase/TAU, UV.y*2.0-1.0, s.z,d);
	facet = vec2(s.x, fract(s.y+0.34*stamps.z));
	VERTEX = p.xy + (kind == 1 ? vec2(0.0) : across*optics.y*max(radius,1.13/px));
}

void fragment() {
	float u = optics.x;
	float v = optics.y;
	float brightness = bell(2.35*v);
	if (kind==1) {
		// Each gate carries a different number of radial divisions.
		float cells = u*(36.0 + 60.0*optics.w);
		float x = fract(cells);
		float aa = clamp(fwidth(cells),0.016,0.32);
		float bar = 1.0 - smoothstep(0.0,1.07*aa,min(x,1.0-x));
		float ridge = 1.0 - smoothstep(0.045,0.23,1.0-abs(v));
		float shade = 0.5 + 0.5*sin(13.23*floor(cells));
		float slice = smoothstep(0.28,0.33,x)*(1.0-smoothstep(0.71,0.84,x));
		float lamp = slice*bell((v+0.45)*6.1)*pow(shade,7.0);
		brightness = 0.029 + 0.063*shade+0.109*ridge+0.16*bar + lamp*0.83;
	} else if (kind==2) {
		float section = fract(u*(11.0+floor(29.0*optics.z))+facet.x);
		brightness *= 0.11 + 0.86*(1.0-smoothstep(0.28,0.44,section));
	} else if (kind==3) {
		float k = u-facet.y;
		brightness *= sin(PI*u)*(0.23+0.36*bell(9.4*k) + 2.13*bell(62.0*k));
	}
	COLOR = vec4(dye*brightness,1.0);
}
