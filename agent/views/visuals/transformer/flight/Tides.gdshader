shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
#include "Space.gdshaderinc"
#include "Fold.gdshaderinc"

varying vec3 ink;
varying float haze;

vec3 sail(float u,vec4 a,vec4 b,float face,bool transverse,out vec3 color,out float glow,out float opacity) {
	float t = clock.y;
	float level = a.z*1.84-0.92+(b.w-0.5)*0.12;
	float x;
	float s;
	if (transverse) {
		x = (u-0.5)*44.0;
		s = 109.0 + 75.0*a.x + (b.x-0.5)*1.62;
		s += 0.41*sin(6.28*u+0.96*t+a.x*25.0);
	} else {
		s = 109.0+u*75.0;
		x = (a.x-0.5)*42.0+(b.x-0.5)*1.15+2.71*sin(4.4*u+t*0.54+a.x*16.0);
	}
	vec3 p = surface(x,s,face,level,color,glow);
	opacity = shore(x,s);
	return p;
}

void vertex() {
	int i = INSTANCE_ID;
	vec4 a = rand4(i/13+187);
	vec4 b = rand4(i+96);
	float face = (i/13)%2==0 ? -1.0 : 1.0;
	bool transverse = i < 13*80;
	float u = UV.x;
	vec3 color;
	float glow;
	float edge;
	vec3 spare;
	float v;
	float w;
	vec3 p = sail(u,a,b,face,transverse,color,glow,edge);
	vec3 q = sail(u+0.001,a,b,face,transverse,spare,v,w);
	float depth = -(VIEW_MATRIX*vec4(p,1.0)).z;
	float px = max(0.0001,depth/optics.x);
	float width = 0.015+0.017*b.y;
	float pulse = pow(0.5+0.5*cos(17.0*u-2.3*clock.y+b.y*TAU),8.0);
	float light = (0.047+0.24*glow+0.17*pulse)*(0.22+1.0*pow(b.z,2.0));
	haze = 1.0-smoothstep(2.1,8.0,depth);
	if (b.w > 0.89) {
		width *= 4.85;
		light *= 0.16;
	}
	light *= lens_gate(depth,52.0)*edge*min(1.0,width/px)/(1.0+haze*3.7);
	float r = max(1.2*px,width)*(1.0+3.1*haze);
	ink = color*light*3.67;
	VERTEX = ribbon(p,q,UV.y*2.0-1.0,r,VIEW_MATRIX,INV_VIEW_MATRIX);
}

void fragment() {
	ALBEDO = ink*gauss((UV.y*2.0-1.0)*(2.35-0.56*haze));
	ALPHA = 1.0;
}
