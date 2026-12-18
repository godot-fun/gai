shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "Dust.gdshaderinc"
uniform bool following;
const float LEVEL = 519.0;
const float IMPACT = 1.30;
const float MEETING = 3.56;

// Two capillary wave trains leave the first impact at different speeds.
// A later, broken ring starts where fragments rain back down.
Grain pool(int j, vec4 s, vec4 h) {
	float t = seconds-IMPACT;
	float z = seconds-MEETING;
	float a = TAU*s.x;
	vec2 axis = polar(a);
	if (j<52) {
		bool last = j>=34;
		float r = last ? 350.0+244.0*(z-2.1) : (j<17 ? t*279.0+28.0 : t*198.0+19.0);
		float lift = j<17 ? 21.0 : 12.0;
		float fade = (last ? smoothstep(1.84,2.2,z) : smoothstep(0.0,0.21,t))*(1.0-smoothstep(444.0,720.0,r));
		r += 2.8*scatter(h).x;
		float y = LEVEL+r*axis.y*0.185-lift+2.0*cos(3.0*a+seconds)+2.0*sin(11.0*a);
		return grain(vec2(600.0+r*axis.x,y+scatter(h).y),last ? GOLD : ICE,(0.15+0.38*s.z)*fade,0.71+0.95*s.y);
	}
	float r = 745.0*s.y;
	float rain = sin(axis.x*15.0+sin(axis.y*13.0)*0.9+seconds*TAU/7.2);
	vec3 d = vec3(r-279.0*t+rain*1.1,r-174.0*t+rain*1.4,r-344.0-204.0*(z-2.0)+sin(a*17.0)*19.0);
	vec3 b = vec3(bell(d.x/44.0)*smoothstep(0.0,0.24,t), bell(d.y/27.0)*smoothstep(0.3,0.89,t),
		bell(d.z/90.0)*smoothstep(1.61,2.25,z)*(1.0-smoothstep(2.56,3.55,z)));
	float lift = dot(b*vec3(21.0,13.0,14.0),cos(d/vec3(21.0,13.0,21.0)));
	float crater = bell((t-0.48)*3.6)*bell(r/68.0)*34.0;
	vec2 p = vec2(600.0+r*axis.x,LEVEL+r*axis.y*0.185-lift+crater+rain*1.5+1.8*scatter(h).x);
	float lum = 0.088+dot(b,vec3(0.66,0.47,0.56))+0.051*pow(abs(axis.y),11.0);
	float opacity = smoothstep(15.0,93.0,r)*(1.0-smoothstep(394.0,742.0,r))*(0.39+0.61*s.w)*(1.0+0.7*axis.y);
	vec3 color = b.z>0.14 ? GOLD : (j%5==0 ? ICE : (axis.y>0.0 ? AZURE : LAPIS));
	return grain(p,color,lum*opacity,0.73+s.z*1.27);
}

Grain falling(bool first, int j, vec4 s, vec4 h) {
	float r = first ? 40.0 : 30.0;
	float y_hit = first ? LEVEL-37.0 : LEVEL-290.0;
	float u = first ? seconds/IMPACT : 1.0+(seconds-MEETING)/0.94;
	if (u<=0.0 || u>1.128 || (first && following && u<1.0)) { return hidden(); }
	float fade = smoothstep(0.0,0.25,u)*(1.0-smoothstep(1.0,1.128,u));
	float x = 600.0+(first ? -31.0 : 29.0)*(1.0-u);
	float y = min(y_hit+16.0,mix(-r*1.3,y_hit,sq(u)));
	vec3 col = first ? JADE : GOLD;
	if (j<101) {
		float squash = smoothstep(0.98,1.104,u);
		float aspect = 1.055+0.061*sin(9.0*u)-0.46*squash;
		vec2 radius = r*vec2(mix(1.0,1.46,squash),aspect);
		return pearl(vec2(x,y),radius,col,s,fade*(first ? 0.60 : 0.47));
	}
	if (j<116) {
		float n = floor(float(j-101)/5.0);
		vec2 offset = vec2(11.0*sin(5.0*n+u),-r*(2.65+2.3*n+0.62*u));
		return pearl(vec2(x,y)+offset,vec2(r*(0.19/(1.0+n))),col,s,0.69*fade/(1.0+n));
	}
	if (j<134) {
		return grain(vec2(x+14.0*scatter(h).x,y-r-202.0*sq(s.y)),col,(1.0-s.y)*fade*0.56*s.z,0.57+1.16*s.x);
	}
	return hidden();
}

