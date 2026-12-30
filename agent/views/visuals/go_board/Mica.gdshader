shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform float phase;
uniform float pitch;
uniform bool daylight;
varying float intensity;
varying vec3 glow;
varying float shape;
varying float hot;

#include "res://agent/views/visuals/go_board/Silk.gdshaderinc"

// Each burst occupies one slot in a fixed-size instance ring. Only its
// origin, birth time and type are uploaded, never per-frame trajectories.
void vertex() {
	float kind = INSTANCE_CUSTOM.b;
	float born = INSTANCE_CUSTOM.a*1024.0+INSTANCE_CUSTOM.g+INSTANCE_CUSTOM.r;
	float age = phase-born;
	vec2 id = vec2(float(INSTANCE_ID),INSTANCE_CUSTOM.r);
	float a = hash21(id+2.1);
	float b = hash21(id+19.2);
	float c = hash21(id+8.0);
	bool lift = kind>0.5 && kind<2.5;
	bool count = kind>3.5;
	float duration = (lift ? 0.90 : 0.55)*(0.48+0.62*c);
	float t = age/duration;
	float theta = a*6.283185;
	float reach = (0.40+1.61*t*(2.0-t))*(0.37+0.87*b);
	float h = 0.088+(0.52+1.35*a)*4.0*t*(1.0-t);
	if (lift) {
		h = 0.12+3.8*t*(0.32+c);
		theta += 1.52*t;
		reach *= 0.64;
	}
	if (kind>2.5) {
		reach *= 1.57;
		h *= 1.51;
	}
	vec3 offset = vec3(cos(theta)*reach,h,sin(theta)*reach);
	if (count) {
		float x = a*18.0-9.0;
		float z = b*18.0-9.0;
		t = (age-0.87*(x+z+18.0)/36.0)/0.49;
		offset = vec3(x,0.05+t*(0.80+1.6*c),z);
	}
	float fade = clamp(1.0-t,0.0,1.0);
	intensity = step(0.0,t)*fade*(0.56+0.44*abs(sin(c*28.0+t*4.0)));
	shape = hash21(id+84.1);
	hot = step(0.91,shape);
	float extent = (0.087+0.163*a)*(0.45+0.55*fade);
	if (kind<0.5) { extent *= 0.77; }
	if (intensity<0.001) {
		offset = vec3(0.0);
		extent = 0.0;
	}
	vec2 quad = VERTEX.xy*extent*pitch;
	vec4 view_position = VIEW_MATRIX*vec4(MODEL_MATRIX[3].xyz + offset*pitch,1.0);
	view_position.xy += quad;
	POSITION = PROJECTION_MATRIX*view_position;
	vec3 color = daylight ? vec3(0.78,0.39,0.052) : vec3(1.0,0.75,0.25);
	if (kind>1.5 && kind<2.5) { color = vec3(1.0,0.23,0.082); }
	glow = mix(color,vec3(1.0,0.94,0.72),0.44*c);
}

void fragment() {
	vec2 p = UV*2.0-1.0;
	float d = length(p);
	float spark = 1.0-smoothstep(0.06,0.37,d);
	float flare = exp(-min(abs(p.x),abs(p.y))*18.0)*(1.0-smoothstep(0.0,0.96,d));
	float glow_alpha = exp(-d*d*4.7)*0.26;
	ALBEDO = glow+vec3(0.37,0.28,0.12)*spark;
	ALPHA = intensity*min(1.0,spark+hot*flare+glow_alpha);
}
