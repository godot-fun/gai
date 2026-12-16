shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
#include "Space.gdshaderinc"
#include "Type.gdshaderinc"

varying vec3 light;
varying vec4 box;
varying float spark;
varying float edge;

// Large pieces float in the foreground, each backed by a curtain of smaller
// impressions. All copies read from the same glyph plate as the traveller.
void vertex() {
	int id = INSTANCE_ID*packet.x + int(VERTEX.z);
	bool dust = id >= 6400;
	bool large = id < 320 || dust;
	int column = large ? (dust ? (id-6400)%40 : id/8) : (id-320)/32;
	int slice = id%8;
	vec4 seed = rand4(column+113);
	vec4 a = rand4(id+2833);
	vec4 b = rand4(id+78613);
	float t = clock.y;
	float m = float(column);
	float z = large ? 1.0+m*0.89 : 2.4+seed.x*36.0;
	int i = large ? column%count : (id+column)%count;
	box = letters[i];
	float width = box.z / max(box.w,1.0);
	float spin = 0.18*t+0.092*z+TAU*seed.z;
	vec3 at;
	float size;
	float strength;
	float hot;
	if (large) {
		float angle = 2.4011*m+0.24*t+0.22*seed.x+signature.y;
		float r = 3.9+2.84*seed.z+0.56*cos(spin);
		vec2 center = radial(angle)*vec2(1.25,0.87)*r;
		at = along(z,center);
		size = (1.94+seed.x*1.67)*min(1.0,1.5/width);
		strength = slice==0 ? 0.69 : 0.094;
		strength *= 0.56+0.74*seed.w;
		hot = seed.w;
	} else {
		float radius = 6.4 + 13.0*seed.w;
		float angle = m*2.399+0.044*t;
		vec2 center = radial(angle)*radius*vec2(1.39,0.71);
		float j = float((id-320)%32)-15.5;
		size = 0.31+0.53*seed.y;
		center += twist(vec2(0.05*sin(j+spin), (j+1.85*sin(0.72*t+spin))*size),0.24*sin(spin));
		at = along(z,center);
		hot = seed.y*0.61;
		strength = (0.16+0.51*pow(a.x,4.0))*gauss(j/11.0);
		strength *= (0.42+0.46*sin(0.42*j+spin*9.0+t*2.6));
	}
	vec3 local = vec3((UV-0.5)*vec2(width,-1.0),0.0);
	if (large) { local.z -= float(slice)*0.012; }
	if (dust) {
		vec3 sample_glyph = glyph(box,a.xy);
		local = vec3(sample_glyph.xy,b.w*0.064-0.051);
		float w = pow(b.y,6.0);
		local += (b.xyz-0.5)*(0.018+0.67*w);
		local.z += w*(0.41+0.48*b.x);
		strength = sample_glyph.z*(0.32+0.72*a.x)*(0.58+0.41*sin(t*3.1+a.z*8.8));
	}
	local.xy = twist(local.xy,0.17*cos(spin)-0.17);
	local.xz = twist(local.xz,0.47*sin(spin+0.35*t));
	local.yz = twist(local.yz,0.41*cos(spin));
	at += local*size;
	float depth = -(VIEW_MATRIX*vec4(at,1.0)).z;
	float pulse = gauss((z-clock.z-7.7)*0.29);
	strength *= window(depth,0.9,3.05,18.0,33.5);
	strength *= large ? (0.66+0.5*pulse)*(0.11+0.89*smoothstep(1.48,2.47,t)) : 0.64;
	strength *= 1.0-smoothstep(23.0,37.0,z);
	vec3 ink = mix(mix(OCEAN,ICE,0.44+0.44*pulse),mix(AMBER,SUN,pulse),smoothstep(0.79,0.95,hot));
	light = mix(ink,WHITE,0.18*pulse+(dust?0.22:0.0))*max(0.0,strength);
	spark = float(dust);
	edge = large ? 0.38 : 0.0;
	if (dust) {
		at = billboard(at,(UV*2.0-1.0)*max(0.011+0.027*pow(a.w,5.0),depth*1.18/optics.x),INV_VIEW_MATRIX);
	}
	VERTEX = strength>0.0002 ? at : vec3(0.0);
	if (id >= packet.y) { VERTEX = vec3(0.0); }
}

void fragment() {
	float a;
	if (spark>0.5) {
		vec2 p = UV*2.0-1.0;
		a = exp(-dot(p,p)*4.6);
	} else {
		vec2 p = (box.xy+(UV-0.5)*box.zw)/vec2(textureSize(plate,0));
		a = texture(plate,p).a;
		float line = 0.54+0.46*cos(UV.y*174.0+clock.y*4.1);
		a *= 1.0-edge*line;
	}
	ALBEDO = light*a;
	ALPHA = 1.0;
}
