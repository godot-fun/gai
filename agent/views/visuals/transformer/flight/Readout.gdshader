shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
#include "Space.gdshaderinc"
#include "Sun.gdshaderinc"

varying vec2 plane;
varying float open;

void vertex() {
	plane = (UV-0.5)*vec2(62.0,-62.0);
	open = window(clock.z,153.0,191.0,219.0,230.3);
	VERTEX = vec3(plane,-WELL-0.85);
}

void fragment() {
	float t = clock.y;
	float d = length(plane*vec2(1.0/1.05,1.0));
	float a = atan(plane.y,plane.x);
	float r = aperture(a);
	float delta = d-r;
	float s = abs(delta);
	float wave = sin(9.0*a+t*0.29+0.54*delta) + 0.47*cos(23.0*a-0.44*t+1.34*delta);
	float wing = cos(2.0*a-0.87*t+0.91*wave);
	float ray = square(0.5+0.5*sin(64.0*a+t*0.36+0.47*wave));
	float streak = pow(0.5+0.5*cos(137.0*a-t*0.89+5.7*wave),9.0);
	float rim = 0.86*gauss(s*11.0)+0.44*gauss(s*2.92)+0.21*gauss(s*1.56);
	float glow = exp(-s*(0.437+0.112*wing))*(0.43+0.15*wave+0.071*ray);
	float shafts = (0.091*ray+0.16*streak)*(1.0+0.48*wave);
	shafts *= exp(-s*0.21)*(0.5+0.5*wing);
	float core = smoothstep(-1.3,0.07,delta);
	vec3 color = mix(mix(FIRE,AMBER,0.52),SUN,0.5+0.45*wing);
	float lobe = 0.5+0.5*cos(2.0*a+0.44*t+signature.x);
	color = mix(color,mix(INDIGO,ICE,0.37),smoothstep(0.69,1.0,lobe)*(0.64-0.35*arrival()));
	vec3 center = vec3(0.013,0.013,0.034) + vec3(0.065,0.027,0.023)*gauss(d*0.49);
	vec3 body = center+color*(rim+glow+shafts)*mix(0.24,1.0,core);
	body += mix(AMBER,WHITE,0.74)*rim*0.64;
	float through = smoothstep(0.0,4.6,d);
	float reveal = smoothstep(20.02,21.0,clock.x);
	ALBEDO = body;
	ALPHA = open*(1.0-smoothstep(8.4,24.0,d))*mix(1.0,through,reveal);
}