Grain crown(float t, int j, vec4 s, vec4 h) {
	if (t<=0.0 || t>2.17) { return hidden(); }
	if (j<489) {
		float a = TAU*s.x;
		float u = j<97 ? 1.0-0.012*s.y : sqrt(s.y);
		float petal = cos(13.0*a+0.64*sin(3.0*a));
		float peak = sq(sq(0.5+0.5*petal));
		float v = sat(t/1.39);
		float rise = 4.0*v*(1.0-v);
		float rim = (0.73+0.35*peak+0.12*cos(a*4.0+0.32))*(1.0+0.11*cos(a));
		float lift = 174.0*rise*u*mix(1.0,rim,sq(u));
		float r = (29.0+234.0*pow(t,0.65))*(0.40+0.57*pow(u,0.75));
		r += (5.0+2.0*petal)*sin(a*9.0-2.2*t)*u+12.0*peak*u;
		vec2 p = vec2(600.0+r*cos(a),LEVEL-lift+0.202*r*sin(a));
		float gleam = sq(sq(0.5+0.5*sin(29.0*a+0.5*cos(11.0*a)+4.0*u-3.0*t)));
		float fade = smoothstep(0.0,0.13,t)*(1.0-smoothstep(1.03,1.50,t))*smoothstep(0.0,0.25,rise);
		float lum = (u>0.986 ? 0.59 : 0.17+0.40*gleam)*(0.38+0.51*s.z)*(sin(a)>0.0 ? 1.0 : 0.66);
		return grain(p+1.32*scatter(h),u>0.986 ? ICE : (gleam>0.54 ? JADE : AZURE),lum*fade,0.69+1.20*s.w);
	}
	int group = (j-489)%52;
	vec4 random = dice(group+386);
	float a = float(group%13)*TAU/13.0+(random.y-0.5)*0.19;
	float age = t-0.14-0.27*random.x;
	float r = 107.0+age*(114.0+116.0*random.y);
	float lift = 48.0+age*(310.0+220.0*random.z-age*361.0);
	float radius = (group<13 ? 5.1 : 1.13)+3.51*sq(random.w);
	float power = smoothstep(0.0,0.12,age)*smoothstep(-10.0,28.0,lift);
	vec2 p = vec2(600.0+cos(a)*r,LEVEL+0.19*r*sin(a)-lift);
	return pearl(p,vec2(radius),group%9==0 ? GOLD : AZURE,s,power*(0.63+0.34*sin(a))*(group<13 ? 1.0 : 0.42));
}

float fountain_height(float d) {
	return d<0.0 ? 249.0*smoothstep(2.22,MEETING,seconds) : max(0.0,249.0+90.0*d-78.0*d*d);
}

Grain jet(float d, int j, vec4 s, vec4 h) {
	float height = fountain_height(d);
	float cut = smoothstep(0.79,1.96,d);
	float length_y = height*(1.0-cut);
	float fade = smoothstep(0.0,49.0,height)*(1.0-smoothstep(1.40,1.91,d));
	if (fade<0.001) { return hidden(); }
	if (j<27) {
		float power = fade*(1.0-smoothstep(-0.04,0.17,d)+0.53*cut);
		return pearl(vec2(600.0,LEVEL-length_y),vec2(19.0+6.0*cut),AZURE,s,power*0.72);
	}
	float u = s.x;
	float phi = s.y*TAU;
	float width = (15.0+93.0*exp(-u*7.9)+16.0*exp((u-1.0)*8.0)*smoothstep(-0.2,0.17,d));
	width *= 1.0-0.42*u+0.18*sin(u*9.0-6.0*d);
	float r = width*(0.82+s.z*0.18)+scatter(h).y;
	vec2 p = vec2(600.0+r*cos(phi)-6.0*sin(u*PI)*cos(d*4.0),LEVEL-length_y*u+0.19*r*sin(phi));
	float thread = pow(0.5+0.5*cos(5.0*phi+u+d*3.5),3.0);
	float lum = (0.11+0.21*thread+0.17*pow(abs(cos(phi)),7.0))*smoothstep(3.0,119.0,length_y);
	return grain(p,cos(phi)>0.86 ? IVORY : (thread>0.64 ? ICE : JADE),lum*fade*mix(0.58,1.26,u),0.73+1.04*s.w);
}

