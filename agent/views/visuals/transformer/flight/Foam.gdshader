shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
#include "Space.gdshaderinc"
#include "Fold.gdshaderinc"

varying vec3 ink;
varying float sparkle;

void vertex() {
	int id = INSTANCE_ID*packet.x + int(VERTEX.z);
	vec4 a = rand4(id+28841);
	vec4 b = rand4(id+67101);
	float face = id%2==0 ? 1.0 : -1.0;
	int pixel = id/2;
	float x = (float(pixel%216)/215.0-0.5)*38.0;
	float s = 109.0+float(pixel/216)*0.206;
	float noise = pow(a.x,4.0);
	x += (a.y-0.5)*noise*1.73;
	vec3 hue;
	float crest;
	vec3 p = surface(x,s,face,0.2*sin(x*0.31)+noise*(a.z-0.5)*1.84,hue,crest);
	p += (b.xyz-0.5)*(0.015+1.27*noise);
	float depth = -(VIEW_MATRIX*vec4(p,1.0)).z;
	float px = max(0.0001,depth/optics.x);
	float fire = 0.55+0.45*sin(x*0.85+s*0.51-3.18*clock.y+a.x);
	float radius = 0.021+0.033*pow(b.y,3.0);
	float blur = 1.0-smoothstep(1.8,8.0,depth);
	float gain = (0.16+0.74*crest+0.46*pow(fire,5.0))*(0.18+0.71*sqrt(a.y));
	sparkle = smoothstep(0.9937,1.0,b.w)*fire;
	float size = max(px*1.37,radius)*(1.0+blur*3.45+6.4*sparkle);
	ink = mix(hue,WHITE,sparkle*0.49)*gain*2.27*shore(x,s)*lens_gate(depth,50.0)*min(1.0,radius/px)/(1.0+2.75*blur);
	VERTEX = billboard(p,(UV*2.0-1.0)*size,INV_VIEW_MATRIX);
	if (id >= packet.y) { VERTEX = vec3(0.0); }
}

void fragment() {
	vec2 p = UV*2.0-1.0;
	float d = dot(p,p);
	float light = exp(-4.9*d)+sparkle*(2.7*exp(-146.0*d)+1.9*gauss(p.y*51.0)*gauss(p.x*2.35));
	ALBEDO = ink*light;
	ALPHA = 1.0;
}
