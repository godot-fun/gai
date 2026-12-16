shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
#include "Space.gdshaderinc"
#include "Type.gdshaderinc"

#include "Trail.gdshaderinc"
varying vec3 ink;
varying float flash;

void vertex() {
	int id = INSTANCE_ID*packet.x + int(VERTEX.z);
	vec4 a = rand4(id+6091);
	vec4 b = rand4(id+803860);
	vec4 c = rand4(id+58907);
	float t = clock.y;
	float lift = ride.w;
	float temp = ride.y;
	float free = pow(b.y,10.0);
	vec3 stamp = glyph(word,a.xy);
	vec2 plane = stamp.xy;
	float phase = TAU*c.x+1.3*t;
	vec3 at = turn_type(plane,t,lift);
	at.z += (c.z-0.5)*0.054;
	float scatter = ride.z*(0.21+1.4*c.y);
	float flame = free*(0.038 + 0.16*(0.5+0.5*sin(b.x*53.0+t*4.4)));
	at.xy += radial(phase+stamp.y*4.8)*(flame+0.0014)*lift;
	at.xy = twist(at.xy,scatter*2.78) + radial(phase+scatter*2.3)*scatter;
	at.z -= scatter*(0.91+3.08*c.y);
	vec3 p = lead.xyz + mat3(INV_VIEW_MATRIX)*(lead.w*at);
	float streak = 0.0;
	float luminous = 0.30 + 0.65*pow(b.x,4.0);
	float flamelet = 0.54+0.46*cos(t*4.24+phase*2.2);
	float radius = 0.005 + 0.005*a.z;
	float energy = luminous*stamp.z*(1.0-0.66*free)*(1.0-0.67*ride.z);
	if (id >= 20992) {
		// Sparks drift along the actual path traversed by the letter.
		float u = fract(a.x-0.84*t);
		float pos = u*11.999;
		int i = int(pos);
		vec3 tail = mix(wake[i],wake[i+1],fract(pos));
		float cone = 0.056*(1.0+u) + 0.12*pow(u,1.6);
		vec2 curl = radial(phase*2.0+u*9.0)*cone + plane*(1.0-u)*0.53;
		p = billboard(tail,curl*lead.w,INV_VIEW_MATRIX);
		energy = lift*stamp.z*pow(1.0-u,1.5)*(0.046+0.29*pow(b.w,4.0))*flamelet;
		radius *= 0.84+1.1*c.w;
		if (temp>0.99) {
			p = comet(u,rand4((id%112)/8+1753),b,INV_VIEW_MATRIX);
			p = billboard(p,radial(phase)*lead.w*(0.021+0.46*pow(b.z,6.0)),INV_VIEW_MATRIX);
			energy *= 3.85*window(clock.x,20.27,21.14,23.0,24.02);
		}
		streak = u;
	}
	float depth = -(VIEW_MATRIX*vec4(p,1)).z;
	energy *= smoothstep(0.65,2.65,depth);
	float px = max(0.0,depth)/optics.x;
	float size = max(lead.w*radius,px*0.98);
	float fill = clamp(lead.w*radius/max(0.00001,px),0.0,1.0);
	flash = smoothstep(0.9977,0.99999,c.y)*square(flamelet);
	size *= 1.0+flash*9.5;
	vec3 hue = mix(mix(ICE,vec3(0.96,0.997,1.0),0.18+0.64*c.x),mix(AMBER,WHITE,c.x),temp);
	hue = mix(hue,mix(INDIGO,FIRE,temp),0.48*streak);
	float gain = 0.44+0.65*fill;
	gain *= 0.16+0.84*min(1.0,fill*4.7);
	ink = hue * energy * gain * ride.x * (0.88+0.16*flamelet);
	VERTEX = billboard(p,(UV*2.0-1.0)*size,INV_VIEW_MATRIX);
	if (depth<0.38) { VERTEX = lead.xyz; }
	if (id >= packet.y) { VERTEX = vec3(0.0); }
}

void fragment() {
	vec2 p = UV*2.0-1.0;
	float d = dot(p,p);
	float sparkle = exp(-d*(4.9+flash*22.0));
	sparkle += flash*(0.93*gauss(p.y*48.0)*gauss(2.7*p.x)+2.73*exp(-d*286.0)+0.11*exp(-d*5.4));
	ALBEDO = ink*sparkle;
	ALPHA = 1.0;
}
