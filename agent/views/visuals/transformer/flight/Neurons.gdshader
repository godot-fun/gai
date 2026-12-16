shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
#include "Space.gdshaderinc"
#include "Cortex.gdshaderinc"

varying vec3 light;
varying float star;
varying float strength;

void vertex() {
	int id = INSTANCE_ID*packet.x + int(VERTEX.z);
	int i = id%42;
	int j = id/42;
	vec4 a = rand4(id+1753);
	vec4 b = rand4(id+68721);
	vec3 cell = nucleus(i);
	float beat = spark_time(i);
	vec3 p = cell;
	vec3 color = nerve_color(i);
	float size;
	if (j==0) {
		star = 1.0;
		strength = beat;
		size = 2.8+1.7*beat;
	} else {
		star = 0.0;
		float u = pow(a.x,1.48);
		p += dendrite(i,int(b.y*14.0),b,u);
		p += (a.yzw-0.5)*(0.17+0.72*u + 1.8*pow(b.w,5.0));
		color = mix(color,WHITE,0.14+0.41*(1.0-u));
		float pulse = 0.52+0.48*cos(u*13.0-clock.y*3.78+6.28*a.x);
		strength = (0.11+0.72*pow(b.z,4.0))*(0.3+0.66*beat+0.81*pow(pulse,6.0))*(1.0-0.43*u);
		size = 0.014+0.034*pow(a.z,3.0);
	}
	float depth = -(VIEW_MATRIX*vec4(p,1.0)).z;
	float px = max(0.001,depth/optics.x);
	float blur = (1.0-smoothstep(1.0,6.4,depth))*(1.0-star);
	float r = max(size,px*1.23)*(1.0+blur*4.6);
	light = color*lens_gate(depth,61.0)*min(1.0,size/px)/(1.0+3.41*blur)*(1.0-0.78*smoothstep(18.0,48.0,depth));
	if (j==0) {
		light *= 1.2*(1.0-0.91*smoothstep(14.0,38.0,depth));
	}
	VERTEX = billboard(p,(UV*2.0-1.0)*r,INV_VIEW_MATRIX);
	if (id >= packet.y) { VERTEX = vec3(0.0); }
}

void fragment() {
	vec2 p = UV*2.0-1.0;
	float d = dot(p,p);
	vec3 color = light*exp(-d*4.9)*strength;
	if (star>0.5) {
		float flare = gauss(p.y*107.0)*gauss(p.x*3.7)+0.36*gauss(p.x*78.0)*gauss(p.y*6.85);
		color = light*(0.17*exp(-d*4.4)+0.41*exp(-d*23.0)+1.35*exp(-d*122.0)+flare*0.56);
		color *= 0.67+0.94*strength;
		color += vec3(1.0,0.94,0.83)*light.g*1.8*exp(-d*432.0);
	}
	ALBEDO = color;
	ALPHA = 1.0;
}
