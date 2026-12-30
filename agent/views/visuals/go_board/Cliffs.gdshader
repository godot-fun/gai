shader_type spatial;
render_mode unshaded, cull_disabled;

#include "res://agent/views/visuals/go_board/Silk.gdshaderinc"

// Orthographic relief atlas: two banks by three ridges. Folded terraces
// hide each other through the depth buffer. Only the changing light, mist
// and ink wash need to be resolved again during playback.
uniform bool forest;
uniform float bank;
uniform float layer;
varying vec3 rock;
varying float summit;
varying float seedling;

float peak(float x, float center, float width) {
	float u = abs(x-center)/width;
	return exp(-pow(u,1.45));
}

float mountain(float x, float side, float row) {
	if (row<0.5) {
		return 0.54-0.19*peak(x,0.1,0.28)-0.22*peak(x,0.82,0.24)
			-0.065*peak(x,0.39,0.17)-side*(0.14*peak(x,0.77,0.20)+0.14*peak(x,0.24,0.12));
	}
	if (row<1.5) {
		return 0.663-0.255*peak(x,0.073,0.29)-0.135*peak(x,0.21,0.095)
			-0.17*peak(x,0.87,0.18)-side*(0.261*peak(x,0.294,0.11)+0.227*peak(x,0.53,0.179));
	}
	return 0.806-0.294*peak(x,0.0,0.23)-0.13*peak(x,0.24,0.119)-0.082*peak(x,0.97,0.16)
		-side*0.115*peak(x,0.39,0.119);
}

void vertex() {
	float x = UV.x*1.36;
	float z = UV.y;
	float seed = layer*15.9+bank*29.7;
	seedling = 0.0;
	if (forest) {
		vec2 id = vec2(float(INSTANCE_ID),seed);
		seedling = hash21(id+19.39);
		x = 0.022+1.285*hash21(id+0.42);
		z = 0.326+0.43*hash21(id+5.8);
	}
	vec2 p = vec2(x*3.8,z*4.8)+seed+vec2(4.65,0.0);
	float fold = 0.42+0.20*(silk(p*0.45)-0.5);
	float h = mountain(x+0.15*(z-fold),bank,layer);
	float fine = 0.0;
	float amp = 0.143;
	for (int i=0;i<7;i++) {
		float cut = abs(silk(p)-0.5);
		fine += amp*(cut-0.185);
		p = mat2(vec2(1.88,0.94),vec2(-0.94,1.88))*p;
		amp *= 0.52;
	}
	float depth = abs(z-fold);
	float y = h+fine+1.87*pow(depth,1.62);
	// A retaining terrace for the pagoda. The natural crags remain underneath.
	if (layer>0.5 && layer<1.5 && bank>0.5) {
		float bank_x = abs(x-0.515);
		float terrace = (1.0-smoothstep(0.085,0.176,bank_x))*(1.0-smoothstep(0.08,0.23,depth));
		y = mix(y,0.336+depth*0.17+fine*0.068,terrace);
	}
	summit = y-h;
	rock = vec3(x,y,z);
	VERTEX = vec3((x/1.36+bank-1.0)*1.5,1.5-layer-y,z);
	if (forest) {
		float height = (0.021+0.069*pow(seedling,4.0))*(0.58+0.39*layer);
		if (layer==1.0 && bank==1.0 && abs(x-0.515)<0.064) {
			height = 0.0;
		}
		if (y>0.756 || y<0.133 || x<0.052 || x>1.29) {
			height = 0.0;
		}
		VERTEX.xy += vec2((UV.x-0.5)*2.85,0.875-UV.y)*height;
		VERTEX.z += 0.009;
	}
}

void fragment() {
	if (rock.y>0.94 || rock.y<0.005) { discard; }
	vec3 p = rock*vec3(0.52,1.0,0.57);
	vec3 n = normalize(cross(dFdx(p),dFdy(p)));
	if (n.z < 0.0) { n = -n; }
	// Light from the moon. Lateral striations cut down through the cliff faces.
	vec3 key = normalize(vec3(sign(0.53-rock.x+bank)*0.85,-0.46,0.16));
	float sunlight = max(0.0,dot(n,key));
	vec2 q = vec2(rock.x*48.0,rock.y*14.0)+rock.z*11.0+layer*24.3;
	float vein = silk(q*0.32+silk(q*0.66));
	float cut = silk(q+vein*4.0);
	float grit = silk(q*2.5+cut*2.4);
	float hatch = silk(q*vec2(4.3,1.92)+cut*1.9);
	float ink = 0.42*vein+0.34*cut+0.14*grit+0.10*hatch;
	float exposure = 0.14+0.33*sunlight+0.37*ink+0.09*max(0.0,-n.y);
	float trace = clamp(1.0-summit*16.0,0.0,0.86)*smoothstep(0.32,0.75,ink)*sunlight;
	ALBEDO = vec3(clamp(exposure,0.0,1.0),clamp(rock.z,0.0,1.0),clamp(trace+0.40*ink,0.0,1.0));
	if (forest) {
		vec2 needle = UV-vec2(0.5,0.0);
		float lean = (seedling-0.72)*0.46;
		needle.x -= (0.94-needle.y)*lean + 0.034*sin(needle.y*8.0+seedling*18.0);
		float trunk = abs(needle.x)-(0.008+0.020*needle.y);
		float canopy = 1.0;
		for (int i=0;i<6;i++) {
			float b = float(i);
			float width = 0.133+0.047*b;
			float dir = mod(b,2.0)*2.0-1.0;
			vec2 limb = needle-vec2(dir*width*0.47,0.14+b*0.10);
			limb.y += dir*limb.x*0.12;
			canopy = min(canopy,length(limb/vec2(width,0.103))-1.0);
		}
		float fleck = silk(needle*vec2(29.0,54.0)+seedling*44.0);
		if (canopy+fleck*0.8>0.18 && trunk>0.0) { discard; }
		ALBEDO = vec3(0.075+fleck*0.28,rock.z,0.025);
	}
}
