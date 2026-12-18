// Motion IDs mirror ParticleAssemblyArt.Motion. Geometry is transformed
// independently at both ends so a rotating sculpture never snaps on exit.
const int KNOT = 1;
const int STRIP = 2;
const int GALAXY = 3;
const int BRAIN = 4;
const int WINGS = 5;
const int ATTRACTOR = 6;
const int LENS = 7;
const int HYPERCUBE = 8;
const int FLOWER = 9;
const int SEARCH = 10;
const int PAGE = 11;
const int TERMINAL = 12;
const int HOURGLASS = 13;
const int RADAR = 14;
const int BRANCH = 15;
const int MEMORY = 16;

vec2 turn(vec2 p, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return vec2(c*p.x - s*p.y, s*p.x + c*p.y);
}

#include "res://agent/views/visuals/particle_assembly_art/AssemblyRig.gdshaderinc"

#include "res://agent/views/visuals/particle_assembly_art/AssemblyWork.gdshaderinc"

// Analytic curl of a sum of smooth stream functions. Nearby particles
// follow the same divergence-free eddies at two different spatial scales.
vec2 curl_field(vec2 p, float time) {
	vec2 a = p * 3.2 + vec2(0.63, -0.47) * time;
	vec2 b = p * 7.7 + vec2(-0.41, 0.68) * time;
	return vec2(sin(a.x)*cos(a.y), -cos(a.x)*sin(a.y))
		+ 0.36 * vec2(sin(b.x)*cos(b.y), -cos(b.x)*sin(b.y));
}

vec4 sample_path(sampler2D points, int id, int mode, out vec3 tangent) {
	tangent = vec3(0.0);
	if (mode == KNOT || mode == STRIP || mode == ATTRACTOR) {
		int count = mode == KNOT ? strand_length : (mode == STRIP ? 300 : point_count);
		int strand = id / count;
		int base = strand * count;
		float speed = mode == ATTRACTOR ? 54.0 : (8.0 + float(strand % 4) * 1.5);
		float u = mod(float(id - base) + flow_time * speed, float(count));
		vec4 p = texelFetch(points, ivec2(base + int(u), 0), 0);
		vec4 q = texelFetch(points, ivec2(base + (int(u) + 1) % count, 0), 0);
		if (mode == ATTRACTOR && int(u) == point_count-1) {
			return p;
		}
		tangent = q.xyz - p.xyz;
		return mix(p, q, fract(u));
	}
	vec4 p = texelFetch(points, ivec2(id, 0), 0);
	if ((mode>=SEARCH && mode<=MEMORY) || (mode>=GEAR && mode<=COMPLETE)) {
		return instrument(p,id,mode);
	}
	if (mode >= TREE) {
		if (mode==PHOENIX && id%1500<1299) {
			int k = id%1500<900 ? id%50 : (id%1500-900)%57;
			vec3 q = texelFetch(points,ivec2(id+(k==0 ? 1 : -1),0),0).xyz;
			tangent = (q-p.xyz)*(k==0 ? 1.0 : -1.0);
		}
		if (mode == KLEIN || mode == CITY || mode == CRYSTAL) {
			int k = mode == KLEIN ? id%200 : (mode == CITY ? id%45 : id%100);
			bool forward = k==0 || (mode == CITY && k==24) || (mode == CRYSTAL && k==64);
			vec3 neighbor = texelFetch(points,ivec2(id+(forward ? 1 : -1),0),0).xyz;
			bool edge = mode == KLEIN || (mode == CITY ? (k<34 || id>=2700) : k<82);
			if (edge) {
				tangent = (p.xyz-neighbor)*(forward ? -1.0 : 1.0);
			}
		}
		return animate_rig(p, id, mode, tangent);
	} else if (mode == GALAXY) {
		float r = length(p.xy);
		p.xy = turn(p.xy, flow_time * 0.16 + 0.19 * sin(flow_time * 0.57 - 4.0*r));
		tangent.xy = vec2(-p.y, p.x) * 0.025;
		p.w *= 0.64 + 0.32 * cos(11.0*r - flow_time * 1.5);
	} else if (mode == WINGS) {
		float beat = 0.52 + 0.53 * sin(clock * 3.5 - abs(p.x)*0.88) + 0.13 * sin(clock * 7.0);
		p.xz = turn(p.xz, sign(p.x) * beat);
		p.y += 0.046 * sin(3.5 * clock);
		p.w *= 0.48 + 0.68 * smoothstep(0.08,0.52,length(p.xy));
	} else if (mode == BRAIN) {
		int k = id%1500;
		if (k<960) {
			int neighbor_id = id+((k%80==0) ? 1 : -1);
			tangent = texelFetch(points,ivec2(neighbor_id,0),0).xyz - p.xyz;
		}
		float side = float(id/1500);
		float phase = p.y*6.0 + abs(p.x)*3.8 - flow_time*2.96 + side*1.4;
		if (k>=1200) {
			float branch = float((k-1200)/30);
			float t = float((k-1200)%30)/29.0;
			float packet = pow(0.5+0.5*cos(t*4.73-flow_time*5.4+1.41*branch+side*1.62),12.0);
			p.w *= 0.48+packet*(1.72+1.43*energy);
		} else {
			float firing = cos(phase+1.48*sin(6.0*p.x)+0.7*sin(5.0*p.y));
			p.w *= 0.64+(0.72+energy*0.69)*smoothstep(0.79,1.0,firing);
		}
		p.xyz *= 1.0+0.014*sin(flow_time*2.9);
	} else if (mode == LENS) {
		float r = length(p.xy);
		vec2 orbit = turn(p.xy, flow_time * 0.64 / r);
		float far_side = smoothstep(-0.06, 0.55, orbit.y / r);
		float arc = sqrt(max(0.0, 1.0 - orbit.x*orbit.x / (r*r)));
		float lens = exp(-3.6 * (r - 0.37));
		// Bend the back of the disk above the shadow, with a thin secondary image.
		float lift = (id % 5 == 0) ? -0.46 : 0.55;
		p.xyz = vec3(orbit.x, orbit.y*0.205 + p.z + lift*arc*far_side*lens, -orbit.y*0.4);
		p.w *= (0.74 - orbit.x*0.46) * smoothstep(0.24, 0.36, length(p.xy));
		tangent.xy = vec2(-orbit.y, orbit.x * 0.2) * 0.04;
		if (id%23==0) {
			float side = id%2==0 ? 1.0 : -1.0;
			float phase = float(id)*2.39996 + clock*2.4;
			float age = fract(float(id)*0.38197+flow_time*0.69);
			float width = 0.011+age*age*0.066;
			p.xyz = vec3(width*cos(phase),side*(0.269+0.87*age),width*sin(phase));
			tangent.xy = vec2(0.001,0.019);
			p.w = sin(age*PI)*0.84;
		}
	} else if (mode == HYPERCUBE) {
		int sample_id = id * 3072 / point_count;
		int edge = sample_id / 96;
		float w = ((edge % 8) >= 4) ? 1.0 : -1.0;
		if (edge >= 24) {
			w = float(sample_id % 96) / 47.5 - 1.0;
		}
		vec2 xw = turn(vec2(p.x, w), clock * 0.55);
		p.x = xw.x;
		p.yz = turn(p.yz, clock * 0.28);
		p.xyz *= 0.442 / (1.0 - xw.y * 0.29);
	} else if (mode == FLOWER) {
		float r = length(p.xy);
		float opening = 0.5 + 0.5 * sin(clock*1.23 - 2.6*r);
		p.w *= 0.36 + 0.64 * smoothstep(0.12,0.38,r);
		p.xy *= 0.82 + 0.20 * opening;
		p.z += r*(0.42 - opening*0.48);
		p.xy = turn(p.xy, 0.24 * r + 0.15 * clock);
	}
	return p;
}

