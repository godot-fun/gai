shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
#include "Space.gdshaderinc"

#include "Trail.gdshaderinc"

varying vec3 ink;

vec3 filament(float u, vec4 a, vec4 b,mat4 eye) {
	float f = 11.999*pow(clamp01(u),1.08);
	int i = clamp(int(f),0,11);
	vec3 q = mix(wake[i],wake[i+1],fract(f));
	float phase = a.x*TAU+u*3.2+0.74*clock.y;
	float r = (0.17+0.14*a.y+0.19*u)*(0.89+0.21*b.z);
	vec2 curl = radial(phase+0.27*b.x)*r;
	curl += vec2(0.04*u*cos(8.1*phase+b.y),0.05*u*sin(6.2*phase));
	vec3 tail = billboard(q,curl*lead.w,eye);
	return mix(tail,comet(u,a,b,eye),ride.y);
}

void vertex() {
	vec4 a = rand4(INSTANCE_ID/8+1753);
	vec4 b = rand4(INSTANCE_ID+8527);
	float u = UV.x;
	vec3 p = filament(u,a,b,INV_VIEW_MATRIX);
	vec3 q = filament(u+0.002,a,b,INV_VIEW_MATRIX);
	float depth = -(VIEW_MATRIX*vec4(p,1.0)).z;
	float px = max(0.0001,depth/optics.x);
	float separation = length(wake[0]-wake[12]);
	float fire = ride.y;
	float rise = mix(smoothstep(0.36,1.5,separation),window(clock.x,20.27,21.24,23.0,24.02),fire);
	rise *= smoothstep(0.01,0.21-0.14*fire,u);
	float wave = square(0.5+0.5*cos(11.0*u+clock.y*3.1+a.z*TAU));
	float fade = smoothstep(0.48,2.44,depth)*(1.0-smoothstep(0.38,1.0,u));
	float value = ride.x*ride.w*fade*rise*(0.104+0.24*wave)*(0.23+0.81*b.y);
	value *= (1.0+1.39*fire)*(1.0+0.43*activity);
	ink = mix(mix(INDIGO,ICE,a.z),mix(FIRE,SUN,a.z),ride.y)*value;
	float r = max(1.34*px, (0.0042+0.0053*b.w)*lead.w);
	VERTEX = ribbon(p,q,UV.y*2.0-1.0,r,VIEW_MATRIX,INV_VIEW_MATRIX);
}
void fragment() {
	ALBEDO = ink*gauss((UV.y*2.0-1.0)*2.64);
	ALPHA = 1.0;
}
