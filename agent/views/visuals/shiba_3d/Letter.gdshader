shader_type spatial;
render_mode unshaded, cull_disabled;

// Letterpress folds, airmail edges and a coral seal with the dog's paw.
void vertex() {
	VERTEX.z -= 0.13*VERTEX.x*VERTEX.x;
}

float fill(float d) {
	float aa = max(0.002, fwidth(d)*0.64);
	return 1.0-smoothstep(-aa,aa,d);
}

void fragment() {
	vec2 p = (UV-0.5)*vec2(1.0,0.622);
	vec2 q = abs(p);
	vec2 side = q-vec2(0.439,0.250);
	float edge = length(max(side,vec2(0.0))) + min(max(side.x,side.y),0.0) - 0.059;
	if (edge > 0.0) {
		discard;
	}
	vec3 ink = vec3(0.25,0.085,0.06);
	vec3 paper = mix(vec3(1.0,0.991,0.89),vec3(1.0,0.86,0.65),smoothstep(-0.18,0.39,p.y));
	vec3 blue = vec3(0.11,0.49,0.76);
	vec3 red = vec3(0.96,0.26,0.18);
	vec3 c = mix(vec3(1.0,0.72,0.39),paper,fill(edge+0.067));
	float lower = p.y - 0.65*q.x + 0.032;
	c = mix(c, vec3(0.58,0.29,0.113), fill(abs(lower)-0.010));
	float flap = p.y + 0.70*q.x - 0.084;
	c *= 1.0 - vec3(0.076,0.14,0.21)*(1.0-smoothstep(0.0,0.082,flap));
	c = mix(c, ink, fill(flap-0.014));
	c = mix(c, paper + vec3(0.0,0.029,0.067), fill(flap+0.012));
	float stripes = fract((p.x+p.y*0.65)*5.0);
	c = mix(c, mix(blue,red,step(0.5,stripes)), fill(abs(q.x-0.426)-0.018)*fill(abs(fract(stripes*2.0)-0.5)-0.34));
	c = mix(ink, c, fill(edge+0.029));
	vec2 seal = vec2(q.x,p.y-0.035);
	float r = length(seal);
	c *= 1.0-0.23*(1.0-smoothstep(0.13,0.178,length(seal-vec2(0.0,0.024))));
	c = mix(c, ink, fill(r-0.155));
	vec3 wax = mix(red,vec3(0.68,0.084,0.063),smoothstep(-0.02,0.15,seal.y));
	wax += vec3(0.16,0.28,0.17)*fill(abs(r-0.115)-0.009);
	wax += vec3(0.21,0.32,0.24)*fill(length(p-vec2(-0.072,-0.048))-0.019);
	c = mix(c, wax, fill(r-0.133));
	float pad = length((seal-vec2(0.0,0.033))*vec2(0.86,1.0))-0.045;
	float toes = min(length(seal-vec2(0.0,-0.053)), length(seal-vec2(0.057,-0.027)))-0.023;
	ALBEDO = mix(c, paper, fill(min(pad,toes)));
}