// The lamella thins as radius grows. A field in material coordinates
// punches holes from the rim inward. Detached spheres keep radial velocity.
Grain film(float d, int j, vec4 s, vec4 h) {
	if (d<0.0 || d>2.37) { return hidden(); }
	float span = 24.0+367.0*(1.0-exp(-2.42*d));
	float life = smoothstep(0.0,0.12,d)*(1.0-smoothstep(1.74,2.39,d));
	float a = s.x*TAU+0.22*d;
	bool rim = j<82;
	float u = rim ? 1.0-s.y*0.009 : sqrt(s.y);
	float wave = sin(a*7.0+d*1.6)+0.61*sin(a*15.0-d*0.8);
	float tip = pow(0.5+0.5*cos(23.0*a+1.29*sin(7.0*a)+0.9*d),5.0);
	float r = span*(1.0+0.027*wave+0.045*tip)*u;
	vec2 p = vec2(600.0,LEVEL-fountain_height(d))+r*vec2(cos(a),0.245*sin(a)-0.111*cos(a));
	p.y += smoothstep(0.0,0.48,d)*(27.0*sin(3.5*u)+u*u*(wave*19.0-46.0-25.0*tip));
	float noise = sin(45.0*u-4.0*d+wave*1.7)-cos(18.0*a-3.0*u)+0.42*sin(31.0*a+u*9.0);
	float tear = smoothstep(-0.42,0.42,noise-3.8+smoothstep(0.76,2.08,d)*6.64+1.17*u);
	float silk = pow(0.5+0.5*sin(6.5*wave+27.0*a-d*2.4+u*6.0),8.0);
	float line = pow(0.5+0.5*cos(43.0*u+2.4*wave-12.0*d),6.0);
	float glow = (0.13+0.21*line+0.38*silk+0.26*tip+0.64*float(rim))*(0.67+0.58*h.w);
	vec3 col = u>0.73+wave*0.039 ? (line>0.61 ? IVORY : GOLD) : (silk>0.6 ? ICE : (u<0.35 ? LAPIS : AZURE));
	if (rim) { col = sin(a)<0.0 ? GOLD : IVORY; }
	float light = life*(0.76+0.29*sin(a))*(0.41+0.59*u)*(1.0-tear)*(0.11+0.89*smoothstep(41.0,273.0,span));
	p += scatter(h)*(1.35+9.0*sq(max(0.0,d-1.06)));
	return grain(p,col,glow*light*smoothstep(8.0,92.0,span),0.73+1.23*s.w);
}

Grain satellites(int i, int j, float d, vec4 s) {
	int k = j<72 ? (j%34) : 34+(i%237);
	vec4 pick = dice(419+k);
	float a = pick.x*TAU;
	float age = d-0.119-0.75*pick.y;
	float start = 26.0+362.0*(1.0-exp(-2.43*(d-age)));
	float radius = start+age*(61.0+pick.w*(175.0-95.0*pick.y));
	float lift = 239.0+45.0*pick.y+31.0*sin(6.0*a)+age*(-75.0+316.0*(0.7+0.32*cos(9.0*a))*pick.z)-sq(age)*(137.0+39.0*pick.y);
	vec2 p = vec2(600.0+cos(a)*radius,LEVEL-lift+0.182*radius*sin(a)-0.095*cos(a)*start);
	float r = 0.84+pow(pick.w,8.0)*4.1+(k<34 ? 4.5 : 0.0);
	float lum = smoothstep(0.0,0.12,age)*smoothstep(-20.0,52.0,lift)*(0.44+0.57*pick.w)*(1.0-smoothstep(2.48,3.36,d));
	vec3 col = k%5==0 ? ICE : (k%3==0 ? AZURE : GOLD);
	if (j>=72) { return grain(p+scatter(s)*0.86,col,0.31*lum,0.60+1.32*s.z); }
	if (i<1000 && k%5==0) { return spark(p-vec2(0.35,0.41)*r,IVORY,lum,2.5); }
	return pearl(p,vec2(r),col,s,lum*1.72);
}

Grain sample_grain(int i, int j, vec4 s, vec4 h) {
	if (j<220) { return pool(j,s,h); }
	float d = seconds-MEETING;
	if (seconds<2.22 && j<362) { return falling(true,j-220,s,h); }
	if (j<382) { return jet(d,j-220,s,h); }
	if (seconds<2.62) {
		Grain spray = crown(seconds-IMPACT,j-382,s,h);
		spray.power *= 1.0-smoothstep(2.51,2.62,seconds);
		return spray;
	}
	if (d<0.14 && j>=838) { return falling(false,j-838,s,h); }
	if (j<838) {
		if (i==524) { return spark(vec2(600.0,LEVEL-249.0),IVORY,1.58*bell((d-0.125)*6.1),9.0); }
		return film(d,j-382,s,h);
	}
	return satellites(i,j-838,d,s);
}

#include "Light.gdshaderinc"
