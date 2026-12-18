shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "Dust.gdshaderinc"
#include "Threads.gdshaderinc"
uniform vec4 needle;
uniform float tension;
uniform float arrive;
const int WARP = 160;
const int HEIGHT = 84;
const float PITCH = 5.86;

vec3 cloth(float u, float v) {
	float cycle = TAU*seconds/10.5;
	float k = u-0.5;
	float fold = sin(15.6*u+1.52*v+cycle);
	float h = sin(12.0*u+2.6*v+cycle)-0.74*sin(19.0*u-2.0*v+cycle);
	float roll = sin(5.52*v+u*3.7-cycle);
	float flutter = smoothstep(0.0,1.25,v);
	float x = 641.0+(798.0+v*144.0)*k-153.0*v+27.0*roll*v+23.0*h*flutter;
	float y = 254.0-k*149.0+v*376.0+9.0*fold+flutter*(26.0*h+14.0*roll);
	float gloss = pow(0.5+0.5*cos(15.0*u+1.7*v+cycle),3.0);
	float shine = 0.58+0.76*gloss+0.22*roll+0.17*sin(25.0*u+1.85*v+cycle);
	return vec3(x,y,shine);
}

// A 36 x 48 repeat with separate selvedges, nested diamonds and eight
// pointed flowers. The run selects the inner rosettes and border stitches.
int motif(int i, int j, int change) {
	int edge = min(i,WARP-1-i);
	int v = (j%48+48)%48;
	if (edge<=7) {
		if (edge==1 || edge==6) { return 3; }
		if (edge==2 || edge==5) { return 1; }
		if (edge==3 || edge==4) { return v%6<3 ? 5 : 6; }
		return 4;
	}
	float x = abs(float((i-8)%36)-17.5);
	float y = abs(float(v)-23.5);
	if (y>=18.0) {
		float z = abs(float((i-8)%12)-5.5);
		float d = z+abs(y-21.5);
		if (y>23.0 || y<19.0) { return 3; }
		if (d<1.8) { return 6; }
		if (d==3.0 || d==4.0) { return 2; }
		return i%2==1 ? 7 : 1;
	}
	float d = x+y;
	if (d==17.0) { return 4; }
	if (d==16.0) { return 3; }
	if (d>17.0) {
		float m = 36.0-d;
		if (m<=2.0) { return 4; }
		if (m==5.0 || m==6.0) { return 2; }
		if (m==8.0 || m==9.0) { return 6; }
		if (m==11.0) { return 3; }
		return m>12.0 && (i+v+change)%4==1 ? 2 : 1;
	}
	if (d>=14.0) { return 1; }
	if (d==13.0) { return 3; }
	if (d<=2.0) { return 4; }
	if (d==3.0 || d==4.0) { return 6; }
	if (d==5.0) { return 3; }
	float stem = min(x,y);
	float reach = max(x,y);
	if (stem<1.25 && d<12.0) { return 3; }
	if (stem<3.0 && reach>=8.0 && reach<10.0) { return 6; }
	if (change%3==1 && stem>2.0 && d<10.0) { return d<8.0 ? 4 : 2; }
	if (change%3==2 && abs(x-y)<2.6) { return (i+v)%2==0 ? 3 : 6; }
	if (abs(x-y)<1.5 && d<=11.0) { return 4; }
	if (abs(x-y)<3.0 && d<10.0) { return 3; }
	if ((d==11.0 || d==12.0) && stem>2.0) { return 2; }
	if (d<9.0) { return 5; }
	return stem<3.0 ? 7 : 1;
}

Grain fabric(int index, float feed, float step_no, vec4 s, vec4 h) {
	// Coprime stride distributes even the 12000-instance tier across the cloth.
	int cell = (index*4159)%(WARP*HEIGHT);
	int i = cell%WARP;
	int j = cell/WARP-4;
	float u = float(i)/float(WARP-1);
	float v = (float(j)+4.0*feed)*PITCH/376.0;
	if (j<0 && (needle.z-u)*needle.w<0.0) { return hidden(); }
	vec3 p = cloth(u,v);
	int track = clamp((j+4)/5,0,15);
	vec4 row = history[track];
	int change = row.x<0.0 ? signature%13 : int(row.w);
	int color = motif(i,j-4*int(step_no),change);
	const vec3 PALETTE[8] = {LAPIS,LAPIS,JADE,GOLD,IVORY,ROSE,SCARLET,AZURE};
	const float GAIN[8] = {0.0,0.26,0.79,1.13,1.28,0.63,1.02,0.46};
	vec3 tint = PALETTE[color];
	bool selvedge = min(i,WARP-1-i)<2;
	float strength = selvedge ? 1.34 : GAIN[color];
	if (row.x>=0.0 && !selvedge) {
		float position = (track%2==0) ? u : 1.0-u;
		float coverage = smoothstep(-0.013,0.012,row.y-position);
		bool broach = (j+4)%5==1 || (i+int(row.w))%23==4;
		float saturation = broach ? 0.81 : 0.19;
		tint = mix(tint,thread_color(row),row.z<0.0 ? 1.0 : saturation);
		if (row.w>=32.0 && (i+j)%5==0) { tint = IVORY; }
		strength *= coverage*(row.z<0.0 ? 1.6 : 1.0+row.z*0.45);
		if (coverage<0.5) {
			// The undisturbed warp is still visible through a missing pick.
			tint = AZURE;
			strength = i%2==0 ? 0.14 : 0.05;
		}
	} else if (color==6 && !selvedge) {
		tint = mix(tint,dye(float(signature%7)),0.24);
	}
	float level = p.z*(1.0-0.82*smoothstep(574.0,752.0,p.y));
	float a = (float(index/(WARP*HEIGHT)%2)-0.5)*2.4+0.55*scatter(h).x;
	bool vertical = (i+j)%2==0 && color<3;
	vec2 offset = (vertical ? vec2(-0.39*a,a) : vec2(a,-0.17*a))+0.39*scatter(s);
	offset.y += sin(16.0*u+TAU*seconds/10.5+1.5*v);
	return grain(p.xy+offset,tint,(0.57+0.62*s.z)*level*strength,1.42+0.31*v+0.57*h.w);
}

