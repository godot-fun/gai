shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
#include "Space.gdshaderinc"

varying vec3 ink;
varying float blur;
varying float gleam;
varying float span;

void vertex() {
	int id = INSTANCE_ID*packet.x + int(VERTEX.z);
	vec4 a = rand4(id+970);
	vec4 b = rand4(id+83949);
	float t = clock.y;
	float z = fract(a.z + clock.z*(-1.0/78.0))*78.0 + clock.z;
	float f = smoothstep(185.0,218.0,z);
	float gravity = window(z,191.0,210.0,236.0,244.0);
	float zoom = window(clock.z,205.0,224.0,246.0,269.0);
	float bias = square(a.y);
	float radius = 0.62 + bias*31.0 + 1.6*(1.0-b.y);
	float angle = TAU*a.x + t*0.044 + 0.26*sin(0.72*t + a.y*17.0);
	radius += gravity*2.86;
	vec2 local = radial(angle)*radius;
	local.y += 0.35*cos(t*0.87+b.w*6.28);
	vec3 point = along(z,local);
	vec3 v = (VIEW_MATRIX*vec4(point,1.0)).xyz;
	float depth = -v.z;
	float limit = lens_gate(depth,75.0);
	float focus = 8.3;
	blur = 1.0-smoothstep(0.0,focus*0.8,depth);
	gleam = smoothstep(0.991,1.0,b.x)*(0.5+0.5*cos(t*3.5+6.28*b.y));
	float flicker = 0.55+0.45*sin(TAU*b.z+t*(0.62+b.w));
	float intensity = (0.14+0.82*pow(b.y,4.0))*(0.44+0.56*flicker);
	float temp = a.w*(1.0-f*0.54)+0.54*f;
	vec3 color = hot_color(temp,0.31*b.z);
	float size = (0.005+0.016*pow(a.w,4.0)+0.021*gleam);
	float px = max(0.00001,depth/optics.x);
	float r = max(px*1.08,size)*(1.0 + 4.1*blur + 3.9*gleam);
	vec2 ndc = v.xy/max(0.01,depth);
	vec2 dir = normalize(ndc-axis.xy*optics.y*0.5/optics.x + vec2(0.0001));
	span = 1.0 + min(39.0,length(ndc)*clock.w*(0.0036+0.076*zoom)/max(0.01,r));
	vec2 q = UV*2.0 - 1.0;
	vec2 at = dir*q.x*span + vec2(-dir.y,dir.x)*q.y;
	float soft = 1.0+blur*3.5+span*0.16;
	ink = color * (intensity+gleam*0.53)*(0.60+0.48*zoom)*limit/soft;
	VERTEX = billboard(point,at*r,INV_VIEW_MATRIX);
	if (depth < 0.35 || depth > 75.0) { VERTEX = point; }
	if (id >= packet.y) { VERTEX = vec3(0.0); }
}

void fragment() {
	vec2 p = UV*2.0-1.0;
	float d = dot(p,p);
	float sparkle = exp(-d*5.2)+0.14*blur*gauss((d-0.44)*4.9);
	sparkle += (1.54*exp(-d*86.0)+gauss(40.0*p.y)*gauss(2.7*p.x))*gleam;
	ALBEDO = ink*sparkle;
	ALPHA = 1.0;
}
