uniform float energy;
uniform sampler2D source_points : filter_nearest, repeat_disable;
uniform sampler2D target_points : filter_nearest, repeat_disable;
uniform mat3 source_rotation;
uniform mat3 target_rotation;
uniform int source_motion;
uniform int target_motion;
uniform int flight_id;
uniform float flow_time;
uniform int point_count;
uniform int strand_length;
uniform float clock;
uniform float morph;
uniform sampler2D correspondence : filter_nearest, repeat_disable;
vec3 random3(float seed) {
	vec3 p = fract(seed * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yzz) * p.zyx);
}

#include "res://agent/views/visuals/particle_assembly_art/AssemblyMotion.gdshaderinc"

float assembly_time(vec3 seed, vec3 start, vec3 end) {
	if (linked_strands() && (flight_id==0 || flight_id==1 || flight_id==5)) {
		float lag = 0.059+0.052*sin(end.x*2.0+start.y);
		return smoothstep(lag,lag+0.88,morph);
	}
	float group = 0.5 + 0.5 * sin(start.x*3.7 + start.y*2.2 + end.y);
	float delay = 0.11*group + 0.05*seed.y + 0.065*(end.x + 1.30);
	if (target_motion==BRANCH || target_motion==TREE || target_motion==CITY || target_motion==CRYSTAL) {
		delay = 0.47*clamp(0.5+end.y*0.46+end.x*0.062,0.0,1.0)+0.05*seed.y;
		return smoothstep(delay,delay+0.48,morph);
	}
	if (target_motion==PHOENIX) {
		delay = 0.365*abs(end.x)+0.045*seed.y;
		return smoothstep(delay,delay+0.52,morph);
	}
	if (flight_id == 4 || flight_id == 5) {
		delay = 0.38 * clamp(0.5 + 0.4 * end.x, 0.0, 1.0) + 0.08*seed.y;
		return smoothstep(delay, delay + 0.52, morph);
	}
	if (flight_id == 8) {
		return clamp((morph - 0.045*seed.y) / 0.95,0.0,1.0);
	}
	return smoothstep(delay, delay + 0.65, morph);
}

// Signed pairs are stored as two 16-bit fixed-point numbers in RGBA8.
// Compatibility render targets do not need to support floating-point color.
vec4 encode_pair(vec2 value, float extent) {
	vec2 bits = floor(clamp(value/extent,-1.0,1.0)*32767.0 + 32768.5);
	return vec4(floor(bits/256.0),mod(bits,256.0))/255.0;
}

vec2 decode_pair(vec4 value, float extent) {
	vec4 bytes = floor(value*255.0+0.5);
	return (bytes.xy*256.0 + bytes.zw - 32768.0) * (extent/32767.0);
}
