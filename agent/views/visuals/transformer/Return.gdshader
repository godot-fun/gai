shader_type canvas_item;
render_mode unshaded, blend_add;
#include "Field.gdshaderinc"

uniform vec2 tool_sites[4];
uniform int tool_strands;
varying vec3 ink;
varying float intensity;
varying float head;
varying float flare;
varying float bead;

// A new word first lands at the rim of the context, then re-enters the
// field along three paths. Tools use separate branches and return to it.
vec2 stream(float t, vec2 a, vec2 b, float lane, float side, float lift) {
	float s = sin(PI*t);
	vec2 c = a + vec2(side*31.0 + 22.0*lane,-113.0-lift*56.0);
	vec2 d = b + vec2(47.0*lane + side*63.0,84.0);
	vec2 p = bezier(a,c,d,b,t);
	return p + vec2(15.0*lane + 11.0*sin(6.1*t+side+stamps.x),16.0*lane)*s;
}

// Outbound signals split into three loosely braided bundles. On a real
// result their leading edges reverse course and carry the status back.
vec2 transit(float t, vec2 a, vec2 b, float lane, float group, float spin) {
	float bow = sin(PI*t);
	vec2 delta = b-a;
	vec2 side = normal_to(delta);
	float theta = spin + 5.7*t + 2.094*group + 0.33*lane;
	float y = (42.0+19.0*lane)*sin(theta) + 16.0*sin(theta*1.71);
	vec2 turn = vec2(cos(theta),sin(theta))*38.0;
	return a+delta*t+side*bow*(y+52.0*cos(t*PI))+turn*smoothstep(0.72,1.0,t);
}