bool ribbon_mode(int mode) {
	return mode==KNOT || mode==STRIP || mode==DNA;
}

bool linked_strands() {
	return source_motion!=target_motion && ribbon_mode(source_motion) && ribbon_mode(target_motion);
}

// Flight IDs mirror ParticleAssemblyArt.Flight. Every path shares the
// original endpoints, including position, weight and depth.
vec3 trajectory(vec3 a, vec3 b, float t, vec3 seed) {
	float arc = 4.0*t*(1.0-t);
	vec3 pos = mix(a,b,t);
	vec2 chord = b.xy - a.xy;
	vec2 bend = vec2(-chord.y, chord.x) * (0.23 + 0.06*sin(3.0*a.y));
	if (linked_strands() && (flight_id==0 || flight_id==1 || flight_id==5)) {
		pos.xy += vec2(-chord.y,chord.x)*arc*0.38;
		pos.z += arc*0.18*sin(pos.x*2.6+pos.y*1.57);
	} else if (flight_id == 1) {
		pos.xy = turn(pos.xy, arc*(0.48 + 0.15*sin(a.y*3.0)));
		pos.y += arc * sin(3.1*a.x + t)*0.12;
	} else if (flight_id == 2) {
		pos *= 1.0 - arc * 0.38;
		pos.xy = turn(pos.xy, arc*0.57);
	} else if (flight_id == 3) {
		pos.z += arc*0.93;
		pos.xy *= 1.0 + arc*0.16;
	} else if (flight_id == 4) {
		pos.x += arc*0.045*sin(18.0*b.y);
		pos.z += arc*0.52;
	} else if (flight_id == 5) {
		pos.y += arc*0.18*sin(5.0*b.x + 5.0*t);
	} else if (flight_id == 6 || flight_id == 7) {
		float sign_spin = flight_id == 6 ? 1.0 : -1.0;
		float angle = floor((atan(a.y,a.x+0.0001)+PI)*0.63662)*1.5707963 + t*sign_spin;
		pos.xy = pos.xy*(1.0-0.63*arc) + vec2(cos(angle),sin(angle))*0.72*arc;
	} else if (flight_id == 8) {
		float crush = smoothstep(0.09,0.42,t);
		float reveal = smoothstep(0.49,0.97,t);
		pos = mix(a*(1.0-0.94*crush), b, reveal);
		float wave = smoothstep(0.43,0.64,t)*(1.0-smoothstep(0.64,0.97,t));
		pos.xy += turn(vec2(0.34 + seed.x*0.75,0.0), TAU*seed.z)*wave;
	} else if (flight_id == 9) {
		pos.y += arc*(0.35 + 0.48*seed.y);
	} else if (flight_id == 10) {
		pos.xy += turn(vec2(0.52,0.0), floor(seed.z*9.0)*TAU/9.0)*arc;
	} else {
		pos.xy += bend*arc;
	}
	// Small underdamped overshoot, zero at both endpoints.
	float settle = max(t-0.76, 0.0);
	pos.xy += chord * (0.042 * sin(26.18*settle) * exp(-settle*7.0));
	return pos;
}