Grain warp(int index, float feed, float part, vec4 s, vec4 h) {
	int i = index%WARP;
	float u = float(i)/159.0;
	float a = fract(floor(float(index)/float(WARP))*0.61803399+0.0017*s.x);
	vec3 p = cloth(u,0.0);
	float cycle = TAU*seconds/10.5;
	float wake = bell((needle.z-u)*8.0);
	float side = (i%2==1 ? 1.0 : -1.0)*needle.w;
	float opening = side*cos(PI*smoothstep(0.59,1.0,part))*(1.0+0.26*tension);
	float blade = (12.0+91.0*min(1.0,1.4*(0.56-abs(0.5-u))))*(1.0-0.32*wake)*opening;
	float shine = pow(0.5+0.5*sin(4.0*cycle-15.0*u),3.0);
	float bottom = (needle.z-u)*needle.w>0.0 ? (feed-1.0)*4.0*PITCH : 0.0;
	float start = p.x+157.0+39.0*sin(u*8.5+cycle)-83.0*(u-0.5);
	float x = mix(p.x,start,a)+sin(PI*a)*(blade+36.0*sin(2.0*a+cycle));
	float y = mix(p.y,-62.0,a)+bottom+sin(PI*a)*opening*7.0;
	float light = (0.16+0.41*s.y+0.32*shine+0.51*sin(PI*a)*wake)*smoothstep(0.0,148.0,y)*(0.88+0.37*opening);
	vec3 col = min(i,159-i)<2 ? GOLD : (i%10==5 || i%10==4 ? IVORY : (i%2==0 ? JADE : AZURE));
	return grain(vec2(x,y)+scatter(h)*0.76,col,light,0.74+s.z);
}

Grain spindle(int i, int j, vec4 s, vec4 h) {
	int lane = (shuttle_count>0 && j>=34) ? (i%max(shuttle_count,1)) : -1;
	float u = needle.z;
	float level = 0.0;
	float pull = 0.0;
	vec3 tint = row_count>0 ? mix(GOLD,dye(history[0].x),0.24) : GOLD;
	vec2 head = needle.xy;
	float dir = needle.w;
	if (lane>=0) {
		vec4 shuttle = shuttles[lane];
		float v = shuttle.z;
		dir = int(shuttle.y)%2==0 ? 1.0 : -1.0;
		u = dir>0.0 ? v : 1.0-v;
		tint = shuttle.w<0.0 ? SCARLET : mix(dye(shuttle.x),IVORY,shuttle.w);
		level = (shuttle.y*5.0-1.5)*PITCH/376.0;
		pull = max(0.0,-shuttle.w)*sin(PI*v);
		head = cloth(u,level).xy - vec2(0.0,7.0+121.0*pull);
	}
	float speed = sin(PI*u);
	if (j%34<18) {
		float x = dir>0.0 ? u*s.x : 1.0-(1.0-u)*s.x;
		vec2 p = cloth(x,level).xy;
		float wind = sin(PI*s.x);
		p.y -= (1.0-s.x)*(lane<0 ? 21.0 : 3.0);
		p.y += s.x*(head.y-cloth(u,level).y)+wind*(7.0*sin(12.0*s.x+seconds*5.0)-132.0*pull);
		p += scatter(h)*vec2(1.1,1.3+5.1*pull);
		return grain(p,tint,(0.18+0.51*s.w)*speed*arrive*(1.0+pull*2.2),0.86+1.37*s.z+pull*0.39);
	}
	float a = -0.18+cos(u*15.6+TAU*seconds/10.5)*0.13-0.08*speed*dir;
	float len = lane<0 ? 77.0 : 43.0;
	float v = 2.0*s.y-1.0;
	float width = (1.0-v*v)*(lane<0 ? 10.8 : 6.4);
	vec2 p = head+spin(vec2(len*v,width*cos(s.x*TAU)),a)+scatter(h);
	if (i<1000 && j==32) { return spark(head+len*0.78*dir*polar(a),IVORY,arrive*(0.39+speed),4.7); }
	return grain(p,abs(v)<0.54 ? tint : IVORY,(0.23+0.72*s.z)*(0.35*sin(s.x*TAU)+0.72)*arrive,0.84+0.95*s.w);
}

Grain sample_grain(int i, int j, vec4 s, vec4 h) {
	float step_no = floor(seconds/0.75);
	float part = fract(seconds/0.75);
	float feed = smoothstep(0.70,1.0,part);
	if (j<674) { return fabric((i/1000)*674+j,feed,step_no,s,h); }
	if (j<922) { return warp((i/1000)*248+j-674,feed,part,s,h); }
	return spindle(i,j-922,s,h);
}
#include "Light.gdshaderinc"
