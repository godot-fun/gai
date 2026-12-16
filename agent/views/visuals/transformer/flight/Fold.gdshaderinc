// Two independent feature surfaces twist around the rail. Curves, motes and
// the fine transverse traces all take samples of the same animated surface.
vec3 surface(float x,float s,float face,float level,out vec3 hue,out float crest) {
	float t = clock.y;
	float v = s-118.0;
	float turn = 0.057*v + 0.64*sin(v*0.096-0.3*t) + 0.29*signature.y;
	float phase = 0.24*v - 1.13*t + 1.74*face + 2.3*level;
	float flux = sin(0.26*x-0.23*v+0.72*t+signature.z*2.63);
	float wave = sin(x*0.44+phase+1.27*flux);
	float beat = cos(0.52*x-0.14*v+flux*1.46+0.48*t+1.83*residual[2].w);
	float wrinkle = sin(0.7*x-0.36*v+0.76*wave + 2.6*beat+1.23*t);
	float sharp = cos(1.47*x+0.38*v+2.3*wave+1.8*wrinkle);
	float angle = 0.21*wave + 0.09*wrinkle + 0.3*flux;
	float flow = 2.19*flux+1.63*wave+1.47*beat+0.66*wrinkle+0.16*sharp;
	float q = 6.08 + 0.47*level + flow;
	float h = 2.99+0.5*(q-2.99 + sqrt(square(q-2.99)+2.45));
	h += 4.0*smoothstep(157.0,184.0,s);
	vec2 plane = vec2(x+1.7*beat+0.92*flux,face*h);
	plane = twist(plane,turn+0.51*angle+0.16*level+0.28*sin(0.11*x+phase*0.5));
	float pulse = 0.5+0.5*cos(0.15*x+0.29*v-t*1.68+wave*0.84);
	float gleam = 0.5+0.5*cos(1.14*x+0.84*v-2.24*t+0.92*wrinkle);
	crest = pow(pulse,7.0)*0.68+0.32*pow(gleam,10.0);
	float spectrum = 0.5+0.5*sin(0.24*x-0.11*s+0.54*t+signature.x);
	vec3 ice = mix(INDIGO,mix(ICE,AQUA,0.24),smoothstep(0.05,0.91,spectrum));
	vec3 fire = mix(mix(ORCHID,FIRE,0.14),mix(FIRE,SUN,pulse),smoothstep(0.13,1.0,spectrum));
	hue = mix(ice,fire,0.5+0.49*face);
	hue = mix(hue,WHITE,0.34*square(crest)+0.14*gleam);
	return along(s,plane);
}

float shore(float x,float s) {
	return window(s,109.0,121.0,164.0,184.0)*(1.0-smoothstep(12.0,22.0,abs(x)));
}
