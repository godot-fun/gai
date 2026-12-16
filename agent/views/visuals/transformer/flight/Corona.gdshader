shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
#include "Space.gdshaderinc"
#include "Sun.gdshaderinc"
varying vec3 ink;
varying float focus;

vec3 trace(float u,vec4 orbit,vec4 thread,out vec3 color,out float heat) {
	float g = thread.x-0.5;
	float w = u-0.5;
	float t = clock.y;
	float theta = orbit.x*TAU + 0.16*t + w*(0.43+1.13*orbit.z) + g*0.044;
	float drift = sin(2.0*w+orbit.w*TAU+0.76*t);
	float v = 0.05 + pow(orbit.y,1.69)*0.96 + g*0.041 + 0.248*drift;
	float plane = 2.0*orbit.w-1.0+0.16*g;
	return solar(theta,v,plane,0.43,color,heat);
}

void vertex() {
	vec4 orbit = rand4(INSTANCE_ID/18+385);
	vec4 f = rand4(INSTANCE_ID+58311);
	vec3 hue;
	vec3 spare;
	float bright;
	float scratch;
	float u = UV.x;
	vec3 p = trace(u,orbit,f,hue,bright);
	vec3 q = trace(u+0.001,orbit,f,spare,scratch);
	float depth = -(VIEW_MATRIX*vec4(p,1.0)).z;
	float px = max(0.0001,depth/optics.x);
	float blur = smoothstep(1.05,4.5,abs(p.z+WELL-1.0));
	float streak = pow(0.5+0.5*sin(8.5*u-2.3*clock.y+1.7*f.y),8.0);
	float glow = 0.14+0.28*bright+0.47*streak;
	glow *= (0.24+0.7*f.z)*sin(PI*u);
	float fill = 0.016+0.019*f.z;
	float edge = max(1.07*px,fill)*(1.0+blur*4.61);
	glow *= window(depth,0.4,2.16,39.0,72.0)*min(1.0,fill/px)/(1.0+2.74*blur);
	ink = hue*glow;
	focus = 2.46-0.45*blur;
	VERTEX = ribbon(p,q,UV.y*2.0-1.0,edge,VIEW_MATRIX,INV_VIEW_MATRIX);
}

void fragment() {
	ALBEDO = ink*gauss((UV.y*2.0-1.0)*focus);
	ALPHA = 1.0;
}
