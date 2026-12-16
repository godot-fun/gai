// All branches meet at the same caustic. Index, local softmax, depth and
// azimuth are shared by the luminous surface and the returning grains.
const float WELL = 231.0;

float arrival() { return smoothstep(18.33,19.57,clock.x); }

float aperture(float theta) {
	float t = clock.y;
	float pulse = 0.17*sin(3.0*theta+t*0.31+signature.y) + 0.11*cos(5.0*theta-t*0.45+signature.x);
	return 5.23+pulse+0.25*activity-0.43*smoothstep(19.6,21.2,clock.x);
}

vec3 solar(float theta, float v,float plane,float fine,out vec3 hue,out float charge) {
	float t = clock.y;
	float read = arrival();
	float radius = aperture(theta);
	float a = theta+0.07*plane+0.28*v+0.13*signature.z;
	float stream = 0.57*cos(5.0*a-0.76*t+plane*2.31)+0.43*sin(8.0*a+0.32*t+3.6*v);
	float plume = sin(3.0*a+0.47*t+2.92*v+0.32*stream);
	float edge = sin(13.0*a+0.56*t+4.1*v+1.5*plume+0.83*plane);
	float noise = cos(31.0*a+1.36*t+1.71*stream+1.5*edge+5.1*v);
	float fall = cos(0.44*t+2.0*a+signature.x);
	float lobe = stream*0.77+0.39*edge+0.25*noise*fine;
	float r = radius + 0.14*plane + v*(3.21+1.39*plume+0.46*stream);
	r += 1.35*square(v)*lobe + v*0.64*fall;
	r += 1.16*read*sin(PI*v)*(0.26+plume);
	float z = 0.35*plane+(1.68*plume+2.36*stream+0.63*noise+0.85*edge)*v;
	z += v*plane*1.79;
	vec2 p = radial(a)*(r+0.09*noise*v) * vec2(1.05,1.0);
	float blue = smoothstep(0.38,1.0,fall+0.23*lobe);
	float temperature = 0.5+0.5*cos(a*4.0+0.54*t+3.0*v+1.3*plane+0.78*edge);
	vec3 ember = mix(FIRE, SUN, 0.13 + 0.79*temperature);
	vec3 blue_flame = mix(INDIGO,ICE,0.36+0.6*temperature);
	hue = mix(ember,blue_flame,blue*(0.88-read*0.39));
	hue = mix(hue,WHITE,(0.54-0.35*v)*pow(temperature,4.0));
	charge = (0.53+0.47*sin(2.31*t-7.0*a+4.8*v+2.1*stream))*(1.0+0.52*activity);
	return vec3(p,z-WELL);
}
