shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
#include "Space.gdshaderinc"
#include "Sun.gdshaderinc"

varying vec3 ink;
varying float tip;

vec3 read(float u,vec4 a,float lane,float mass,float angle) {
	float t = clock.y;
	float f = 0.5+0.5*cos(1.79*t+a.w*TAU);
	float r = aperture(angle)+1.4*a.x;
	float end = (4.14 - 3.19*mass - 0.21*f)*(1.0-arrival());
	float phi = angle + u*(0.99+0.31*sin(a.y*TAU+0.56*t)+0.96*arrival());
	phi += 0.18*sin(PI*u) + lane*0.035;
	r = mix(r,end,u);
	vec3 p = vec3(radial(phi)*(r+0.17*lane*sin(PI*u)),0.75+sin(PI*u)*(0.8+a.z)+0.26*f);
	return p+vec3(0.0,0.0,-WELL);
}

void vertex() {
	int i = INSTANCE_ID/12;
	int j = INSTANCE_ID%12;
	float mass = clamp01(sqrt(6.29*bins[i]));
	vec4 a = rand4(i+456);
	vec4 b = rand4(INSTANCE_ID+2965);
	float angle = TAU*(float(i)+0.52*a.y)/48.0+0.22*clock.y;
	float f = 0.5+0.5*cos(1.79*clock.y+a.w*TAU);
	float gain = (1.0+0.62*activity)*(0.27+1.17*mass)*(0.57+0.59*f)*window(clock.x,16.4,17.67,18.84,19.54);
	tip = float(j==11);
	vec3 color = mix(mix(AMBER,SUN,mass),WHITE,0.11+0.73*f);
	if (j==11) {
		vec3 p = read(1.0,a,0.0,mass,angle);
		ink = color*gain*1.19;
		VERTEX = billboard(p,(UV*2.0-1.0)*(0.21+0.53*mass),INV_VIEW_MATRIX);
	} else {
		float lane = float(j-5)*0.2;
		float u = UV.x;
		vec3 p = read(u,a,lane,mass,angle);
		vec3 q = read(u+0.002,a,lane,mass,angle);
		float run = gauss((u-fract(0.73*clock.y+0.12*b.w+a.x))*14.0);
		float glow = 0.084+0.116*b.z+0.33*run;
		ink = color*gain*glow*(0.38+0.61*sin(PI*u));
		VERTEX = ribbon(p,q,UV.y*2.0-1.0,0.027+0.019*b.x,VIEW_MATRIX,INV_VIEW_MATRIX);
	}
}

void fragment() {
	float value = gauss((UV.y*2.0-1.0)*2.63);
	if (tip>0.5) {
		vec2 p = UV*2.0-1.0;
		float d = dot(p,p);
		value = 0.16*exp(-d*5.0) + 0.63*exp(-d*44.0) + 1.89*exp(-d*212.0);
	}
	ALBEDO = ink*value;
	ALPHA = 1.0;
}
