shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, fog_disabled, shadows_disabled;
#include "Space.gdshaderinc"

varying vec3 position;
varying vec3 dye;
varying vec4 facets;
varying vec4 glow;

// Six staggered irises, driven by the six successive hidden states.
// An iris is a shell of twisted vanes. It opens just ahead of the camera.
void vertex() {
	int id = INSTANCE_ID;
	int layer = id/48;
	float n = float(layer);
	float blade = float((id%48)/2);
	float secondary = float(id%2);
	vec4 e = residual[layer];
	vec4 a = rand4(id+439);
	float s = 155.0+9.16*n;
	float dir = layer%2==0 ? 1.0 : -1.0;
	float t = clock.y;
	float d = s-clock.z;
	float activate = 1.0-smoothstep(4.1,21.0,d);
	float fan = 0.5+0.5*sin(blade*0.785398+1.42*n+t*0.73);
	float u = UV.x;
	float v = UV.y;
	float inner = mix(1.34,4.73,activate)+0.38*fan+0.41*e.z;
	inner += secondary*(1.29+1.14*activate);
	float extent = (10.0+2.87*fan+1.37*e.y)*(1.0-secondary*0.39);
	float r = inner + v*extent;
	float tile = TAU/24.0;
	float span = 0.91-0.29*activate-0.09*secondary;
	float azimuth = tile*(blade+secondary*0.49 + (u-0.5)*span);
	azimuth += dir*(t*(0.26+0.08*e.x)+0.68*activate + 1.4*e.w);
	azimuth += dir*(0.85+0.16*e.x)*(1.0-0.42*secondary)*pow(1.0-v,2.3);
	azimuth += 0.32*e.x*secondary+v*0.39*sin(n*2.1+t*0.23);
	float arc = sin(PI*v);
	float fold = v*(2.38*fan-1.46+1.1*e.w) + 0.92*(u-0.5) + 0.63*arc;
	vec3 local = vec3(radial(azimuth)*r,fold-1.38*secondary);
	local.xz = twist(local.xz,0.31*sin(n*1.87+0.46*t)+0.13*e.y);
	local.yz = twist(local.yz,0.24*cos(n*2.79-0.31*t));
	position = rail(s)+local;
	float hot = smoothstep(0.4,4.9,n);
	float hue = 0.5+0.5*cos(azimuth*2.0+e.y*2.3+t);
	vec3 cool = mix(mix(INDIGO,ORCHID,0.55),ICE,hue);
	vec3 warm = mix(mix(FIRE,ORCHID,0.18),SUN,hue);
	dye = mix(cool,warm,hot);
	facets = vec4(fan,azimuth,v,secondary);
	glow = vec4(activate,a.y,a.x,n);
	VERTEX = position;
}

void fragment() {
	float u = UV.x;
	float v = UV.y;
	float s = facets.w;
	float fan = facets.x;
	float phi = facets.y;
	float edge = min(u,1.0-u);
	float ridge = min(v,1.0-v);
	float t = clock.y;
	float a = glow.x;
	float phase = v*7.8+1.04*t+glow.y;
	vec3 V = normalize(CAMERA_POSITION_WORLD-position);
	vec3 N = normalize(cross(dFdx(position),dFdy(position)));
	float reflectance = 1.0-abs(dot(N,V));
	float shine = pow(0.5+0.5*sin(N.x*3.8+3.0*N.y+N.z*3.0+phi*2.0-t),5.0);
	float core = exp(-3.65*v);
	float seam = 1.0-smoothstep(0.021,0.021+fwidth(u)*1.5,edge);
	float rim = 1.0-smoothstep(0.007,0.007+1.33*fwidth(v),ridge);
	float throat = 1.0-smoothstep(0.042,0.043+1.33*fwidth(v),v);
	float incision = gauss((edge-0.092)*64.0);
	float trace = smoothstep(0.34,0.82,glow.z)*gauss((u-0.26)*44.0);
	float run = pow(0.5+0.5*cos(phase*2.26-7.3*t),17.0);
	float band = 0.12+0.88*pow(0.5+0.5*sin(137.0*v+1.54*glow.y),5.0);
	float grid = pow(0.5+0.5*cos(u*123.0+1.7*v),4.0)*(1.0-smoothstep(0.08,0.42,fwidth(u)*19.6));
	vec3 metal = mix(vec3(0.019,0.026,0.058),vec3(0.082,0.085,0.13),shine);
	metal += dye*(0.027+0.14*shine+0.11*reflectance+0.048*grid);
	metal += (0.064+0.41*shine+0.086*reflectance)*mix(dye,WHITE,0.33)*smoothstep(0.92,1.0,band);
	float rays = (0.52+0.55*fan+0.21*a)*(0.55+0.58*glow.z);
	float fringe = (seam+0.31*incision+trace*0.94)*(0.16+core+0.63*run);
	float emissive = rays*(fringe+rim*1.79+core*0.24+0.86*throat+0.22*band*run);
	float dist = length(CAMERA_POSITION_WORLD-position);
	vec3 color = metal + mix(dye,WHITE,throat*0.38)*emissive*(1.0-0.26*s);
	float haze = smoothstep(7.0,46.0,dist);
	ALBEDO = mix(color,vec3(0.076,0.076,0.22)+dye*0.11,haze*0.83);
}
