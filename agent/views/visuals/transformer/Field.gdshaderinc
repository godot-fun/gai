// Every pass samples the same geometry in a 1600 x 900 frame. Depth is in
// drawing units. The projection is shared by the dust, filaments and glints.
uniform vec4 stamps; // time, opening, accumulated event current, closing
uniform vec4 pulse; // reasoning activity, content, turn, finish
uniform vec4 eye; // pointer xy, query, long camera drift
uniform vec4 flight; // negative or phase, landing intensity, destination
uniform vec4 hidden[14];
uniform vec2 cycle; // seconds on the chat page (-1 for the overview), aperture strength
uniform float network;
uniform float revisit;
uniform vec4 ports[14]; // token centre, visibility, generated
uniform vec4 vectors[14];
uniform vec4 weights[14];
uniform vec4 layers[6];
uniform vec4 tools[4];
uniform float spectrum[48];
uniform vec3 accent : source_color;
uniform float entropy;
uniform vec4 context;
uniform float px;
uniform int count;
uniform bool inspect;
uniform bool live;
uniform vec2 origin;
uniform vec2 bend;
uniform vec2 sweep;

const vec3 CYAN = vec3(0.034, 0.79, 0.97);
const vec3 JADE = vec3(0.024, 0.95, 0.72);
const vec3 COBALT = vec3(0.056, 0.21, 0.94);
const vec3 VIOLET = vec3(0.41, 0.21, 0.97);
const vec3 CORAL = vec3(1.0, 0.19, 0.105);
const vec3 GOLD = vec3(1.0, 0.47, 0.082);
const vec3 HONEY = vec3(1.0, 0.78, 0.36);
const vec3 PEARL = vec3(1.0, 0.938, 0.77);

float sq(float x) { return x*x; }
float sat(float x) { return clamp(x, 0.0, 1.0); }
float bell(float x) { return exp(-x*x); }
vec2 polar(float a) { return vec2(cos(a), sin(a)); }
vec2 normal_to(vec2 v) { return vec2(-v.y, v.x) * inversesqrt(0.00001 + dot(v,v)); }
vec2 rot(vec2 v, float a) {
	vec2 d = polar(a);
	return mat2(d,vec2(-d.y,d.x))*v;
}
vec2 bezier(vec2 a, vec2 b, vec2 c, vec2 d, float t) {
	float q = 1.0 - t;
	return q*q*(q*a + 3.0*t*b) + t*t*(3.0*q*c + t*d);
}

// Integer seeds keep the fine grains decorrelated, including on a still frame.
vec4 seed4(int id) {
	uvec4 v = uint(id) * uvec4(747796405u, 1597334677u, 277803737u, 3812015801u) + 2891336453u;
	v ^= v >> 16u;
	v *= uvec4(2279642173u, 2246822519u, 3266489917u, 2654435761u);
	v ^= v >> 15u;
	return vec4(v >> 8u) / 16777216.0;
}

float imbue() { return smoothstep(1.35, 2.9, stamps.y); }
float gather() { return smoothstep(3.08, 4.52, stamps.y); }
float fold() { return smoothstep(5.61, 7.56, stamps.y)*(1.0-revisit); }
float choose() { return smoothstep(7.22, 9.1, stamps.y); }
float closing() { return smoothstep(0.04, 0.81, stamps.w); }
float contraction() {
	return smoothstep(0.0,0.26,flight.x) * (1.0-smoothstep(0.43,0.87,flight.x));
}
float landing_age() { return -log(max(flight.y,0.0001))/3.7; }
float feedback_time() { return smoothstep(0.52, 1.0, flight.x); }
vec2 feedback(float t) { return bezier(origin, bend, sweep, flight.zw, t); }
float sparse() { return 1.0 - smoothstep(1.0, 7.0, float(count)); }

vec3 head_color(int h) {
	if (h == 0) { return mix(CYAN, accent, 0.28); }
	if (h == 1) { return mix(COBALT, VIOLET, 0.54); }
	return mix(CORAL, HONEY, 0.66);
}

vec3 tool_color(int id) {
	vec4 value = tools[id];
	return value.z < 0.0 ? HONEY : mix(JADE, CORAL, value.w);
}

