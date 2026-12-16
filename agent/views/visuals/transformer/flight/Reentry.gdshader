shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
#include "Space.gdshaderinc"

varying vec3 light;
varying float beam;

// An elongated 3D shutter sweep. A new stream does not reset until its tail
// is behind the lens. The travel of the viewer creates the perspective spread.
vec3 jet(vec4 a,vec4 b,float u) {
	float t = clock.y;
	float length = 1.86+31.0*pow(a.z,3.0);
	float s = 214.0+a.x*144.0-length*u;
	float theta = a.y*TAU+0.087*t+0.0021*(s-230.0)+0.011*(b.y-0.5);
	float r = 2.72+(0.5+0.5*square(a.w))*square(a.w)*27.4+0.089*b.z;
	r += 1.63*cos(2.0*theta+t*0.23)*smoothstep(82.0,380.0,s);
	theta += 0.069*sin(0.084*s+theta*2.0+0.34*t);
	vec2 bender = vec2(1.26,0.91)*radial(theta)*r;
	bender.x += min(7.5,0.0011*square(s-258.0));
	return along(s,bender);
}

void vertex() {
	vec4 a = rand4(INSTANCE_ID/3+739);
	vec4 b = rand4(INSTANCE_ID+67249);
	float u = UV.x;
	vec3 p = jet(a,b,u);
	vec3 q = jet(a,b,u+0.005);
	float depth = -(VIEW_MATRIX*vec4(p,1.0)).z;
	float px = max(0.0001,depth/optics.x);
	float plume = smoothstep(0.934,0.98,b.y);
	float scale = (0.012+0.039*pow(b.x,5.0))*(1.0+4.1*plume);
	float grip = square(1.0-u)*smoothstep(0.0,0.12,u);
	float warm = smoothstep(0.27,0.7,a.z+0.26*cos(a.y*14.0));
	vec3 hue = mix(mix(OCEAN,ICE,b.x),mix(FIRE,SUN,b.x),warm);
	float front = gauss((u-0.11)*32.0);
	float gain = (0.17+1.06*pow(b.w,4.0))*(grip+0.87*front);
	gain *= window(depth,0.64,5.4,39.0,104.0)*window(clock.x,20.42,21.36,22.63,24.12);
	gain *= (1.0-0.79*plume)*min(1.0,scale/px);
	light = mix(hue,WHITE,0.61*front)*gain;
	beam = 2.39+0.46*a.y;
	VERTEX = ribbon(p,q,UV.y*2.0-1.0,max(1.19*px,scale),VIEW_MATRIX,INV_VIEW_MATRIX);
}

void fragment() {
	ALBEDO = light*gauss((UV.y*2.0-1.0)*beam);
	ALPHA = 1.0;
}
