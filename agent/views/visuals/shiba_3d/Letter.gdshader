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
	vec3 ink = vec3(0.073,0.024,0.026);
	vec3 paper = vec3(1.0,0.945,0.754);
	vec3 blue = vec3(0.057,0.45,0.74);
	vec3 red = vec3(0.94,0.19,0.13);
	vec3 c = mix(vec3(1.0,0.72,0.39),paper,fill(edge+0.067));
	float lower = p.y - 0.65*q.x + 0.032;
	c = mix(c, vec3(0.58,0.29,0.113), fill(abs(lower)-0.010));
	float flap = p.y + 0.70*q.x - 0.084;
	c *= 1.0 - 0.18*fill(flap-0.066);
	c = mix(c, ink, fill(flap-0.014));
	c = mix(c, paper, fill(flap+0.012));
	float stripes = fract((p.x+p.y*0.65)*5.0);
	c = mix(c, mix(blue,red,step(0.5,stripes)), fill(abs(q.x-0.426)-0.018)*fill(abs(fract(stripes*2.0)-0.5)-0.34));
	c = mix(ink, c, fill(edge+0.034));
	vec2 seal = vec2(q.x,p.y-0.035);
	c = mix(c, ink, fill(length(seal)-0.143));
	c = mix(c, red, fill(length(seal)-0.119));
	float pad = length((seal-vec2(0.0,0.033))*vec2(0.86,1.0))-0.045;
	float toes = min(length(seal-vec2(0.0,-0.053)), length(seal-vec2(0.057,-0.027)))-0.023;
	ALBEDO = mix(c, paper, fill(min(pad,toes)));
}