// A perspective camera with a breathing lens. Focus follows the front folds.
// Reduce only the physical extent on the overlay, leaving the type readable.
vec3 project(vec3 p) {
	float scale = 1.0/(1.0-p.z*0.00051);
	vec2 shift = eye.xy * (0.20*p.z + 14.0);
	vec2 q = (p.xy*scale + shift)*(live ? 0.965 : 1.0);
	// Compress the outer folds continuously as they approach the frame.
	// Leave room along the lower edge for the returning sequence.
	float curve = 53.0*min(1.0,sq(q.x/621.0));
	vec2 edge = vec2(520.0, (q.y < 0.0 ? 168.0 : 132.0) - curve);
	vec2 spread = vec2(234.0, q.y < 0.0 ? 226.0 : 190.0);
	vec2 d = max(abs(q) - edge, vec2(0.0));
	vec2 k = d/spread;
	q += sign(q)*d*(inversesqrt(1.0+k*k) - 1.0);
	return vec3(origin + q,p.z);
}

// Give each position a persistent place in space. Residuals displace the
// locations at successive depths. The same endpoints are used by all heads.
vec3 knot(int id) {
	vec4 state = hidden[id];
	float i = float(id);
	float u = i/max(1.0,float(count-1)) - 0.5;
	float r = float(count>1);
	float clock = stamps.x*0.38 + 0.12*stamps.z;
	float a = 2.402*i + 0.75*clock + 2.12*context.x;
	float x = (465.0*u*2.0 + 69.0*state.x + 44.0*cos(a))*r;
	float y = 163.0*sin(a) + 82.0*state.y;
	float z = 142.0*cos(a) + 105.0*state.z;
	vec3 p = vec3(x,y*r,z);
	p.xy = rot(p.xy,0.18*sin(clock*0.58)+eye.y*0.12);
	p.xz = rot(p.xz,0.33*cos(clock*0.64)+eye.x*0.39);
	return project(p);
}

vec3 nerve(int src, int dst, int h, float u, float lane) {
	vec3 a = knot(src);
	vec3 b = knot(dst);
	vec4 e = hidden[src];
	float d = length(a.xy - b.xy);
	float h1 = float(h) - 1.0;
	float spin = stamps.x*0.58 + e.w*4.15 + 1.4*h1;
	float wave = sin(u*PI);
	float width = 12.0+0.135*d;
	vec2 right = normal_to(b.xy-a.xy);
	float arcing = sin(4.3*u + 0.32*lane + spin) + 0.55*lane + 0.37*sin(9.42*u + e.x*4.0);
	vec3 spot = mix(a,b,u);
	if (src == dst) {
		float radius = (59.0+42.0*e.z + 17.0*lane)*(1.0+0.62*sparse());
		float theta = TAU*u + spin + 0.45*lane;
		spot.xy += polar(theta)*radius*wave;
	} else {
		spot.xy += right*(width*arcing + 16.0*cos(10.1*u+spin))*wave;
	}
	return spot;
}

// Open a pocket of negative space before a real glyph condenses.
float clearance(vec2 p) {
	float d = length((p-origin)/vec2(181.0,130.0));
	float open = mix(0.77,1.0,contraction());
	return mix(1.0, 0.024+0.976*smoothstep(0.71,1.47,d/open), choose()*(1.0-revisit));
}

