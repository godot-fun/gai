shader_type spatial;
render_mode unshaded, cull_disabled;

uniform float cycle;
uniform bool reading;

float fill(float d) {
	float aa = max(fwidth(d)*0.65,0.003);
	return 1.0-smoothstep(-aa,aa,d);
}

void fragment() {
	vec2 p = UV-0.5;
	vec2 q = abs(p);
	vec2 side = q-vec2(0.44);
	float border = length(max(side,vec2(0.0)))+min(max(side.x,side.y),0.0)-0.056;
	if (border>0.0) {
		discard;
	}
	vec3 ink = vec3(0.085,0.028,0.016);
	vec3 paper = vec3(1.0,0.94,0.74);
	vec3 c = mix(ink,vec3(0.97,0.40,0.108),fill(border+0.026));
	c = mix(c, paper, fill(border+0.062));
	// Each claw starts a new line as the paw plants at the far end.
	float lines = reading ? 5.0 : mod(max(cycle*2.0-0.14,0.0),6.0);
	for (int j=0; j<5; j++) {
		float n = float(j);
		float progress = smoothstep(n,n+0.86,lines);
		float end = mix(0.27,-0.29+0.07*sin(n*4.0),progress);
		float x = (1.0 - 2.0*mod(n,2.0))*(0.28-0.14*floor(n*0.5));
		float line = length(vec2(p.x-x,p.y-clamp(p.y,end,0.27)))-0.03;
		float fade = 1.0-smoothstep(5.4,6.0,lines);
		float scan = reading ? 1.0-smoothstep(0.0,0.93,abs(n-mod(cycle*3.3,5.0))) : 0.0;
		c = mix(c,mix(vec3(0.035,0.20,0.42),vec3(0.99,0.27,0.054),scan),fill(line)*smoothstep(0.0,0.08,progress)*fade);
	}
	if (!reading) {
		float stamp = smoothstep(4.51,5.04,lines)*(1.0-smoothstep(5.61,6.0,lines));
		vec2 paw = p - vec2(0.21,-0.20);
		float pad = length((paw-vec2(0.0,0.045))*vec2(0.85,1.0))-0.060;
		float toes = min(length(paw+vec2(0.0,0.076)),length(vec2(abs(paw.x)-0.083,paw.y+0.041)))-0.034;
		c = mix(c,paper,stamp*fill(length(paw)-0.164));
		c = mix(c,vec3(0.90,0.088,0.038),stamp*fill(min(pad,toes)));
	}
	float rings = abs(fract(p.x*6.0+0.5)-0.5)/6.0;
	float tab = length(vec2(rings,max(0.0,abs(p.y-0.42)-0.031)));
	c = mix(c,ink,fill(tab-0.027)*fill(q.x-0.39));
	ALBEDO = c;
}