void vertex() {
	int id = INSTANCE_ID;
	float u = UV.x;
	vec2 uv = UV*2.0 - 1.0;
	vec4 f = seed4(id+2488);
	vec2 p;
	vec2 next;
	float width = 1.26;
	bead = 0.0;
	flare = 0.0;
	float t = stamps.y;
	float clock = stamps.x;
	float landing = landing_age();
	if (id < 224) {
		int i = id/16;
		int part = id%16;
		int h = part/5;
		vec2 point = ports[i].xy - vec2(0.0, mix(38.0,25.0,fold()));
		float focus = float(i == int(eye.z));
		if (network > 0.0) { point = mix(point,knot(i).xy,smoothstep(0.0,1.0,network)); }
		float show = float(i < count && i <= int(eye.z))*ports[i].z;
		float event = flight.y*float(i==count-1);
		show *= smoothstep(1.39,2.75,t-0.043*float(i));
		if (part == 15) {
			bead = 1.0;
			float quick = bell((t-2.56-0.082*float(i))*5.0);
			intensity = show*(0.44 + 0.77*network + 0.3*focus + 1.67*quick + 1.42*event);
			intensity *= mix(1.0,(inspect ? 0.91 : 0.20)+0.7*focus,fold());
			ink = mix(CYAN,HONEY,max(ports[i].w,focus));
			flare = 0.38+focus*0.44;
			p = point;
			width = 18.0 + 14.0*focus + network*(27.0+51.0*f.x) + 51.0*event + 17.0*quick;
			head = 0.0;
			next = point;
		} else {
			float lane = float(part%5)*0.5 - 1.0;
			float side = float(h)-1.0;
			float v = float(i)/max(1.0,float(count-1));
			float a = 0.21 + v*(TAU-0.42) + 0.18*side;
			vec3 target = manifold(a,0.44+side*0.24,side*0.59,0.9);
			vec2 b = project(target).xy;
			p = stream(u,point,b,lane,side,v);
			next = stream(u+0.003,point,b,lane,side,v);
			float read = smoothstep(4.98,5.86,t-u*0.71);
			float weight = sqrt(weights[i][h]);
			float front = landing*1.62-0.024*float(h)+0.036*lane;
			float flash = bell((u-front)*7.0)*float(i==count-1);
			float guide = 1.0-smoothstep(6.15,7.62,t);
			float trace = inspect ? 0.57 : 0.067;
			float gain = max(guide,trace)*(0.064+weight*0.25);
			gain += (0.29+0.31*weight)*flash;
			intensity = show*read*gain*(1.0-network)*(1.0-u*u)*clearance(p);
			ink = mix(head_color(h),PEARL,flash*0.67);
			head = u - mix(fract(stamps.z*0.38+0.29*side+v*0.46),front,float(i==count-1 && landing < 0.78));
			flare = 1.06;
			width = 1.06 + 0.44*f.w + 0.81*flash;
		}
	} else if (id < 260) {
		float lane = (float(id-224)-17.5)/17.5;
		float travel = feedback_time();
		vec2 a = vec2(13.0*lane,28.0*lane+18.0*sin(6.0*u+2.1*lane+clock));
		p = feedback(u)+sin(u*PI)*a;
		next = feedback(u+0.002)+sin((u+0.002)*PI)*a;
		head = u-travel+0.019*sq(lane);
		float on = smoothstep(0.51,0.68,flight.x)*(1.0-smoothstep(0.91,1.0,flight.x));
		ink = mix(HONEY,PEARL,f.x);
		flare = 0.71;
		intensity = on*(0.037+0.17*bell(head*6.0))*smoothstep(-0.01,0.09,-head);
	} else {
		int slot = (id-260)/tool_strands;
		int thread = (id-260)%tool_strands;
		vec4 tool = tools[slot];
		float spin = tool.y*1.71;
		vec2 tip = tool_sites[slot];
		ink = tool_color(slot);
		if (thread < 18) {
			float lane = float(thread%6)/2.5-1.0;
			float group = float(thread/6);
			float angle = float(slot)*1.56 + 0.4 + 0.13*group;
			vec2 start = mix(ports[int(eye.z)].xy,project(manifold(angle,0.59,lane,0.9)).xy,fold());
			// A long call stays attached as the aperture opens. Distribute
			// its three bundles among the visible causal predecessors.
			if (cycle.x >= 0.0 && revisit > 0.18) {
				int query = max(0,int(eye.z));
				int key = query - (thread/6)*(query+1)/3;
				start = mix(start,knot(key).xy,smoothstep(0.18,0.97,revisit));
			}
			p = transit(u,start,tip,lane,group,spin);
			next = transit(u+0.002,start,tip,lane,group,spin);
			float phase = tool.z < 0.0 ? fract(tool.y*0.79-0.23*group) : 1.0-smoothstep(0.0,0.9,tool.z);
			head = u - phase;
			flare = 1.31;
			ink = mix(ink,head_color(int(group)),0.73*(1.0-u));
			intensity = tool.x*(0.105+0.52*bell(head*7.0))*smoothstep(0.0,0.13,u);
		} else if (thread < tool_strands-1) {
			float a = 1.7*spin + f.z*TAU + (0.71+2.4*f.x)*u;
			float radius = 31.0+16.0*f.y+5.0*cos(3.0*a+spin);
			p = tip+polar(a)*radius;
			next = tip+polar(a+0.02)*radius;
			ink = mix(ink,PEARL,0.47*f.x);
			head = u-fract(f.x+tool.y);
			intensity = tool.x*(0.31+0.43*f.w)*sin(PI*u);
			flare = 1.53;
			width = 1.61;
		} else {
			p = tip;
			next = p;
			bead = 1.0;
			width = 77.0+22.0*cos(spin*3.0);
			intensity = tool.x*1.27;
			flare = 0.63;
			head = 0.0;
		}
	}
	intensity *= 1.0-closing();
	vec2 offset = bead > 0.5 ? uv : normal_to(next-p)*uv.y;
	VERTEX = intensity > 0.0 ? p+offset*width : vec2(0.0);
}

void fragment() {
	vec2 q = UV*2.0-1.0;
	float x = bell(24.0*head) + 2.6*bell(130.0*head);
	float light = bell(q.y*2.27)*(1.0+flare*x);
	if (bead > 0.5) {
		float d = dot(q,q);
		float spark = bell(q.y*48.0)*bell(q.x*2.61)+bell(q.x*84.0)*bell(q.y*5.76);
		light = 0.124*exp(-4.8*d)+0.53*exp(-61.0*d)+1.18*exp(-295.0*d)+flare*spark;
	}
	COLOR = vec4(ink*light*intensity,1.0);
}
