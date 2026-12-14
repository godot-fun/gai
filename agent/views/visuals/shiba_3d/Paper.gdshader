shader_type spatial;
render_mode unshaded, cull_disabled;

uniform float cycle;
uniform bool reading;
uniform bool photo;

const vec3 INK = vec3(0.24,0.105,0.084);
const vec3 PAGE = vec3(1.0,0.984,0.894);
const vec3 CORAL = vec3(0.98,0.325,0.22);
const vec3 BLUE = vec3(0.20,0.40,0.56);

void vertex() {
	if (reading) {
		float curl = VERTEX.x*VERTEX.x;
		VERTEX.y += curl*(0.19 + 0.053*sin(5.0*cycle + 3.0*VERTEX.z));
	}
}

float fill(float d) {
	float aa = max(fwidth(d)*0.65,0.002);
	return 1.0-smoothstep(-aa,aa,d);
}

float box(vec2 p, vec2 half_size, float radius) {
	vec2 q = abs(p)-half_size+radius;
	return length(max(q,vec2(0.0))) + min(max(q.x,q.y),0.0) - radius;
}

float line(vec2 p, float left, float right, float y, float radius) {
	return fill(length(p-vec2(clamp(p.x,left,right),y))-radius);
}

// A little instant print. Nothing from the file or the tool is sampled.
vec3 landscape(vec2 p) {
	vec3 c = mix(vec3(0.27,0.68,0.92),vec3(1.0,0.89,0.62),smoothstep(-0.41,0.16,p.y));
	c = mix(c,vec3(1.0,0.82,0.19),fill(length((p-vec2(0.21,-0.201))*vec2(1.4,1.0))-0.126));
	c = mix(c,PAGE,line(p,-0.29,-0.14,-0.22,0.025));
	float ridge = 0.18 + p.y - abs(p.x+0.13)*1.33;
	c = mix(c,vec3(0.19,0.47,0.65),fill(-ridge));
	c = mix(c,PAGE,fill(-ridge)*fill(p.y+0.072-0.03*sin(p.x*41.0)));
	c = mix(c,vec3(0.22,0.65,0.47),fill(0.24*sin(3.8*p.x+2.9)+0.18-p.y));
	c = mix(c,vec3(0.54,0.78,0.32),fill(0.08*sin(6.4*p.x)+0.18-p.y));
	float glint = fract(cycle*0.49);
	c += 0.20*(1.0-smoothstep(0.0,0.16,abs(p.x+0.41*p.y+0.84-1.68*glint)));
	vec3 frame = mix(PAGE,c,fill(box(p+vec2(0.0,0.05),vec2(0.423,0.348),0.035)));
	return mix(frame,CORAL,line(p,-0.093,0.093,0.388,0.022));
}

vec3 notebook(vec2 p, float edge) {
	vec3 c = mix(vec3(1.0,0.55,0.17),PAGE,fill(edge+0.065));
	float rings = abs(fract(p.x*6.0+0.5)-0.5)/6.0;
	float tab = length(vec2(rings,max(0.0,abs(p.y+0.41)-0.044)));
	c = mix(c,INK,fill(tab-0.024)*fill(abs(p.x)-0.39));
	c = mix(c,CORAL,line(p,-0.324,-0.05,-0.236,0.036));
	// Highlight the active line and sweep the tip with the dog's glance.
	float n = clamp(floor((p.y+0.163)/0.18),0.0,2.0);
	float row = -0.065 + 0.18*n;
	float end = 0.32 - 0.074*n;
	float active_row = 1.0-step(0.5,abs(n-mod(floor(cycle),3.0)));
	float scan = smoothstep(0.0,0.76,fract(cycle));
	float stroke = line(p,-0.32,end,row,0.031);
	c = mix(c,BLUE,stroke);
	return mix(c,vec3(1.0,0.57,0.08),stroke*active_row*fill(p.x-mix(-0.33,end,scan)));
}

// Each claw starts a new line as the paw plants at the far end.
vec3 writing(vec2 p, float edge) {
	vec3 c = mix(vec3(1.0,0.55,0.17),PAGE,fill(edge+0.045));
	float lines = mod(max(cycle*2.0-0.14,0.0),6.0);
	float fade = 1.0-smoothstep(5.4,6.0,lines);
	for (int j=0; j<5; j++) {
		float n = float(j);
		float progress = smoothstep(n,n+0.86,lines);
		float end = mix(0.27,-0.29+0.07*sin(n*4.0),progress);
		float x = (1.0 - 2.0*mod(n,2.0))*(0.28-0.14*floor(n*0.5));
		float stroke = line(p.yx,end,0.27,x,0.026);
		c = mix(c,BLUE,stroke*smoothstep(0.0,0.08,progress)*fade);
	}
	float stamp = smoothstep(4.51,5.04,lines)*fade;
	vec2 paw = p - vec2(0.21,-0.20);
	float pad = length((paw-vec2(0.0,0.045))*vec2(0.85,1.0))-0.060;
	float toes = min(length(paw+vec2(0.0,0.076)),length(vec2(abs(paw.x)-0.083,paw.y+0.041)))-0.034;
	c = mix(c,PAGE,stamp*fill(length(paw)-0.164));
	return mix(c,CORAL,stamp*fill(min(pad,toes)));
}

void fragment() {
	vec2 p = UV-0.5;
	float edge = box(p,vec2(0.495),0.064);
	if (edge>0.0) {
		discard;
	}
	vec3 c = reading ? (photo ? landscape(p) : notebook(p,edge)) : writing(p,edge);
	float fold = smoothstep(0.0,0.5,abs(p.x));
	c *= 1.0 - vec3(0.024,0.047,0.076)*fold;
	ALBEDO = mix(INK,c,fill(edge+0.024));
}
