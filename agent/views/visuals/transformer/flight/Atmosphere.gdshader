shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, fog_disabled, shadows_disabled;
#include "Space.gdshaderinc"

varying vec3 ray;
varying vec2 position;

float hash(vec3 p) {
	p = fract(p*vec3(0.1031,0.1030,0.0973));
	p += dot(p,p.yzx+33.33);
	return fract((p.x+p.y)*p.z);
}

float fog(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f*f*(3.0-2.0*f);
	vec3 u = vec3(1,0,0);
	return mix(mix(mix(hash(i),hash(i+u),f.x),mix(hash(i+u.yxz),hash(i+u+u.yxz),f.x),f.y),
		mix(mix(hash(i+u.zyx),hash(i+u+u.zyx),f.x),mix(hash(i+u.yxz+u.zyx),hash(i+vec3(1.0)),f.x),f.y),f.z);
}

void vertex() {
	vec2 ndc = VERTEX.xy*2.0;
	POSITION = vec4(ndc,CLIP_SPACE_FAR+0.00001,1.0);
	position = ndc*vec2(optics.z,1.0);
	ray = mat3(INV_VIEW_MATRIX)*vec3(ndc/vec2(PROJECTION_MATRIX[0][0],PROJECTION_MATRIX[1][1]),-1.0);
}

void fragment() {
	vec3 n = normalize(ray);
	float s = clock.z;
	float t = clock.y;
	float weave = window(s,48.0,81.0,126.0,157.0);
	float iris = window(s,116.0,153.0,168.0,196.0);
	float sun = smoothstep(166.0,206.0,s);
	float burst = window(s,209.0,229.0,246.0,274.0);
	vec2 p = position-axis.xy;
	float radius = length(p);
	float h = n.y + 0.14*sin(n.x*5.3+0.33*t+signature.x);
	vec3 ro = vec3(0.18*t,0.03*t,s*0.008);
	vec3 seed = n*4.3+ro*0.43;
	float wide = fog(seed);
	float f = 0.54*wide+0.26*fog(seed*2.63+0.37*wide)+0.14*fog(seed*6.8)+0.06*fog(seed*17.3);
	float nebula = smoothstep(0.12,0.89,f);
	float stripe = h + 0.52*(f-0.5);
	float realm = 0.51*gauss(stripe*3.0)+0.61*gauss(stripe*11.0);
	float broad = gauss(radius*1.48);
	float pin = gauss(radius*5.61);
	vec3 deep = mix(vec3(0.008,0.031,0.064),vec3(0.021,0.014,0.052),weave);
	vec3 cool = mix(vec3(0.087,0.53,0.88),vec3(0.38,0.196,0.87),iris);
	vec3 hue = mix(cool,mix(AMBER,FIRE,0.38),sun);
	vec3 haze = mix(cool,mix(INDIGO,FIRE,0.53),0.64*weave);
	vec3 sky = deep*(0.5+nebula) + haze*nebula*realm*(0.108+0.14*weave);
	float beam = (0.21*broad + 0.39*pin + 0.064*gauss(radius*0.63));
	beam *= mix(0.78,1.3,nebula)*(1.0-weave*0.58)*(1.0-sun*0.89+burst*1.42);
	sky += hue*beam;
	sky += WHITE*(pin*(0.13+0.57*burst)+0.057*gauss(p.y*65.0)*broad)*(1.0-sun+1.0*burst);
	sky += mix(INDIGO,ICE,wide)*square(nebula)*square(nebula)*gauss(stripe*4.0)*0.26;
	ALBEDO = sky;
}
