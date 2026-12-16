shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, fog_disabled, shadows_disabled;
#include "Space.gdshaderinc"

varying vec3 world;
varying vec3 side;
varying vec3 local;
varying vec4 seed;
varying vec4 state;
varying float height;
varying float sign_y;

// A field of faceted prisms. Height, pitch and the revolving light travelling
// through each one are phase-locked to the four components of its embedding.
void vertex() {
	int id = INSTANCE_ID;
	int row = id/52;
	int k = (id%52)/2;
	int bank = k%2;
	float xside = bank==0 ? -1.0 : 1.0;
	float yside = id%2==0 ? -1.0 : 1.0;
	sign_y = yside;
	int i = (row+k)%count;
	vec4 a = rand4(177+id);
	vec4 f = rand4(13931+id);
	vec4 e = encoding[i];
	seed = a;
	state = e;
	float t = clock.y;
	float z = 21.0 + float(row)*1.04 + 0.28*(a.x-0.5);
	float j = floor(float(k)*0.5);
	float entry = window(z,20.0,34.0,61.5,78.0);
	float x = xside*(j*1.17 + 0.76 + (a.z-0.5)*0.35);
	float distance = abs(x);
	float ridge = 0.86*cos(0.42*z+0.68*t+e.x) + 0.42*cos(0.14*z-0.42*t+1.9*e.z);
	float shelter = 1.0-smoothstep(1.0,6.3,distance);
	float top = (7.45 + 0.21*j) * (1.0-entry);
	top += 1.39 + a.w*3.0 + e.w*1.35 + ridge*1.31;
	top += (4.8+1.17*e.z)*shelter - smoothstep(2.2,9.0,distance)*2.45;
	top += 1.1*(yside+1.0) + 1.67*sin(0.26*z+j*0.72+e.y*3.6);
	top += 13.0*(1.0-entry);
	top = max(top, (4.9 - distance*0.76)+0.49*yside);
	float d = 0.98*(0.5+0.52*pow(f.x,0.55));
	vec3 p = VERTEX;
	height = 19.0 + f.y*7.0;
	float v = 0.5 + p.y*yside;
	float y = yside*(top+v*height);
	local = vec3(p.x,v*height,p.z);
	vec2 base = vec2(x,y);
	float angle = 0.39*sin(0.115*z+0.21*t) + 0.22*sin(z*0.056+signature.x*1.66);
	base.x += yside*local.y*0.071*sin(0.45*t+z*0.18);
	vec2 xz = twist(p.xz,0.12*a.y+e.x*0.07);
	base.x += xz.x*d;
	world = along(z,twist(base,angle))+vec3(0.0,0.0,xz.y*d);
	side = NORMAL;
	side.xz = twist(side.xz,0.12*a.y+e.x*0.07);
	side.xy = twist(side.xy,angle);
	VERTEX = world;
}

void fragment() {
	vec3 N = normalize(side);
	vec3 V = normalize(CAMERA_POSITION_WORLD-world);
	vec3 R = reflect(-V,N);
	float top = float(abs(N.y)>0.77);
	float t = clock.y;
	float roughness = 0.68+0.27*sin(world.z*0.39)+0.19*state.y;
	float d = length(CAMERA_POSITION_WORLD-world);
	float fresnel = pow(1.0-clamp01(abs(dot(N,V))),2.83);
	float warm = smoothstep(0.78,1.0,seed.z+0.085*state.x);
	float phase = 0.37*world.z+1.36*t+state.z+2.58*seed.x;
	float glow = 0.5+0.5*cos(phase);
	float band = gauss((local.y-0.094)*18.0);
	float glitter = gauss((local.y-0.43)*54.0);
	float ray = pow(0.5+0.5*sin(5.0*R.x+4.2*R.y+seed.y*4.0),8.0);
	float longitudinal = clamp01(0.5+0.5*cos(R.z*6.0+N.y*2.21));
	float bar = 0.5+0.5*sin(local.y*54.0+seed.z*PI);
	float trim = 1.0-smoothstep(0.008,0.035,abs(max(abs(local.x),abs(local.z))-0.382));
	float lane = gauss((local.x+local.z-0.37)*58.0);
	float lights = pow(max(0.0,cos((local.x+local.z)*38.0)),27.0);
	float helix = 0.5+0.5*cos((local.y+t*(1.7+seed.z)+phase)*2.68);
	float spark = lights*pow(helix,14.0);
	float shine = (0.054+ray*0.41+fresnel*0.6+0.23*longitudinal)*roughness;
	float tip = (0.21+0.79*pow(glow,4.0))*exp(-0.53*local.y);
	vec3 crystal = mix(mix(OCEAN,ICE,0.21+0.58*glow),mix(FIRE,SUN,0.74),warm);
	vec3 sky = vec3(0.006,0.031,0.061);
	vec3 ink = sky + crystal*(0.03+0.43*shine+0.31*tip) + vec3(0.04,0.083,0.128)*fresnel;
	ink += crystal*mix(0.06,1.0,tip)*(2.4*band+glitter+0.39*trim+1.86*top*lane);
	ink += crystal*(0.19*lane+spark*0.72+bar*0.043);
	ink += mix(crystal,WHITE,0.3)*top*(0.19+0.74*glow)*smoothstep(0.47,1.0,seed.w);
	ink *= 0.62+0.33*seed.y;
	vec3 air = mix(vec3(0.056,0.19,0.33),vec3(0.103,0.044,0.205),smoothstep(52.0,83.0,clock.z));
	ALBEDO = mix(ink,air,0.76*smoothstep(7.0,31.0,d));
}
