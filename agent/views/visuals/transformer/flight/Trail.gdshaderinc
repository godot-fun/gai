uniform vec4 lead;
uniform vec4 ride;
uniform vec3 wake[13];

// The blue trail follows the real path. On the way home amber fibres trail
// back towards the aperture the emerging word has just left behind.
vec3 comet(float u,vec4 a,vec4 b,mat4 eye) {
	float t = clock.y;
	float phi = a.w*TAU+0.78*t;
	float wave = sin(u*PI);
	float s = u*(22.4+8.0*a.y);
	float stir = (1.0+0.74*sin(0.71*t+4.96*u+6.1*a.x));
	float turn = phi+u*4.1+0.19*cos(8.0*u+t*2.1+0.3*b.y);
	float radius = (0.23+0.11*b.z)*(1.0-0.72*u)+0.52*wave*stir;
	vec2 curl = radial(turn+0.18*b.w)*radius;
	curl += 0.096*wave*radial(11.0*u+4.21*t+2.0*b.x);
	vec3 target = rail(-lead.z+s);
	vec3 p = vec3(mix(lead.xy,target.xy,smoothstep(0.0,0.97,u)),target.z);
	return billboard(p,curl*lead.w,eye);
}
