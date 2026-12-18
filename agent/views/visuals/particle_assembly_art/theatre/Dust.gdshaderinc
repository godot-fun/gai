// Particle units live on a 1200 × 700 stage, with Y pointing down.
// Each group of 1000 contains every material, including on the lowest tier.
uniform float seconds;
uniform int act;
uniform float unit;
uniform float intensity;
uniform float exposure;
uniform bool dark;
uniform vec2 drift;
uniform vec2 attractor;
uniform float gather;
uniform float pulse;
uniform float scattering;

const vec3 JADE = vec3(0.08, 0.89, 0.90);
const vec3 AZURE = vec3(0.09, 0.53, 0.97);
const vec3 LAPIS = vec3(0.16, 0.27, 0.88);
const vec3 ICE = vec3(0.60, 0.95, 1.0);
const vec3 GOLD = vec3(1.0, 0.56, 0.105);
const vec3 BRASS = vec3(0.93, 0.34, 0.07);
const vec3 SCARLET = vec3(1.0, 0.085, 0.19);
const vec3 ROSE = vec3(1.0, 0.28, 0.49);
const vec3 IVORY = vec3(1.0, 0.84, 0.51);
const vec3 PEARL = vec3(0.97, 0.97, 1.0);

struct Grain {
	vec2 pos;
	vec3 pigment;
	float power;
	float radius;
	float star;
};

Grain grain(vec2 p, vec3 color, float power, float radius) {
	return Grain(p, color, power, radius, 0.0);
}

Grain spark(vec2 p, vec3 color, float power, float radius) {
	return Grain(p, color, power, radius, 1.0);
}

Grain hidden() {
	return Grain(vec2(600.0,350.0), GOLD, 0.0, 0.0, 0.0);
}

float sat(float v) { return clamp(v, 0.0, 1.0); }
float sq(float x) { return x*x; }
float bell(float x) { return exp(-x*x); }
vec2 polar(float a) { return vec2(cos(a), sin(a)); }
vec2 normal_of(vec2 axis) { return vec2(-axis.y, axis.x); }
vec2 spin(vec2 v, float angle) { return v.x*polar(angle) + v.y*normal_of(polar(angle)); }
vec2 scatter(vec4 s) { return (s.xy+s.zw-1.0)*2.1; }

// Integer hashes keep the same grains on a moving surface even across renderers.
vec4 dice(int index) {
	uvec4 x = uint(index+113) * uvec4(747796405u, 2891336453u, 277803737u, 1597334677u);
	x = (x ^ (x >> uvec4(16u))) * 2246822519u;
	x = (x ^ (x >> uvec4(13u))) * 3266489917u;
	return vec4((x ^ (x >> uvec4(16u))) & uvec4(16777215u)) * (1.0/16777216.0);
}

Grain filament(vec2 a, vec2 b, float width, vec3 color, float power, vec4 s) {
	vec2 axis = normalize(b - a + vec2(0.00001));
	vec2 p = mix(a,b,s.x) + normal_of(axis) * width * (s.y + s.w - 1.0);
	return grain(p,color,power*(0.38+s.z),0.69+0.87*s.w);
}

// Sampling the sphere in 3D gives a denser circumference, two reflected
// lights and a thin, bright caustic on the side opposite the main light.
Grain pearl(vec2 center, vec2 radius, vec3 color, vec4 s, float power) {
	float z = 2.0*s.x - 1.0;
	vec2 xy = polar(TAU*s.y) * sqrt(max(0.0,1.0-z*z));
	float rim = bell(z*5.6);
	float caustic = bell((length(xy-vec2(0.08,-0.14))-0.94)*12.0)*sat(xy.y);
	float window = bell(length((xy-vec2(-0.42,-0.56))*vec2(4.4,7.4)));
	float gleam = 0.72*rim + 0.93*caustic + window*1.5;
	float light = (0.10 + 0.11*abs(xy.y) + gleam)*(0.42+s.w);
	return grain(center+radius*xy,mix(color,PEARL,sat(0.52*gleam)),power*light,0.67+0.79*s.z);
}
