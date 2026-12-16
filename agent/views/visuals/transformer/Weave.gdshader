shader_type canvas_item;
render_mode unshaded, blend_add;
#include "Field.gdshaderinc"
#include "Context.gdshaderinc"

varying vec3 dye;
varying float intensity;
varying float shine;
varying float distance_to_front;
varying float sharpness;

// A fine, nearly horizontal wake is the only material present at both ends.
// Its quiet centre leaves the text in the foreground.
vec2 wake(float u, float k, float lane) {
	float x = u*2.0-1.0;
	float t = stamps.x;
	float wave = sin(5.41*x + 0.93*lane + t*0.87) + 0.34*cos(11.0*x + lane*1.5 - t*0.64);
	float fold = sin(4.0*x+0.74*t+lane*1.85);
	float ribbon = 41.0*lane + 72.0*wave*fold + 21.0*sin(lane*3.1+u*8.63+t);
	float span = 0.12 + 1.53*smoothstep(0.10,0.95,abs(x));
	span += imbue()*(1.0-closing())*(1.0-smoothstep(0.43,0.97,abs(x)));
	float y = 512.0 + (ribbon + sin(4.0*x+t)*8.0*k)*span;
	y += 82.0*imbue()*(1.0-closing()) + 14.0*closing();
	return vec2(800.0+x*779.0,y);
}

void vertex() {
	int id = INSTANCE_ID;
	vec4 f = seed4(id+790);
	float u = UV.x;
	float edge = UV.y*2.0-1.0;
	float t = stamps.y;
	float run = stamps.z;
	float radius = 1.28;
	shine = 1.0;
	sharpness = 2.35;
	vec2 p;
	vec2 ahead;
	if (id < 144) {
		float lane = float(id)/71.5-1.0;
		p = wake(u,f.x,lane);
		ahead = wake(u+0.001,f.x,lane);
		float beat = 0.5 + 0.5*cos(lane*4.35+7.0*u-1.72*stamps.x);
		float show = (1.0-smoothstep(1.3,2.94,t))*(1.0-closing()) + closing();
		intensity = (0.026+0.138*beat*sq(f.y))*show*smoothstep(0.0,0.17,min(u,1.0-u));
		dye = mix(mix(COBALT,CYAN,beat),mix(GOLD,PEARL,beat),max(closing(),step(0.84,f.w)));
		distance_to_front = u - fract(run*(0.17+f.y*0.07)+lane*0.16+f.z);
		radius = 1.1+f.x;
		shine = 1.7;
	} else if (id < 648) {
		int key = id-144;
		int i = key/36;
		int head = (key/12)%3;
		float lane = (float(id%12)-5.5)/5.5;
		vec3 curl = plume(i,u,lane,float(head)-1.0);
		vec3 next = plume(i,u+0.002,lane,float(head)-1.0);
		p = curl.xy;
		ahead = next.xy;
		float depth = smoothstep(-114.0,69.0,curl.z);
		float rise = smoothstep(1.33,2.29,t-0.77*u-0.31*float(i)/float(count));
		intensity = rise * (1.0 - smoothstep(3.25,4.41,t)) * float(i<count);
		intensity *= (0.063+0.18*f.y)*(0.3+0.7*depth)*(1.0-0.8*u*u);
		intensity *= smoothstep(0.0,0.15,min(u,1.0-u))*(1.0-closing());
		dye = tone(i,u);
		distance_to_front = u - fract(0.42*run+float(i)*0.083+float(head)*0.18+0.16*f.x);
		shine = 1.48;
		radius = 1.16+0.43*f.z;
	} else {
		// Consecutive groups of twelve describe a triangular row of the
		// prefill map. No masked pair receives an instance.
		int key = id-648;
		int pair = key/12;
		int dst = int(floor((sqrt(1.0 + 8.0*float(pair))-1.0)*0.5));
		int src = pair-dst*(dst+1)/2;
		int head = (key/4)%3;
		float lane = (float(id%4)-1.5)/1.5 + (f.w-0.5)*0.51;
		float strength = sqrt(weight_at(src,dst,head));
		vec3 path = arc(src,dst,head,u,lane);
		vec3 next = arc(src,dst,head,u+0.001,lane);
		p = path.xy;
		ahead = next.xy;
		float order = float(dst)/float(count);
		float gain = smoothstep(3.02,3.53,t-0.75*u-0.43*order-0.11*float(head));
		gain *= max(network, 1.0-smoothstep(5.34,6.72,t-0.24*u));
		if (inspect) { gain *= float(dst == int(eye.z))*1.46; }
		float depth = 0.43+0.57*smoothstep(-137.0,132.0,path.z);
		float peak = 0.5 + 0.5*cos(9.0*u + 4.21*f.y + float(dst) - run*2.11);
		float highlight = dst == int(eye.z) ? 1.53 : 0.22 + 0.58*bell((t-3.35-order*1.46-u*0.51)*4.38);
		gain *= mix(highlight,0.87,network) * (0.077 + 0.55*strength)*(0.41+0.59*peak)*depth;
		intensity = gain*(1.0-closing())*(0.15+0.85*smoothstep(0.0,0.22,min(u,1.0-u)));
		dye = mix(head_color(head),tone(dst,0.46),network*0.39);
		intensity *= clearance(p);
		distance_to_front = u - fract(0.56*run - 0.13*float(head) + 0.03*lane - 0.4*order);
		shine = 0.76 + strength*1.69;
		radius = 0.93 + strength*0.86 + 0.37*f.y;
	}
	VERTEX = intensity > 0.0 ? p+normal_to(ahead-p)*edge*max(1.06/px,radius) : vec2(0.0);
}

void fragment() {
	float d = distance_to_front;
	float point = 0.87*bell(d*24.0) + 3.1*bell(d*112.0);
	float after = 0.83*bell(d*12.0)*step(d,0.0);
	vec3 color = dye*(0.83+shine*after) + (dye+0.29)*point*shine;
	COLOR = vec4(color*intensity*bell((UV.y*2.0-1.0)*sharpness),1.0);
}
