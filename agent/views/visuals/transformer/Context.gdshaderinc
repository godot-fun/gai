// The first layer is triangular. A path exists only when source <= target.
uniform vec4 links[105];

float weight_at(int src, int target, int h) {
	int row = (target * (target + 1)) / 2;
	return links[row + src][h];
}

vec3 tone(int i, float v) {
	vec4 e = vectors[i];
	vec3 sky = mix(CYAN, COBALT, 0.40 + 0.35*e.x);
	vec3 fire = mix(GOLD,PEARL,0.31+0.28*e.z);
	float glow = 0.5 + 0.5*sin(e.z*3.1 - e.y*2.58 + v*4.3);
	vec3 color = mix(sky,fire,smoothstep(0.33,0.94,glow));
	return mix(color, vec3(0.81,0.90,1.0), 0.35*sq(1.0-v));
}

// One address in the embedding becomes one curl. Equal pieces have equal
// shape before the positional rotation; the phase itself advances by site.
vec3 plume(int i, float u, float lane, float shell) {
	vec4 e = vectors[i];
	float t = stamps.x;
	float phase = dot(e,vec4(3.0,-1.8,2.42,0.76));
	float a = phase + 1.08*t + 0.47*float(i);
	float twist = a + u*(7.54 + e.z*3.8) + 1.42*sin(u*4.6 + e.y*4.0);
	float height = 323.0 + 139.0*e.x + 66.0*e.y + 18.0*cos(phase+1.03*t);
	height = mix(height,433.0 + 41.0*e.z,sparse());
	float belly = sin(PI*u);
	float radius = (6.0 + 23.0*belly + 15.0*sin(u*9.43+phase))*(1.0+0.35*lane);
	float side = 0.85*sin(twist*0.75)+0.43*sin(12.0*u-1.03*t);
	vec2 spiral = polar(twist + shell*2.094 + 0.62*lane)*radius;
	float gain = 1.0 + 2.1*sparse();
	float x = (spiral.x + side*(13.0+7.0*e.w))*gain;
	x += 51.0*sparse()*shell*belly;
	float y = -u*height + 0.44*spiral.y;
	return vec3(ports[i].xy + vec2(x,y-39.0), spiral.y*3.5+e.w*31.0);
}

vec2 source(int i) {
	return ports[i].xy-vec2(0.0,38.0);
}

// Lift every prefix into a fan. Different heads travel on different planes.
// The self edge is a loop even with no other context in the frame.
vec3 arc(int src, int dst, int h, float u, float lane) {
	vec2 a = source(src);
	vec2 b = source(dst);
	vec4 e = vectors[src];
	float clock = stamps.x;
	float spin = e.y*1.41 - 0.56*clock + 0.49*lane;
	float side = float(h) - 1.0;
	float d = b.x-a.x;
	float height = (126.0 + 0.233*d + 37.0*e.z + 18.0*cos(spin))*(1.0+0.24*sparse());
	height *= (1.0 + 0.17*side + 0.038*lane);
	float bow = (56.0*side + 19.0*lane + 44.0*cos(spin))*(1.0+0.75*sparse());
	height = min(height,473.0);
	vec2 first = a + vec2(0.13*d+bow,-1.31*height);
	vec2 last = b + vec2(-0.14*d+bow,-1.09*height*(1.11+0.26*sin(spin)));
	if (src == dst) {
		float angle = -0.5*PI + side*(0.58 + 0.48*sparse())+0.15*sin(spin);
		vec2 front = polar(angle);
		vec2 across = vec2(-front.y,front.x);
		float wing = (106.0 + 48.0*lane)*(1.0+1.53*sparse());
		float reach = 126.0 + 21.0*lane + 396.0*sparse();
		first = a+reach*front+wing*across;
		last = a+reach*front-wing*across;
	}
	float phase = (9.0 + 2.3*e.z)*u + spin + lane*0.53 + side*1.2;
	vec2 point = bezier(a,first,last,b,u);
	float spread = sin(PI*u);
	point.x += spread*(20.0*sin(phase) + 9.0*sin(phase*2.1));
	point.y += spread*(22.0*cos(phase) + 7.0*sin(phase*1.72+side));
	vec3 path = vec3(point,spread*(side*108.0+82.0*cos(phase)+lane*58.0));
	if (network > 0.0) { path = mix(path,nerve(src,dst,h,u,lane),smoothstep(0.0,1.0,network)); }
	return path;
}
