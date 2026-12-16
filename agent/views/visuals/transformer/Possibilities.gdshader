shader_type canvas_item;
render_mode unshaded, blend_add;
#include "Field.gdshaderinc"

varying vec3 dye;
varying float charge;
varying float edge;
varying float tip;

// Unequal lengths and lifetimes. In the absence of a real word these stay
// anonymous, with bud size and penetration controlled by the local softmax.
vec2 reach(float t, float a, float mass, float lane, vec4 s) {
	float grow = contraction();
	float f = s.y*TAU + 0.91*stamps.x;
	float wave = (0.19*sin(3.0*a + stamps.x*0.48) + 0.12*cos(5.0*a - stamps.x*0.77));
	float r = (248.0 + 74.0*s.x)*(1.0+wave) + lane*16.0;
	float end = (124.0 - 89.0*mass + 13.0*sin(f))*(1.0+wave*0.72);
	end *= 1.0-grow;
	float twist = -0.69 + 0.16*sin(f) + 0.094*lane;
	float theta = a + t*twist - 0.31*sin(t*PI) + 0.43*grow;
	vec2 p = polar(theta)*mix(r,end,t);
	p += polar(theta+1.24)*(15.0*lane+14.0*cos(4.0*t+2.0*a))*sin(t*PI);
	float skew = 0.09*sin(stamps.x*0.3+layers[3].x*2.0);
	return origin + rot(p*vec2(1.31,0.78-0.23*eye.w),skew)*(live ? 0.965 : 1.0);
}

void vertex() {
	int bin = INSTANCE_ID/9;
	int part = INSTANCE_ID%9;
	vec4 s = seed4(bin+147);
	vec4 f = seed4(INSTANCE_ID+1384);
	float a = (float(bin)+s.z*0.73)*TAU/48.0 + 0.16*stamps.x + 0.14*layers[1].x;
	float mass = sat(sqrt(8.0*spectrum[bin]));
	float reveal = smoothstep(7.57,8.94,stamps.y - 0.58*s.w);
	float gain = (0.29 + 0.97*mass)*reveal*(1.0-closing())*(1.0-revisit);
	float breathe = 0.5+0.5*sin(2.7*stamps.x+s.x*TAU+layers[0].z);
	float collapse = smoothstep(0.0,0.20,flight.x)*(1.0-smoothstep(0.66,0.97,flight.x));
	gain *= (0.67+0.58*breathe)*(1.0-collapse);
	float lane = (float(part)-3.5)/3.5;
	vec2 uv = UV*2.0-1.0;
	tip = float(part == 8);
	dye = mix(mix(CORAL, GOLD, s.x), PEARL,0.19 + 0.63*mass);
	if (part == 8) {
		vec2 p = reach(1.0,a,mass,0.0,s);
		float r = 7.0+18.0*mass+12.0*breathe*mass;
		edge = 0.0;
		charge = gain*(0.49+1.58*mass);
		VERTEX = p + uv*r;
	} else {
		float t = UV.x;
		vec2 p = reach(t,a,mass,lane,s);
		vec2 next = reach(t+0.001,a,mass,lane,s);
		float phase = fract(stamps.z*(0.32+0.14*s.y)+f.w*0.12+s.x);
		float front = bell((t-phase)*19.0);
		float active = smoothstep(0.12,0.77,t)*(0.35 + 0.65*mass);
		charge = (0.115 + 0.28*f.x + 0.63*front)*gain*active;
		edge = uv.y;
		float radius = 1.24+0.8*f.y+front;
		VERTEX = p + normal_to(next-p)*uv.y*radius;
	}
}

void fragment() {
	float lit = bell(2.23*edge);
	if (tip > 0.5) {
		vec2 p = UV*2.0-1.0;
		float d = dot(p,p);
		lit = 0.073*exp(-4.2*d) + 0.37*exp(-33.0*d) + 1.7*exp(-236.0*d);
	}
	COLOR = vec4(lit*dye*charge,1.0);
}