// The six residuals bend a continuous sheet. Curl its ends around the optical
// axis before reading the distribution. There are no cuts between the views.
// a = azimuth, v = distance across the sheet, sheet = depth within the veil.
vec3 manifold(float a, float v, float sheet, float fiber) {
	float clock = stamps.x;
	float t = 0.44*clock + 0.21*stamps.z;
	float roll = choose();
	float release = contraction();
	float r = 2.0*v - 1.0;
	vec4 l = layers[0] + 0.65*layers[3];
	vec4 m = layers[2] + 0.67*layers[5];
	float wind = 0.48*t + l.y*1.28 + 2.15*context.w;
	float swell = sin(a*2.0 - wind + 2.3*v + 0.38*sheet + context.z*1.81);
	float beat = cos(a*3.0 + 0.62*t - (3.45+context.y)*v + m.w + 2.67*context.x);
	float wave = sin(5.0*a + sheet*0.35 - t*0.72 + 2.2*swell + r*2.7 + layers[1].x);
	float crease = sin(9.0*a + 2.56*wave + 2.0*beat + 5.0*r + 0.74*t + layers[4].w);
	float fray = sin(21.0*a + 2.9*crease + 4.0*wave - 1.4*t + 6.0*v);
	float detail = (crease*0.65 + fray*0.23)*(1.0-fiber);
	wave *= 1.0 - 0.62*fiber;
	float curl = 0.92*swell + 0.61*beat + 0.57*wave + 0.32*detail;
	// Let a landing cross the sheet once, from the outside towards the centre.
	float age = landing_age();
	float front = bell((v-0.94+1.32*age)*6.0)*smoothstep(0.0,0.16,age)*(1.0-smoothstep(0.44,0.94,age));
	float opening = 1.0 + 0.08*pulse.z + 0.043*front + 0.035*pulse.x;
	float across = 0.36 + 0.64*v;

	// The middle plane twists into a horizontal ribbon, with a second,
	// displaced turn appearing and disappearing behind the nearer one.
	float x = (clamp(a,0.0,TAU)/PI-1.0);
	float rise = 1.0 - 0.57*x*x;
	float h = (1.51+context.w*0.46)*PI*x + (1.56+context.x*0.55)*r + 0.53*sin(4.0*x + wind) - t*0.81;
	vec3 plane = vec3(573.0*x + 42.0*curl + 60.0*r,
		(155.0*sin(h) + 78.0*curl + 46.0*r + 23.0*sheet)*rise,
		183.0*cos(h) + 98.0*r + 53.0*beat + 34.0*sheet);

	float spread = clamp((entropy-0.72)*4.4,-0.28,0.28);
	float radius = 120.0 + v*(214.0+39.0*spread) + 16.0*sheet;
	float lobe = 0.55*cos(2.0*a - 0.38*t + 1.05*m.z) + 0.45*sin(3.0*a + 0.17*t - 0.93*l.x);
	float petal = cos(4.0*a + 0.63*t + 0.84*curl + 2.3*context.y);
	float fringe = sin(6.0*a - 0.31*t + 0.49*sheet + context.z);
	lobe += 0.94*context.z*petal + 0.68*context.w*fringe;
	radius += (48.0*curl + 53.0*lobe + 12.0*detail)*across;
	radius += (23.0+35.0*release)*sq(1.0-v) + 18.0*front;
	float theta = a + (0.56+0.48*context.z)*r + 0.13*curl + 0.065*sheet + 0.18*t + m.y*0.8 + 2.31*context.w;
	vec2 xy = polar(theta)*radius;
	float depth = (94.0*swell - 120.0*beat + 57.0*wave + 27.0*detail)*across + 34.0*sheet;
	vec3 loop = vec3(xy,depth);
	float lean = 0.42 + 0.36*sin(t*0.51 + 1.2*l.z + 2.7*context.z) + 0.44*eye.w + 0.28*context.w;
	lean *= 1.0-0.66*release;
	loop.yz = rot(loop.yz,lean);
	loop.xz = rot(loop.xz,0.26*sin(0.47*t + m.x) + 0.15*eye.x);
	loop.xy *= vec2(1.38 + 0.10*context.z,0.79 - 0.086*context.x);
	loop.xy = rot(loop.xy,0.16*sin(0.4*t + m.y) + 0.42*context.w + 0.10*eye.y);
	return mix(plane, loop, roll)*opening;
}

// Cool and incandescent currents meet along the creases, rather than across
// a screen-space gradient. Their boundary moves with the material.
vec3 pigment(float a, float v, float sheet, float z) {
	float clock = stamps.x;
	float s = a + v*2.18 - 0.31*clock + layers[3].z + 0.52*sheet + 2.4*context.x;
	float f = 0.5 + 0.5*sin(s + 0.67*sin(3.0*a - 0.26*clock + 3.14*v));
	float gleam = 0.5 + 0.5*sin(s*3.0 + 1.42*sheet + 1.05*clock);
	vec3 ice = mix(COBALT, mix(CYAN,JADE,0.31),0.23 + 0.74*gleam);
	ice = mix(ice,accent,0.10);
	vec3 ember = mix(CORAL,HONEY,0.12+gleam*0.83);
	vec3 cold = mix(ice,VIOLET,smoothstep(0.28,0.66,f)*0.82);
	vec3 color = mix(cold, ember, smoothstep(0.56,0.79,f+0.11*context.y));
	return mix(color,PEARL,sat((z-46.0)/360.0 + 0.10*gleam)*0.49);
}
