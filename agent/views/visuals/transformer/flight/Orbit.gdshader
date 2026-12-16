shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
#include "Space.gdshaderinc"
varying vec3 light;
varying float halo;

vec3 spiral(int i,float u,vec4 a,vec4 b,out vec3 color) {
	float n = float(i);
	vec4 e = residual[i];
	float s = 155.0+9.16*n;
	float d = s-clock.z;
	float t = clock.y;
	float dir = i%2==0 ? 1.0 : -1.0;
	float fire = 1.0-smoothstep(4.1,21.0,d);
	float spin = (0.29+0.36*a.z)*t;
	float angle = dir*(a.x*TAU+spin+(u-0.5)*(0.35+0.94*a.y)+0.012*b.w+e.w*0.83);
	float r = mix(1.32,4.79,fire)+0.4*e.z+(a.w-0.28)*1.1;
	r += 0.34*cos(angle*3.0+n*1.42+0.73*t)+0.023*b.z;
	float wave = sin(4.0*angle+t*1.2)+0.34*cos(11.0*angle-t*0.7);
	r += wave*(0.16+0.43*a.z);
	vec3 p = vec3(radial(angle)*r,0.54+0.86*wave+0.42*a.y);
	p.xz = twist(p.xz,0.31*sin(n*1.87+0.46*t)+0.13*e.y);
	p.yz = twist(p.yz,0.24*cos(n*2.79-0.31*t));
	color = mix(mix(INDIGO,ICE,a.x),mix(FIRE,SUN,a.y),smoothstep(0.4,4.9,n));
	return rail(s)+p;
}

void vertex() {
	int i = INSTANCE_ID/216;
	vec4 a = rand4(INSTANCE_ID/6+9771);
	vec4 b = rand4(INSTANCE_ID+1773);
	vec3 color;
	vec3 unused;
	float u = UV.x;
	vec3 p = spiral(i,u,a,b,color);
	vec3 q = spiral(i,u+0.002,a,b,unused);
	float depth = -(VIEW_MATRIX*vec4(p,1)).z;
	float px = max(0.0001,depth/optics.x);
	float pulse = gauss((u-fract(a.z+clock.y*0.83))*16.0);
	halo = float(b.y>0.76);
	float span = max(0.025+0.032*pow(b.z,4.0),1.09*px)*(1.0+6.0*halo);
	float gain = (0.15+0.71*b.w+0.74*pulse)*sin(PI*u)*lens_gate(depth,43.0);
	light = mix(color,WHITE,0.41*pulse+0.157)*gain*(1.0-0.89*halo);
	VERTEX = ribbon(p,q,UV.y*2.0-1.0,span,VIEW_MATRIX,INV_VIEW_MATRIX);
}
void fragment(){
	ALBEDO = light*gauss((UV.y*2.0-1.0)*2.24);
	ALPHA = 1.0;
}
