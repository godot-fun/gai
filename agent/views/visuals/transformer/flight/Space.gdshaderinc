// World space is right handed. The flight goes down -Z. One unit of
// distance is shared by the camera rail, station geometry and motion trails.
uniform vec4 clock; // story, unfrozen time, distance, speed
uniform vec4 optics; // focal length in px, height in px, aspect, resolution gain
uniform vec4 signature;
uniform vec4 residual[6];
uniform vec4 attention[14];
uniform vec4 encoding[14];
uniform float bins[48];
uniform int count;
uniform vec3 axis;
uniform float activity;
uniform ivec2 packet; // grains per instance and total grain count
uniform vec3 tint : source_color;

const vec3 OCEAN = vec3(0.046,0.34,1.0);
const vec3 ICE = vec3(0.075,0.81,1.0);
const vec3 AQUA = vec3(0.025,1.0,0.78);
const vec3 INDIGO = vec3(0.32,0.16,1.0);
const vec3 ORCHID = vec3(0.81,0.18,0.79);
const vec3 FIRE = vec3(1.0,0.17,0.041);
const vec3 AMBER = vec3(1.0,0.49,0.089);
const vec3 SUN = vec3(1.0,0.77,0.36);
const vec3 WHITE = vec3(1.0,0.954,0.84);

float square(float x) { return x*x; }
float clamp01(float x) { return clamp(x,0.0,1.0); }
float gauss(float x) { return exp(-x*x); }
vec2 radial(float a) { return vec2(cos(a),sin(a)); }
vec2 twist(vec2 p,float a) {
	vec2 n = radial(a);
	return mat2(n,vec2(-n.y,n.x))*p;
}
vec2 across(vec2 p) { return vec2(-p.y,p.x)*inversesqrt(1e-8+dot(p,p)); }
vec4 rand4(int id) {
	uvec4 p = uint(id)*uvec4(747796405u,1597334677u,277803737u,3812015801u)+2891336453u;
	p ^= p >> 16u;
	p *= uvec4(2279642173u,2246822519u,3266489917u,2654435761u);
	p ^= p >> 15u;
	return vec4(p >> 8u)/16777216.0;
}

vec3 rail(float s) {
	float x = 5.2*sin(s*0.057) + 1.45*cos(0.127*s+0.23);
	float y = 3.8*cos(s*0.064+1.5) + 1.15*sin(0.116*s-2.2);
	return vec3(vec2(x,y)*(1.0-smoothstep(167.0,212.0,s)),-s);
}

vec3 along(float s,vec2 p) {
	return rail(s)+vec3(p,0.0);
}

float window(float t, float a,float b,float c,float d) {
	return smoothstep(a,b,t)*(1.0-smoothstep(c,d,t));
}

float lens_gate(float depth,float limit) {
	return window(depth,0.4,2.55,limit*0.5,limit);
}

vec3 head_tint(int head) {
	if (head == 0) { return mix(ICE,tint,0.27); }
	if (head == 1) { return mix(INDIGO,ORCHID,0.21); }
	return mix(AMBER,SUN,0.28);
}

// Project a width in pixels back onto the view plane at the actual distance
// of the sample. Native clipping and occlusion still happen after this.
vec3 billboard(vec3 p,vec2 offset,mat4 inv_view) {
	return p + mat3(inv_view)*vec3(offset,0.0);
}

vec3 ribbon(vec3 p,vec3 next,float side,float width,mat4 view,mat4 inv_view) {
	vec3 a = (view*vec4(p,1.0)).xyz;
	vec3 b = (view*vec4(next,1.0)).xyz;
	vec2 n = across(a.xy*b.z-b.xy*a.z);
	return billboard(p,n*side*width,inv_view);
}

vec3 hot_color(float warm,float glint) {
	vec3 ice = mix(OCEAN,ICE,smoothstep(0.0,0.4,warm));
	vec3 bright = mix(FIRE,SUN,smoothstep(0.61,1.0,warm));
	return mix(mix(ice,bright,smoothstep(0.51,0.62,warm)), WHITE, glint);
}
