shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
#include "Space.gdshaderinc"
#include "Cortex.gdshaderinc"
#include "Type.gdshaderinc"

// A query leaves the line of the moving glyph. Each key sends back a pulse
// whose energy and width are proportional to this head's causal weight.
uniform vec4 lead;
varying vec3 light;
varying float spread;

vec3 arc(vec3 from,vec3 to,float u,vec4 seed,vec4 lane) {
	float t = clock.y;
	float wave = sin(PI*u);
	float phase = TAU*seed.x+0.83*t+2.5*u;
	float bend = 0.61+0.24*cos(phase*1.43)+0.19*sin(phase*2.2);
	float offset = length(to-from)*(0.071+0.067*seed.z);
	vec3 d = vec3(radial(phase)*bend,0.49*sin(phase*1.37));
	d.xy += radial(phase*1.83+3.88*lane.z)*(0.05+0.21*lane.x);
	d.xy += radial(9.1*phase+lane.w*1.31)*0.049;
	return mix(from,to,u)+wave*offset*d;
}

void vertex() {
	int id = INSTANCE_ID/13;
	int strand = INSTANCE_ID%13;
	int head = id/14;
	int site = id%count;
	float weight = attention[site][head];
	vec3 node = nucleus(id);
	float ahead = -node.z-clock.z;
	float reach = window(ahead,-1.8,4.6,13.7,23.7);
	float u = UV.x;
	vec4 seed = rand4(id+12463);
	vec4 lane = rand4(INSTANCE_ID+39711);
	vec3 stamp = glyph(word,seed.xy);
	vec3 start = lead.xyz + mat3(INV_VIEW_MATRIX)*lead.w*turn_type(stamp.xy,clock.y,1.0);
	vec3 p = arc(start,node,u,seed,lane);
	vec3 q = arc(start,node,u+0.002,seed,lane);
	float phase = (21.0-ahead)/17.3+lane.w*0.048;
	float seek = gauss((u-2.5*phase)*8.48);
	float answer = u-(1.0-(phase-0.40)*1.81);
	float pulse = gauss(answer*13.0);
	float spike = gauss(answer*61.0);
	float power = clamp01(sqrt(4.1*weight));
	float trace = (0.084+0.157*lane.x)*(0.17+0.89*power);
	float gain = trace + seek*0.44 + (pulse*0.82+spike*1.46)*(0.31+0.88*power);
	vec3 color = mix(ICE,nerve_color(id),smoothstep(0.0,1.0,u)*0.77);
	color = mix(color,head_tint(head),0.55-0.24*seek);
	color = mix(color,WHITE,pulse*0.56+spike*0.29);
	float depth = -(VIEW_MATRIX*vec4(p,1.0)).z;
	float px = max(0.0001,depth/optics.x);
	float r = (0.007+0.016*power+0.022*pulse)*(0.41+0.91*lane.y);
	float glow = float(strand >= 11);
	gain *= reach*smoothstep(0.3,3.1,depth)*smoothstep(0.0,0.19,u);
	gain *= min(1.0,r/px+0.12)*(1.0-0.64*glow)*(1.0+0.32*activity);
	light = color*gain;
	spread = 2.73-0.51*glow;
	float radius = max(1.38*px,r)*(1.0+glow*5.8);
	VERTEX = weight>0.0 && reach>0.0 ? ribbon(p,q,UV.y*2.0-1.0,radius,VIEW_MATRIX,INV_VIEW_MATRIX) : start;
}

void fragment() {
	ALBEDO = light*gauss((UV.y*2.0-1.0)*spread);
	ALPHA = 1.0;
}
