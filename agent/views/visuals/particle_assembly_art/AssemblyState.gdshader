shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://agent/views/visuals/particle_assembly_art/AssemblyPath.gdshaderinc"

uniform sampler2D previous_state : filter_nearest, repeat_disable;
uniform float dt;
uniform bool reset;
uniform bool record;
uniform int segments;
uniform vec3 cursor;
uniform vec2 impulse;
uniform float link_energy;

vec2 read_pair(int id, int row) {
	float extent = row==1 ? 12.0 : (row==3 ? 1.5 : 3.0);
	return decode_pair(texelFetch(previous_state,ivec2(id,row),0),extent);
}

vec3 position_of(int id) {
	return vec3(read_pair(id,0),read_pair(id,2).x);
}

vec3 velocity_of(int id) {
	return vec3(read_pair(id,1),read_pair(id,2).y*4.0);
}

// Weighted separation, alignment and cohesion in 3D. The spatial graph
// follows the destination, with a distance cutoff across disconnected parts.
vec3 flock(int other, vec3 pos, vec3 v) {
	vec3 offset = position_of(other) - pos;
	float r2 = dot(offset,offset);
	float proximity = 1.0 - smoothstep(0.001,0.024,r2);
	vec3 align = velocity_of(other)-v;
	float repel = 1.0-smoothstep(0.0,0.0007,r2);
	return proximity*(offset*(12.0-330.0*repel)+align*1.9);
}

// Pass a fraction of a spark to nearby drivers before it decays. A new
// generation of the fine dust inherits that excitation at the same anchor.
float transfer(int id,vec3 pos) {
	vec3 d = position_of(id)-pos;
	return read_pair(id,3).x*(1.0-smoothstep(0.002,0.037,dot(d,d)));
}

void fragment() {
	int id = int(FRAGCOORD.x);
	int row = int(FRAGCOORD.y);
	// Rows 0..3 hold XY, horizontal velocity, Z and vertical velocity,
	// then excitation and age. The two history planes follow these.
	if (row>=4 && !reset) {
		int first = row<4+segments ? 4 : 4+segments;
		int source = first==4 ? 0 : 2;
		int from = record ? (row==first ? source : row-1) : row;
		COLOR = texelFetch(previous_state,ivec2(id,from),0);
	} else if (row==3) {
		vec3 seed = random3(float(id)+1.0);
		vec2 state = vec2(0.0,seed.z);
		if (!reset) {
			ivec4 map = ivec4(texelFetch(correspondence,ivec2(id,0),0));
			vec3 pos = position_of(id);
			state = read_pair(id,3);
			state.y = fract(state.y + dt*(0.14+0.25*seed.x));
			float neighbors = max(transfer(map.z,pos),transfer(map.w,pos));
			float pressure = cursor.z*exp(-37.0*dot(pos.xy-cursor.xy,pos.xy-cursor.xy));
			float glint = 1.0-smoothstep(0.0,0.04,state.y);
			float source = max(pressure,glint*(0.34+0.66*energy));
			source = max(source,link_energy*exp(-dot(pos,pos)*3.7));
			state.x = max(source,mix(state.x,neighbors,1.0-exp(-dt*6.9))*exp(-dt*2.4));
		}
		COLOR = encode_pair(state,1.5);
	} else {
		ivec4 map = ivec4(texelFetch(correspondence,ivec2(id,0),0));
		vec3 tangent;
		vec3 a = source_rotation * sample_path(source_points,map.x,source_motion,tangent).xyz;
		vec3 b = target_rotation * sample_path(target_points,map.y,target_motion,tangent).xyz;
		vec3 seed = random3(float(id)+1.0);
		float t = assembly_time(seed,a,b);
		vec3 goal = trajectory(a,b,t,seed);
		vec3 pos = goal;
		vec3 v = vec3(0.0);
		if (!reset) {
			pos = position_of(id);
			v = velocity_of(id);
			vec2 d = pos.xy - cursor.xy;
			vec3 force = flock(map.z,pos,v) + flock(map.w,pos,v);
			force += cursor.z*exp(-13.0*dot(d,d))*vec3(d*65.0 + impulse*8.0,5.7);
			float omega = 26.0 + 12.0*seed.x;
			float drag = 0.68 + 0.19*seed.z;
			// Bounded substeps keep the spring stable during a slow frame.
			int steps = clamp(int(ceil(dt*120.0)),1,8);
			float h = dt/float(steps);
			for (int i=0;i<steps;i++) {
				v += h*((goal-pos)*omega*omega - 2.0*drag*omega*v + force);
				pos += h*v;
			}
		}
		// Projection drivers are pinned to the same rigid camera transform
		// used by the visible points. Keep the history and exit velocity in sync.
		if (!reset && (source_motion == PROJECTION || target_motion == PROJECTION)) {
			float amount = mix(float(source_motion == PROJECTION), float(target_motion == PROJECTION), t);
			float pin = smoothstep(0.0, 1.0, amount);
			v = mix(v, (goal - position_of(id)) / max(dt, 0.001), pin);
			pos = mix(pos, goal, pin);
		}
		if (row==2 || row>=4+segments) {
			COLOR = encode_pair(vec2(pos.z,v.z*0.25),3.0);
		} else {
			COLOR = row==1 ? encode_pair(v.xy,12.0) : encode_pair(pos.xy,3.0);
		}
	}
}
