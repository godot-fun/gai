shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
#include "Space.gdshaderinc"
#include "Sun.gdshaderinc"
varying vec3 ink;
varying float spark;

void vertex() {
	int id = INSTANCE_ID*packet.x + int(VERTEX.z);
	vec4 a = rand4(id+4812);
	vec4 b = rand4(id+44781);
	float t = clock.y;
	float theta = a.x*TAU+0.093*t+0.062*sin(t*0.74+a.y*6.0);
	float v = 0.5-0.5*cos(a.y*PI);
	float plane = (a.z-0.5)*2.0;
	float wander = pow(b.x,7.6);
	vec3 hue;
	float charge;
	vec3 p = solar(theta,v,plane,1.0,hue,charge);
	float roll = t*0.31+a.w*TAU;
	p += (b.zyw-0.5)*(0.27+wander*(3.82+v*6.37));
	p.xy += radial(roll)*(0.12+0.23*v)*a.z;
	float depth = -(VIEW_MATRIX*vec4(p,1.0)).z;
	float px = max(0.0001,depth/optics.x);
	float blur = smoothstep(1.2,4.8,abs(p.z+WELL-0.57))+1.0-smoothstep(0.0,6.0,depth);
	float glint = pow(0.5+0.5*cos(roll+t*2.71+b.y*TAU),7.0);
	float gain = (0.23+0.82*charge+1.22*glint)*(0.19+0.53*pow(b.w,3.0));
	float r = 0.015+0.027*b.y;
	spark = smoothstep(0.9987,1.0,a.w)*glint;
	float size = max(px*1.06,r)*(1.0+blur*3.6+spark*11.0);
	gain *= min(1.0,r/px)*window(depth,0.71,3.8,34.0,72.0)/(1.0+4.86*blur);
	ink = mix(hue,WHITE,0.44*spark)*gain;
	VERTEX = billboard(p,(UV*2.0-1.0)*size,INV_VIEW_MATRIX);
	if (id >= packet.y) { VERTEX = vec3(0.0); }
}

void fragment() {
	vec2 p = UV*2.0-1.0;
	float d = dot(p,p);
	float k = exp(-d*5.2)+spark*(1.37*exp(-d*116.0)+gauss(p.x*2.79)*gauss(57.0*p.y));
	ALBEDO = ink*k;
	ALPHA = 1.0;
}
